# CI/CD Pipeline Design — Secure Deployment Pipeline

## Pipeline Stages

| Stage | Tool | Failure Action | Notification |
|-------|------|-------------| ------------|
| 1. Code Commit | GitHub | N/A | N/A |
| 2. Static Analysis | Semgrep, SonarQube | Pipeline stops | Slack #dev-team |
| 3. Unit/Integration Tests | Go test, pytest | Pipeline stops | Slack #dev-team |
| 4. Container Build | Docker multi-stage | Pipeline stops | Slack #dev-team |
| 5. Image Scan | Trivy, Grype | Pipeline stops on CRITICAL/HIGH | Slack #security-alerts |
| 6. Image Sign | Cosign (keyless) | Pipeline stops | Slack #security-alerts |
| 7. Push Registry | Private registry | Pipeline stops | Slack #dev-team |
| 8. Deploy Dev | Helm + values-dev | Auto-rollback on failure | Slack #dev-team |
| 9. Smoke Tests | Postman, k6 | Pipeline stops | Slack #dev-team |
| 10. Deploy Staging | Helm + values-staging (manual approval) | Auto-rollback | Slack #platform-team |
| 11. E2E Tests | Cypress, Selenium | Requires fix before prod | Jira ticket |
| 12. Deploy Production | Helm + values-prod (release manager approval) | Canary + auto-rollback | PagerDuty + Slack |
| 13. Post-Deploy Verification | Prometheus alerts | Auto-rollback if error > 1% | PagerDuty |

## GitHub Actions Workflow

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

  build:
    needs: sast
    runs-on: ubuntu-latest
    permissions:
      id-token: write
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
          exit-code: 1
          severity: CRITICAL,HIGH
      - name: Sign image with Cosign
        uses: sigstore/cosign-installer@v3
      - run: |
          cosign sign --yes finserv-registry/${{ github.event.repository.name }}@${{ steps.build.outputs.digest }}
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
