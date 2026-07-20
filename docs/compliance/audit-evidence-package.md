# Audit Evidence Package

## Prepared For: PCI-DSS Level 1 Compliance Audit
## Audit Date: [To be scheduled]
## Prepared By: FinServ Digital Platform Engineering Team
## Date: 2026-07-20

---

## Evidence Package Contents

### 1. Network Segmentation Evidence

#### 1.1 Network Policy YAML Files
- `k8s/network-policies/default-deny/default-deny-all.yaml` — Default-deny for all namespaces
- `k8s/network-policies/allow-rules/payments-domain/` — Payments domain allow rules
- `k8s/network-policies/allow-rules/risk-domain/` — Risk domain allow rules
- `k8s/network-policies/allow-rules/customer-domain/` — Customer domain allow rules
- `k8s/network-policies/allow-rules/platform-domain/` — Platform domain allow rules
- `k8s/network-policies/allow-rules/system-services/` — System service access rules

#### 1.2 Network Flow Diagram
- `docs/security/network-flow-diagram.png` — Visual representation of allowed traffic flows
- `docs/architecture/service-dependency-map.png` — Service dependency matrix

#### 1.3 Verification Commands
```bash
# List all network policies
kubectl get networkpolicies --all-namespaces -o yaml

# Verify default-deny is active
kubectl get networkpolicy default-deny-all -n finserv-payments-prod -o yaml

# Test connectivity (should fail for unauthorized paths)
kubectl run test-pod --rm -it --image=busybox -n finserv-payments-prod -- wget finserv-risk-prod/aml-screening:8080
# Expected: Connection timeout (blocked by NetworkPolicy)
```

### 2. Access Control Evidence

#### 2.1 RBAC YAML Files
- `k8s/rbac/roles/` — Namespace-scoped Roles for all personas
- `k8s/rbac/clusterroles/` — ClusterRoles for cluster-scoped resources
- `k8s/rbac/rolebindings/` — RoleBindings per namespace
- `k8s/rbac/clusterrolebindings/` — ClusterRoleBindings

#### 2.2 RBAC Matrix
- `docs/security/rbac-matrix.md` — Complete permission matrix

#### 2.3 Verification Commands
```bash
# Verify developer cannot read secrets in production
kubectl auth can-i get secrets --as=developer-user -n finserv-payments-prod
# Expected: no

# Verify platform admin has full access
kubectl auth can-i '*' '*' --as=platform-admin -n finserv-payments-prod
# Expected: yes
```

### 3. Encryption Evidence

#### 3.1 Vault Configuration
- `k8s/vault/vault-policies/` — HCL policies showing encryption controls
- `k8s/vault/vault-agent-config/` — Sidecar injection configuration
- `docs/security/vault-architecture.md` — Architecture documentation

#### 3.2 TLS Configuration
- `k8s/service-mesh/mesh-config.yaml` — Istio mTLS configuration
- Sample certificate: `kubectl get secret -n finserv-istio-prod istio-ca-root-cert -o yaml`

#### 3.3 etcd Encryption
- `docs/architecture/cluster-architecture.md` — KMS encryption configuration
- Verification: `aws kms decrypt --ciphertext-blob fileb://etcd-snapshot.enc`

### 4. Logging Evidence

#### 4.1 Audit Policy
- `k8s/audit/audit-policy.yaml` — API server audit policy

#### 4.2 Sample Audit Log Entries
```json
{
  "kind": "Event",
  "apiVersion": "audit.k8s.io/v1",
  "level": "Request",
  "auditID": "a1b2c3d4-e5f6-7890-abcd-ef1234567890",
  "stage": "ResponseComplete",
  "requestURI": "/api/v1/namespaces/finserv-payments-prod/secrets",
  "verb": "list",
  "user": {
    "username": "developer-user",
    "groups": ["developers", "system:authenticated"]
  },
  "sourceIPs": ["10.0.10.45"],
  "userAgent": "kubectl/v1.28.0",
  "objectRef": {
    "resource": "secrets",
    "namespace": "finserv-payments-prod"
  },
  "responseStatus": {
    "code": 403,
    "status": "Forbidden"
  },
  "requestReceivedTimestamp": "2026-07-20T10:15:30Z",
  "stageTimestamp": "2026-07-20T10:15:30Z"
}
```

#### 4.3 Falco Rules
- `k8s/falco-rules/finserv-custom-rules.yaml` — Custom financial services rules
- `k8s/falco-rules/alert-routing.yaml` — Alert routing configuration

#### 4.4 Log Retention Configuration
- `k8s/monitoring/loki-config.yaml` — 1-year retention with 3-month hot storage
- S3 bucket policy showing Object Lock for immutability

### 5. Vulnerability Management Evidence

#### 5.1 Image Scanning Reports
- Sample Trivy report: `trivy-report-payment-gateway-v1.2.3.sarif`
- Sample Grype report: `grype-report-fraud-detection-v2.1.0.json`

#### 5.2 Admission Control Policies
- `k8s/admission-control/kyverno-policies/verify-image-signatures.yaml`
- `k8s/admission-control/kyverno-policies/restrict-image-registries.yaml`
- `k8s/admission-control/kyverno-policies/disallow-latest-tag.yaml`

#### 5.3 SBOM Samples
- `sbom-payment-gateway-v1.2.3.spdx.json`
- `sbom-transaction-processor-v2.0.1.spdx.json`

#### 5.4 CI/CD Pipeline Evidence
- `ci-cd/pipeline.md` — Pipeline specification
- GitHub Actions workflow runs showing scan results

---

## Evidence Integrity

All YAML files in this package have been validated using:
- `kubeval` — Kubernetes API schema validation
- `yamllint` — YAML syntax validation
- `kubectl --dry-run=server` — Server-side dry run validation

Validation report: `scripts/validation-report.txt`

---

## Auditor Checklist

- [ ] Review network policy YAMLs against service dependency map
- [ ] Verify RBAC permissions using `kubectl auth can-i`
- [ ] Confirm Vault encryption of cardholder data
- [ ] Sample audit logs for completeness
- [ ] Verify image signature enforcement at admission
- [ ] Confirm log retention meets 1-year requirement
- [ ] Test incident response playbook via tabletop exercise
- [ ] Review CI/CD pipeline for security gate compliance
