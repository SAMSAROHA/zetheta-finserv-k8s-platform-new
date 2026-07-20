# Developer Onboarding Guide — FinServ Digital Kubernetes Platform

> **Target Audience:** Backend developers new to Kubernetes (like Vikram)  
> **Goal:** Deploy first service within 1 day  
> **Prerequisites:** Basic Docker knowledge, Git familiarity

---

## Day 1: Getting Started (30 minutes)

### 1.1 Install Required Tools

```bash
# macOS (using Homebrew)
brew install kubectl helm vault

# Linux (Ubuntu/Debian)
sudo apt-get update && sudo apt-get install -y kubectl helm vault

# Verify installations
kubectl version --client
helm version
vault version
```

### 1.2 Configure kubectl Access

Your Namespace Administrator will provide:
- A kubeconfig file with your credentials
- Your assigned namespace (e.g., `finserv-payments-dev`)

```bash
# Place kubeconfig in default location
mkdir -p ~/.kube
cp /path/to/your-kubeconfig ~/.kube/config
chmod 600 ~/.kube/config

# Verify access
kubectl get pods -n finserv-payments-dev
# Expected: No resources found (or list of existing pods)
```

### 1.3 Understand Your Namespace

```bash
# View your namespace details
kubectl describe namespace finserv-payments-dev

# Check your permissions
kubectl auth can-i --list -n finserv-payments-dev
```

**What you CAN do:**
- ✅ View Pods, Services, Deployments in your namespace
- ✅ View logs of your team's Pods
- ✅ Execute into Pods in dev/staging (for debugging)
- ✅ Deploy new versions using Helm
- ✅ View ConfigMaps (but not Secrets)

**What you CANNOT do:**
- ❌ Access other teams' namespaces
- ❌ Read Secrets (credentials injected automatically by Vault)
- ❌ Execute into production Pods
- ❌ Modify NetworkPolicies or RBAC
- ❌ Deploy images not from `finserv-registry`

---

## Day 1: Deploy Your First Service (2 hours)

### 2.1 Service Template

We provide a Helm chart template. Copy it for your service:

```bash
# Clone the platform repository
git clone https://github.com/finserv-digital/platform-templates.git
cd platform-templates

# Copy the generic service chart
cp -r helm/generic-service ../my-service-chart
cd ../my-service-chart
```

### 2.2 Customize values.yaml

Edit `values.yaml` for your service:

```yaml
# values.yaml
name: payment-gateway
namespace: finserv-payments-dev

image:
  repository: finserv-registry/payment-gateway
  tag: v1.0.0  # Use specific tag, NEVER 'latest'
  pullPolicy: IfNotPresent

replicas: 1  # Dev environment: 1 replica

resources:
  requests:
    cpu: 100m
    memory: 128Mi
  limits:
    cpu: 500m
    memory: 512Mi

# Vault secrets injection (ONLY 2 annotations needed!)
vault:
  enabled: true
  role: "payments"
  secrets:
    - path: "secret/data/dev/payments/payment-gateway"
      name: "app-config"

# Service configuration
service:
  type: ClusterIP
  port: 8080

# Network policy (auto-generated from dependencies)
networkPolicy:
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              name: finserv-ingress-dev
      ports:
        - protocol: TCP
          port: 8080
  egress:
    - to:
        - podSelector:
            matchLabels:
              app: transaction-processor
      ports:
        - protocol: TCP
          port: 8443
```

### 2.3 Deploy with Helm

```bash
# Install/upgrade your service
helm upgrade --install payment-gateway ./   --namespace finserv-payments-dev   --values values.yaml

# Watch deployment progress
kubectl get pods -n finserv-payments-dev -w

# Check if Pod is running
kubectl get pods -n finserv-payments-dev -l app=payment-gateway
```

### 2.4 Verify Deployment

```bash
# View Pod logs
kubectl logs -n finserv-payments-dev -l app=payment-gateway --tail=100

# Follow logs in real-time
kubectl logs -n finserv-payments-dev -l app=payment-gateway -f

# Describe Pod for troubleshooting
kubectl describe pod -n finserv-payments-dev -l app=payment-gateway

# Check service endpoints
kubectl get endpoints -n finserv-payments-dev payment-gateway
```

---

## Day 1: Debugging Guide (1 hour)

### 3.1 Common Issues and Solutions

#### Issue: Pod stuck in `Pending`
```bash
kubectl describe pod <pod-name> -n finserv-payments-dev
# Check: ResourceQuota exhausted? Taint preventing scheduling?
```
**Solution:** Contact Platform Team if ResourceQuota exceeded. Check node availability.

#### Issue: Pod in `CrashLoopBackOff`
```bash
kubectl logs <pod-name> -n finserv-payments-dev --previous
# Check: Application error? Missing config? Vault secret not found?
```
**Solution:** Fix application code or verify Vault path is correct.

#### Issue: `ImagePullBackOff`
```bash
kubectl describe pod <pod-name> -n finserv-payments-dev
# Check: Image tag exists? Registry accessible? Signature valid?
```
**Solution:** Verify image tag in registry. Ensure image is signed with Cosign.

#### Issue: Vault secrets not injected
```bash
kubectl logs <pod-name> -n finserv-payments-dev -c vault-agent
# Check: Vault role exists? Policy allows access? Kubernetes auth configured?
```
**Solution:** Verify Vault role name matches annotation. Contact Security Team if policy issue.

### 3.2 Interactive Debugging (Dev Only)

```bash
# Execute into running Pod (dev environment only!)
kubectl exec -it <pod-name> -n finserv-payments-dev -- /bin/sh

# Check if secrets are mounted
ls /vault/secrets/
cat /vault/secrets/app-config

# Check environment variables
env | grep -i vault

# Test network connectivity to other services
wget -O- http://transaction-processor:8443/health
```

**⚠️ NEVER execute into production Pods. Use logs and metrics instead.**

---

## Day 2: Advanced Topics

### 4.1 Scaling Your Service

```bash
# Manual scale (dev/staging only)
kubectl scale deployment payment-gateway --replicas=3 -n finserv-payments-dev

# View HPA status (if configured)
kubectl get hpa -n finserv-payments-dev
```

### 4.2 Rolling Updates

```bash
# Update image tag and deploy
helm upgrade --install payment-gateway ./   --namespace finserv-payments-dev   --set image.tag=v1.0.1

# Watch rollout progress
kubectl rollout status deployment/payment-gateway -n finserv-payments-dev

# Rollback if issues
kubectl rollout undo deployment/payment-gateway -n finserv-payments-dev
```

### 4.3 Viewing Metrics

```bash
# Access Grafana (via Platform Team-provided URL)
# Dashboards available:
# - "Cluster Health Overview" — Node/Pod resource usage
# - "Payments Domain Performance" — Your service RED metrics
# - "Security Posture" — RBAC violations, network denials

# Port-forward to Prometheus (if needed)
kubectl port-forward -n finserv-monitoring-dev svc/prometheus 9090:9090
```

### 4.4 Requesting New Secrets

To add a new secret to your service:

1. **Create a Jira ticket** in project `SEC` with:
   - Service name
   - Secret path requested (e.g., `secret/data/dev/payments/payment-gateway/new-api-key`)
   - Business justification

2. **Security Team** creates the secret in Vault and updates the policy

3. **You** add the annotation to your Deployment:
   ```yaml
   vault.hashicorp.com/agent-inject-secret-new-api-key: "secret/data/dev/payments/payment-gateway/new-api-key"
   ```

**Never store secrets in Git, ConfigMaps, or environment variables.**

---

## Quick Reference Card

| Task | Command |
|------|---------|
| View my pods | `kubectl get pods -n finserv-payments-dev` |
| View logs | `kubectl logs -n finserv-payments-dev -l app=my-app` |
| Deploy update | `helm upgrade --install my-app ./ --namespace finserv-payments-dev` |
| Check resources | `kubectl top pods -n finserv-payments-dev` |
| View events | `kubectl get events -n finserv-payments-dev --sort-by='.lastTimestamp'` |
| Port-forward | `kubectl port-forward -n finserv-payments-dev svc/my-app 8080:8080` |

---

## Getting Help

| Issue Type | Contact | Response Time |
|-----------|---------|---------------|
| Deployment failure | #dev-help Slack | 15 minutes |
| Vault secret issue | #security Slack | 30 minutes |
| ResourceQuota exceeded | #platform-team Slack | 1 hour |
| Network connectivity | #platform-team Slack | 1 hour |
| Production incident | PagerDuty (on-call) | 5 minutes |
| Security concern | security@finserv-digital.com | 30 minutes |

---

## Self-Service Capabilities

| Capability | How to Access | Documentation |
|-----------|-------------|---------------|
| Deploy to dev | Helm + values.yaml | This guide |
| View logs | kubectl logs / Grafana | This guide |
| View metrics | Grafana dashboard | `docs/operations/metrics-guide.md` |
| Request secrets | Jira ticket to SEC project | Section 4.4 above |
| View audit logs | Request from Security Auditor | `docs/security/rbac-matrix.md` |
| Canary deployment | Request Platform Team | `docs/security/service-mesh-evaluation.md` |

---

*Last updated: 2026-07-20*  
*For questions, contact: platform-team@finserv-digital.com*
