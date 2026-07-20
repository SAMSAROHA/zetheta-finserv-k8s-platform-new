# Compliance Checklist — Pre-Audit Verification

## Pre-Audit Self-Assessment

### Network Security (Req 1)
- [ ] Default-deny NetworkPolicy applied to all namespaces
- [ ] Allow rules documented with business justification
- [ ] CNI plugin supports NetworkPolicies (Calico verified)
- [ ] Ingress controller has WAF configured
- [ ] Egress rules restrict external access to approved CIDRs
- [ ] Service dependency map matches NetworkPolicy rules
- [ ] DNS egress allowed to kube-dns only

### Secure Configurations (Req 2)
- [ ] Pod Security Standards: Restricted in prod, Baseline in staging
- [ ] Kyverno admission policies enforce secure configurations
- [ ] kube-bench scan shows 90%+ CIS compliance
- [ ] No privileged containers in production
- [ ] All containers run as non-root
- [ ] Read-only root filesystem enforced in production
- [ ] No hostPath volumes in application namespaces

### Data Protection (Req 3)
- [ ] Vault Transit engine configured for PAN encryption
- [ ] etcd encrypted at rest via KMS
- [ ] PersistentVolumes encrypted
- [ ] Vault auto-unseal via AWS KMS
- [ ] Key rotation schedule documented (90 days)
- [ ] Secure deletion procedures documented

### Secure Development (Req 6)
- [ ] Trivy/Grype scanning in CI/CD pipeline
- [ ] SBOM generated for every image
- [ ] Kyverno blocks images with Critical CVEs
- [ ] Cosign signs all images
- [ ] Signature verification enforced at admission
- [ ] SAST (Semgrep) runs on every PR
- [ ] No `latest` tags in production
- [ ] Multi-stage Dockerfiles with distroless base

### Access Control (Req 7)
- [ ] RBAC roles defined for all 6 personas
- [ ] RoleBindings verified per namespace
- [ ] Developers cannot read Secrets in any namespace
- [ ] CI/CD service accounts namespace-scoped
- [ ] Vault policies domain-scoped
- [ ] Break-glass procedures documented
- [ ] MFA enforced for Platform Admins

### Authentication (Req 8)
- [ ] OIDC integration for human users
- [ ] ServiceAccount tokens for workload identity
- [ ] No anonymous authentication enabled
- [ ] Certificate rotation automated (cert-manager)
- [ ] Dynamic secrets with short TTL (1 hour)

### Logging & Monitoring (Req 10)
- [ ] API audit policy captures all mutations
- [ ] Falco runtime detection configured
- [ ] Centralized log aggregation (Loki)
- [ ] Log retention: 1 year total, 3 months hot
- [ ] Immutable logs (S3 Object Lock)
- [ ] Daily log review procedures documented
- [ ] Alert routing to PagerDuty/Slack configured

### Security Testing (Req 11)
- [ ] kube-bench runs weekly
- [ ] kube-hunter runs monthly
- [ ] Image scanning on every build
- [ ] Falco rules tested quarterly
- [ ] Penetration test scheduled annually
- [ ] Chaos engineering exercises documented

### Security Policy (Req 12)
- [ ] Incident response playbook documented
- [ ] Contact list with 24/7 coverage
- [ ] Quarterly IR exercises completed
- [ ] Risk assessment updated annually
- [ ] Security awareness training completed

## Final Verification Commands

```bash
# Validate all YAML manifests
./scripts/validate-manifests.sh

# Verify Pod Security Standards
kubectl get ns -L pod-security.kubernetes.io/enforce,pod-security.kubernetes.io/audit,pod-security.kubernetes.io/warn

# Verify NetworkPolicies
kubectl get networkpolicies --all-namespaces

# Verify RBAC
kubectl get roles,rolebindings --all-namespaces
kubectl get clusterroles,clusterrolebindings

# Verify Falco is running
kubectl get pods -n finserv-security-prod -l app=falco

# Verify Vault is running
kubectl get pods -n finserv-vault-prod -l app=vault

# Verify monitoring stack
kubectl get pods -n finserv-monitoring-prod
```

## Sign-Off

| Role | Name | Signature | Date |
|------|------|-----------|------|
| CISO | Priya Venkatesh | _____________ | _______ |
| Security Architect | Rahul Deshpande | _____________ | _______ |
| VP Engineering | Sanjay Mehta | _____________ | _______ |
| Platform Lead | [Your Name] | _____________ | _______ |
