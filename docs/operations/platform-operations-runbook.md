# Platform Operations Runbook

## 1. Common Troubleshooting Procedures

### 1.1 Pod Stuck in Pending

**Symptoms:** `kubectl get pods` shows Pod in `Pending` state

**Diagnosis:**
```bash
kubectl describe pod <pod-name> -n <namespace>
# Check Events section for:
# - FailedScheduling (resource constraints, taints)
# - FailedMount (PVC issues)
# - ImagePullBackOff (registry/auth issues)
```

**Common Causes & Fixes:**

| Cause | Fix |
|-------|-----|
| ResourceQuota exhausted | Check `kubectl describe resourcequota -n <namespace>`; request increase via Jira |
| Node taint preventing scheduling | Verify Pod tolerations; check node conditions |
| Insufficient cluster resources | Trigger cluster autoscaler: `kubectl scale nodegroup` |
| PVC not bound | Check StorageClass; verify PV availability |
| Image pull secret missing | Verify `imagePullSecrets` in ServiceAccount |

### 1.2 High Memory Usage / OOMKilled

**Symptoms:** Pod restarts frequently, `kubectl describe pod` shows `OOMKilled`

**Diagnosis:**
```bash
kubectl top pod <pod-name> -n <namespace>
kubectl logs <pod-name> -n <namespace> --previous
```

**Fix:**
```bash
# Increase memory limit (requires Namespace Admin approval for production)
kubectl set resources deployment <deployment-name> \
  --limits=memory=1Gi \
  -n <namespace>

# Or update Helm values and redeploy
helm upgrade --install <release> ./helm \
  --set resources.limits.memory=1Gi \
  -n <namespace>
```

### 1.3 Certificate Expiry

**Symptoms:** TLS errors, `kubectl get certificates` shows `False`

**Diagnosis:**
```bash
kubectl get certificates -n finserv-ingress-prod
kubectl describe certificate <cert-name> -n finserv-ingress-prod
```

**Fix:**
```bash
# cert-manager auto-renews, but manual trigger if needed
kubectl cert-manager renew <certificate-name> -n finserv-ingress-prod

# Verify renewal
kubectl get certificate <cert-name> -n finserv-ingress-prod -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}'
```

### 1.4 Vault Seal Status

**Symptoms:** Pods failing to start, Vault Agent logs show "connection refused"

**Diagnosis:**
```bash
kubectl exec -it vault-0 -n finserv-vault-prod -- vault status
# If sealed, check auto-unseal (KMS) or manual unseal required
```

**Fix:**
```bash
# If auto-unseal via KMS fails, check KMS key permissions
aws kms describe-key --key-id alias/finserv-vault-unseal

# Manual unseal (emergency only, requires 3 unseal keys)
kubectl exec -it vault-0 -n finserv-vault-prod -- vault operator unseal <unseal-key-1>
```

---

## 2. Scaling Procedures

### 2.1 Horizontal Pod Autoscaler (HPA)

**Configuration:**
```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: payment-gateway
  namespace: finserv-payments-prod
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: payment-gateway
  minReplicas: 3
  maxReplicas: 100
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 60
  - type: Resource
    resource:
      name: memory
      target:
        type: Utilization
        averageUtilization: 70
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 30
      policies:
      - type: Percent
        value: 100
        periodSeconds: 15
    scaleDown:
      stabilizationWindowSeconds: 300
      policies:
      - type: Percent
        value: 10
        periodSeconds: 60
```

**Manual Scale (Emergency):**
```bash
# Override HPA for emergency scale
kubectl scale deployment payment-gateway --replicas=50 -n finserv-payments-prod

# Monitor scale progress
kubectl get hpa payment-gateway -n finserv-payments-prod -w
```

### 2.2 Cluster Autoscaler

**Trigger conditions:**
- Pods in `Pending` due to insufficient node capacity
- HPA maxed out (alert fires)

**Manual node scale:**
```bash
# AWS EKS
aws eks update-nodegroup-config \
  --cluster-name finserv-prod \
  --nodegroup-name payments-pool \
  --scaling-config minSize=4,maxSize=30,desiredSize=15

# Verify
kubectl get nodes -l node-type=payments
```

### 2.3 5x Traffic Spike Preparation (B3.4)

**Pre-spike checklist:**
- [ ] HPA maxReplicas increased to 100 for Payments domain
- [ ] ResourceQuotas increased: 400 CPU limit / 1.5Ti memory limit
- [ ] Cluster autoscaler maxSize increased to 150 nodes
- [ ] Database connection pools increased (via Vault dynamic secrets)
- [ ] CDN/WAF rate limits reviewed
- [ ] On-call engineer briefed on scaling procedures
- [ ] Rollback plan documented (previous Helm release tagged)

**During spike:**
```bash
# Monitor in real-time
watch -n 5 'kubectl get hpa -n finserv-payments-prod'
watch -n 5 'kubectl top nodes'

# If HPA maxed out, manual override
kubectl patch hpa payment-gateway -n finserv-payments-prod \
  --type='json' -p='[{"op": "replace", "path": "/spec/maxReplicas", "value":150}]'
```

**Post-spike:**
- [ ] Scale down to normal levels
- [ ] Review resource utilization metrics
- [ ] Document lessons learned
- [ ] Update HPA thresholds if needed

---

## 3. Backup and Restore Procedures

### 3.1 etcd Backup

**Automated:** Snapshots every 4 hours via CronJob
```bash
# Verify latest backup
kubectl get cronjob etcd-backup -n finserv-security-prod
kubectl get jobs -n finserv-security-prod | grep etcd-backup

# Manual backup
kubectl create job --from=cronjob/etcd-backup etcd-backup-manual -n finserv-security-prod
```

**Restore procedure:**
```bash
# 1. Stop API server on all control plane nodes
sudo systemctl stop kube-apiserver

# 2. Restore etcd snapshot
ETCDCTL_API=3 etcdctl snapshot restore /backup/etcd-snapshot.db \
  --data-dir=/var/lib/etcd-restored \
  --initial-cluster-token=finserv-prod \
  --initial-cluster=etcd-0=https://etcd-0:2380,etcd-1=https://etcd-1:2380,etcd-2=https://etcd-2:2380 \
  --initial-advertise-peer-urls=https://etcd-0:2380

# 3. Update etcd data-dir and restart
sudo systemctl start etcd
sudo systemctl start kube-apiserver

# 4. Verify cluster health
kubectl get nodes
kubectl get pods --all-namespaces
```

### 3.2 Application Data Backup (Velero)

**Backup:**
```bash
# Backup entire namespace
velero backup create payments-prod-backup \
  --include-namespaces finserv-payments-prod \
  --snapshot-volumes \
  --ttl 720h0m0s

# Verify backup
velero backup describe payments-prod-backup
```

**Restore:**
```bash
# Restore to same or different namespace
velero restore create payments-prod-restore \
  --from-backup payments-prod-backup \
  --namespace-mappings finserv-payments-prod:finserv-payments-prod-restored
```

### 3.3 Vault Data Backup

```bash
# Vault Raft snapshot
kubectl exec -it vault-0 -n finserv-vault-prod -- vault operator raft snapshot save /tmp/vault-snapshot.snap
kubectl cp finserv-vault-prod/vault-0:/tmp/vault-snapshot.snap ./vault-snapshot-$(date +%Y%m%d).snap

# Store in S3 with encryption
aws s3 cp vault-snapshot-*.snap s3://finserv-vault-backups/ \
  --server-side-encryption AES256
```

---

## 4. Certificate Rotation

### 4.1 Istio mTLS Certificates

**Automatic:** cert-manager + Istio CA integration rotates every 90 days

**Manual check:**
```bash
# Check certificate expiry
kubectl get secret -n finserv-istio-prod istio-ca-root-cert -o jsonpath='{.data.ca-cert}' | base64 -d | openssl x509 -noout -dates

# Force early rotation (if needed)
kubectl delete secret -n finserv-istio-prod istio-ca-root-cert
# cert-manager will recreate
```

### 4.2 Ingress TLS Certificates

```bash
# Check certificate status
kubectl get certificates -n finserv-ingress-prod

# Renew if needed
kubectl cert-manager renew <certificate-name> -n finserv-ingress-prod

# Verify
kubectl get certificate <cert-name> -n finserv-ingress-prod -o yaml
```

---

## 5. Node Maintenance

### 5.1 Drain Node

```bash
# Cordon node (prevent new scheduling)
kubectl cordon <node-name>

# Drain node (evict all Pods gracefully)
kubectl drain <node-name> \
  --ignore-daemonsets \
  --delete-emptydir-data \
  --force \
  --grace-period=300

# Perform maintenance (OS patch, hardware replacement, etc.)

# Uncordon node
kubectl uncordon <node-name>
```

### 5.2 Kubernetes Upgrade

**Pre-upgrade:**
- [ ] etcd backup completed
- [ ] All manifests validated against new version
- [ ] Staging cluster upgraded and tested first
- [ ] Rollback plan documented

**Upgrade procedure (EKS):**
```bash
# Upgrade control plane
aws eks update-cluster-version \
  --name finserv-prod \
  --kubernetes-version 1.29

# Upgrade node groups (rolling)
aws eks update-nodegroup-version \
  --cluster-name finserv-prod \
  --nodegroup-name payments-pool \
  --kubernetes-version 1.29

# Verify
kubectl version
kubectl get nodes -o wide
```

---

## 6. Quarterly Procedures

| Procedure | Frequency | Owner | Evidence |
|-----------|-----------|-------|----------|
| etcd restore test | Quarterly | Platform Team | Test report in ServiceNow |
| DR failover test | Quarterly | Platform Team | DR test report |
| Penetration test | Quarterly | Security Team | Pen-test report |
| IR tabletop exercise | Quarterly | CISO | Exercise minutes |
| RBAC review | Quarterly | Security Architect | RBAC audit report |
| Network policy review | Quarterly | Security Team | Policy update log |
| Certificate expiry audit | Quarterly | Platform Team | Certificate inventory |
| kube-bench scan | Weekly | Platform Team | Scan reports |
| Falco rule update | Monthly | Security Team | Rule change log |
| Vault policy review | Quarterly | Security Team | Policy audit |

---

## 7. Emergency Contacts

| Role | Primary | PagerDuty | Escalation |
|------|---------|-----------|------------|
| On-Call SRE | Rotation | PagerDuty | Platform Lead |
| Security On-Call | Rotation | PagerDuty | Security Architect |
| CISO | Priya Venkatesh | Direct | CEO |
| VP Engineering | Sanjay Mehta | Direct | CTO |
| AWS Support | Business | N/A | Account Manager |
| HashiCorp Support | Business | N/A | TAM |
