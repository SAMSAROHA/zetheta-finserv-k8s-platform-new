# Comparative Analysis: Real-World Kubernetes Security Incidents

## Common Root Causes Across Incidents

| Root Cause | Tesla (2018) | Capital One (2019) | Codecov (2021) | SolarWinds (2020) |
|-----------|------------|-------------------|---------------|-----------------|
| Excessive permissions | ✅ Dashboard SA could create Pods | ✅ IAM role had broad S3 access | ✅ CI/CD env vars had cluster creds | ✅ Build pipeline compromised |
| No network segmentation | ✅ Mining pool access unrestricted | ✅ No egress filtering | N/A | N/A |
| No runtime detection | ✅ Mining ran undetected | N/A | N/A | N/A |
| Supply chain trust | N/A | N/A | ✅ Bash uploader compromised | ✅ Build pipeline compromised |
| Missing admission control | N/A | N/A | N/A | ✅ No signature verification |

## Platform Design Prevention Matrix

| Incident | Our Control | Prevention Confidence | Gap |
|----------|------------|----------------------|-----|
| Tesla cryptojacking | Default-deny egress + Falco mining rules | 95% | Need CPU anomaly detection |
| Capital One SSRF | NetworkPolicy blocks IMDS + IRSA | 90% | Evaluate IMDSv2 enforcement |
| Codecov supply chain | Cosign signing + Kyverno verification | 95% | Need build provenance (SLSA) |
| SolarWinds SUNBURST | Cosign + SBOM + runtime detection | 85% | Need hardware security module |

## Beyond-Scope Hardening

| Control | Benefit | Effort | Priority |
|---------|---------|--------|----------|
| HSM for Vault unseal | Hardware-backed key protection | High | P2 |
| Confidential computing (AMD SEV) | Memory encryption for sensitive workloads | High | P3 |
| eBPF-based security (Tetragon) | Kernel-level threat detection | Medium | P2 |
| SLSA Level 3 builds | Full build provenance attestation | Medium | P1 |
| Chaos engineering (Litmus) | Validate resilience assumptions | Medium | P2 |
