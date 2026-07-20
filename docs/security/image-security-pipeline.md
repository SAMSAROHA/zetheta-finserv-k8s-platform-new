# Container Image Security Pipeline

## 1. Pipeline Overview

```
┌─────────┐    ┌──────────┐    ┌──────────┐    ┌──────────┐    ┌──────────┐
│  CODE   │───▶│  BUILD   │───▶│  SCAN    │───▶│  SIGN    │───▶│  PUSH    │
│  PUSH   │    │  IMAGE   │    │  CVE     │    │  COSIGN  │    │  REGISTRY│
└─────────┘    └──────────┘    └──────────┘    └──────────┘    └──────────┘
      │              │               │               │               │
      ▼              ▼               ▼               ▼               ▼
   SAST/ lint   Multi-stage     Trivy scan     Keyless sign    Immutable
   SonarQube    Dockerfile      Grype scan     Cosign +       tag + digest
   Semgrep     (distroless)     SBOM (Syft)    Rekor          verification
```

## 2. Build Stage

### Dockerfile Best Practices (sample-service.Dockerfile)
```dockerfile
# Stage 1: Build
FROM golang:1.21-alpine AS builder
WORKDIR /app
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build -a -installsuffix cgo -o main .

# Stage 2: Runtime (distroless)
FROM gcr.io/distroless/static:nonroot
WORKDIR /
COPY --from=builder /app/main .
# Non-root user (65532:nonroot in distroless)
USER nonroot:nonroot
# Read-only root filesystem enforced at runtime
EXPOSE 8080
ENTRYPOINT ["/main"]
```

### Build Requirements
- ✅ Multi-stage build (build deps excluded from final image)
- ✅ Minimal base image (distroless or scratch)
- ✅ Non-root user specified
- ✅ No shell or package manager in final image
- ✅ Deterministic builds (pinned base image digest)
- ✅ `.dockerignore` excludes sensitive files

## 3. Scan Stage

### Trivy Configuration
```yaml
# .trivy.yaml
severity:
  - CRITICAL
  - HIGH
  - MEDIUM
scan:
  scanners:
    - vuln
    - misconfig
    - secret
  skip-dirs:
    - /proc
    - /sys
    - /dev
exit-code: 1  # Fail pipeline on CRITICAL/HIGH
```

### Scan Gates
| Severity | Action | Notification |
|----------|--------|-------------|
| CRITICAL | ❌ Pipeline fails immediately | Slack #security-alerts |
| HIGH | ❌ Pipeline fails | Slack #security-alerts |
| MEDIUM | ⚠️ Warning, requires approval | Slack #dev-team |
| LOW | ⚠️ Warning, continues | Jira ticket auto-created |

### SBOM Generation
```bash
# Generate SBOM with Syft
syft packages docker:finserv-registry/payment-gateway:v1.2.3 \
  -o spdx-json > sbom.spdx.json

# Upload to registry alongside image
oras attach --artifact-type application/spdx+json \
  finserv-registry/payment-gateway:v1.2.3 \
  sbom.spdx.json
```

## 4. Sign Stage

### Cosign Keyless Signing (OIDC)
```bash
# Sign image using GitHub Actions OIDC identity
cosign sign \
  --oidc-issuer https://token.actions.githubusercontent.com \
  --oidc-client-id sigstore \
  finserv-registry/payment-gateway@sha256:abc123...

# Verify signature at admission time
cosign verify \
  --certificate-identity-regexp "https://github.com/finserv-digital/.*" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  finserv-registry/payment-gateway@sha256:abc123...
```

### Signature Storage
- Signatures stored in Rekor transparency log (public Sigstore instance or private)
- Registry-native signature storage (OCI 1.1 artifact spec)
- Admission controller verifies signature before Pod creation

## 5. Admission Control

### Kyverno Policy: Image Signature Verification
```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: verify-image-signatures
spec:
  validationFailureAction: Enforce
  background: false
  rules:
  - name: check-image-signature
    match:
      resources:
        kinds:
        - Pod
    verifyImages:
    - imageReferences:
      - "finserv-registry/*"
      attestors:
      - entries:
        - keys:
            publicKeys: |
              -----BEGIN PUBLIC KEY-----
              MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...
              -----END PUBLIC KEY-----
```

### Kyverno Policy: Trusted Registry Only
```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: restrict-image-registries
spec:
  validationFailureAction: Enforce
  rules:
  - name: validate-registries
    match:
      resources:
        kinds:
        - Pod
    validate:
      message: "Only images from finserv-registry and official distros allowed"
      pattern:
        spec:
          containers:
          - image: "finserv-registry/* | gcr.io/distroless/* | registry.k8s.io/*"
```

### Kyverno Policy: No Latest Tags
```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: disallow-latest-tag
spec:
  validationFailureAction: Enforce
  rules:
  - name: validate-image-tag
    match:
      resources:
        kinds:
        - Pod
    validate:
      message: "Using 'latest' tag is not allowed. Use specific digest or semver tag."
      pattern:
        spec:
          containers:
          - image: "!*:latest"
```

## 6. CI/CD Pipeline Specification

### GitHub Actions Workflow (.github/workflows/build-and-deploy.yaml)
```yaml
name: Build, Scan, Sign, and Deploy

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

jobs:
  sast:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Run Semgrep
        uses: returntocorp/semgrep-action@v1
        with:
          config: >-
            p/security-audit
            p/owasp-top-ten
            p/cwe-top-25

  build:
    needs: sast
    runs-on: ubuntu-latest
    permissions:
      id-token: write  # For Cosign keyless signing
      contents: read
    steps:
      - uses: actions/checkout@v4

      - name: Build image
        run: docker build -t finserv-registry/${{ github.event.repository.name }}:${{ github.sha }} .

      - name: Scan with Trivy
        uses: aquasecurity/trivy-action@master
        with:
          image-ref: finserv-registry/${{ github.event.repository.name }}:${{ github.sha }}
          format: sarif
          output: trivy-results.sarif
          exit-code: 1
          severity: CRITICAL,HIGH

      - name: Generate SBOM
        uses: anchore/sbom-action@v0
        with:
          image: finserv-registry/${{ github.event.repository.name }}:${{ github.sha }}
          format: spdx-json

      - name: Sign image with Cosign
        uses: sigstore/cosign-installer@v3
      - run: |
          cosign sign --yes \
            finserv-registry/${{ github.event.repository.name }}@${{ steps.build.outputs.digest }}

      - name: Push to registry
        run: docker push finserv-registry/${{ github.event.repository.name }}:${{ github.sha }}

  deploy-dev:
    needs: build
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Deploy to dev
        run: |
          helm upgrade --install ${{ github.event.repository.name }} ./helm \
            --namespace finserv-dev \
            --values ./helm/values-dev.yaml \
            --set image.tag=${{ github.sha }}
```

## 7. Compliance Mapping

| PCI-DSS Requirement | Pipeline Control | Evidence |
|---------------------|-----------------|----------|
| Req 6.2 (Software patches) | Trivy/Grype scan for CVEs | CI/CD scan reports |
| Req 6.3 (Software security patches) | SBOM generation for dependency tracking | `sbom.spdx.json` |
| Req 6.4 (Change control) | Git-based version control, signed commits | Git history |
| Req 6.5 (Address common coding vulnerabilities) | SAST (Semgrep, SonarQube) | SAST reports |
| Req 8.2.3 (Password rotation) | Dynamic secrets via Vault | Vault integration |
| Req 11.3.2 (Vulnerability scanning) | Trivy/Grype in CI/CD | Scan reports in registry |
