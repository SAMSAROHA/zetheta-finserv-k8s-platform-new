# Troubleshooting Guide

## Quick Diagnosis Flowchart

```
Pod not running?
    │
    ├── Pending?
    │   ├── describe pod → Events
    │   ├── ResourceQuota? → Request increase
    │   ├── Node taint? → Check tolerations
    │   └── ImagePullBackOff? → Check registry/auth
    │
    ├── CrashLoopBackOff?
    │   ├── logs --previous → Application error
    │   ├── OOMKilled? → Increase memory limit
    │   └── Exit code 137? → OOM or SIGKILL
    │
    ├── Running but not ready?
    │   ├── describe pod → Readiness probe failing
    │   ├── logs → Application startup error
    │   └── port-forward → Test locally
    │
    └── Evicted?
        ├── describe node → Disk pressure / memory pressure
        └── top node → Resource exhaustion
```

## Common Errors

### Error: `Forbidden: secrets "xxx" is forbidden`
**Cause:** RBAC denies Secret read (by design — developers cannot read Secrets)  
**Fix:** Secrets are injected by Vault Agent. Check Vault annotations, not `kubectl get secrets`.

### Error: `NetworkPolicy: default-deny-all blocking traffic`
**Cause:** Missing allow rule for required communication path  
**Fix:** Add NetworkPolicy allow rule, document in service dependency map, get Security Team approval.

### Error: `Admission denied by Kyverno: verify-image-signatures`
**Cause:** Image not signed with Cosign or signature verification failed  
**Fix:** Ensure CI/CD pipeline signs image. Verify with `cosign verify`.

### Error: `PodSecurity violation: runAsNonRoot`
**Cause:** Container running as root (violates Restricted PSS)  
**Fix:** Update Dockerfile to use `USER nonroot` or add `runAsNonRoot: true` to securityContext.

### Error: `Falco alert: Terminal shell in container`
**Cause:** Someone executed into a Pod (legitimate debugging or compromise)  
**Fix:** If unexpected, follow incident response playbook. If legitimate, document in change log.
