# RBAC Matrix — Least-Privilege Access Control

## 1. Persona Definitions

| Persona | Description | Count | MFA Required |
|---------|-------------|-------|-------------|
| **Platform Administrator** | Full cluster access, infrastructure management | 2-3 | Yes |
| **Namespace Administrator** | Full access within assigned namespace | 4 (1 per team) | Yes |
| **Developer** | Read + limited write in dev/staging; read-only in prod | ~20 | No (OIDC) |
| **CI/CD Service Account** | Automated deployment to specific namespaces | 4 (1 per env) | N/A (token) |
| **Security Auditor** | Read-only across all namespaces | 3 | Yes |
| **Monitoring Service Account** | Metrics/logs access, no secrets | 2 | N/A (token) |

## 2. Permission Matrix

### Legend
- ✅ = Allowed | ❌ = Denied | ⚠️ = Allowed with restrictions

### Cluster-Scoped Permissions

| Resource | Platform Admin | Namespace Admin | Developer | CI/CD SA | Security Auditor | Monitoring SA |
|----------|:------------:|:-------------:|:---------:|:--------:|:--------------:|:-------------:|
| Nodes | ✅ CRUD | ❌ | ❌ | ❌ | ✅ Read | ✅ Read |
| Namespaces | ✅ CRUD | ❌ | ❌ | ❌ | ✅ Read | ✅ Read |
| ClusterRoles | ✅ CRUD | ❌ | ❌ | ❌ | ✅ Read | ❌ |
| ClusterRoleBindings | ✅ CRUD | ❌ | ❌ | ❌ | ✅ Read | ❌ |
| PersistentVolumes | ✅ CRUD | ❌ | ❌ | ❌ | ✅ Read | ❌ |
| StorageClasses | ✅ Read | ❌ | ❌ | ❌ | ✅ Read | ❌ |
| CRDs | ✅ CRUD | ❌ | ❌ | ❌ | ✅ Read | ❌ |

### Namespace-Scoped Permissions (Per Namespace)

| Resource | Platform Admin | Namespace Admin | Developer | CI/CD SA | Security Auditor | Monitoring SA |
|----------|:------------:|:-------------:|:---------:|:--------:|:--------------:|:-------------:|
| Pods | ✅ CRUD | ✅ CRUD | ✅ Read, ⚠️ exec (dev/staging only) | ✅ Read | ✅ Read | ✅ Read |
| Pods/log | ✅ Read | ✅ Read | ✅ Read | ❌ | ✅ Read | ✅ Read |
| Pods/exec | ✅ | ✅ | ⚠️ dev/staging only | ❌ | ❌ | ❌ |
| Deployments | ✅ CRUD | ✅ CRUD | ✅ Read | ✅ CRUD | ✅ Read | ✅ Read |
| Services | ✅ CRUD | ✅ CRUD | ✅ Read | ✅ CRUD | ✅ Read | ✅ Read |
| ConfigMaps | ✅ CRUD | ✅ CRUD | ✅ Read | ✅ CRUD | ✅ Read | ❌ |
| Secrets | ✅ CRUD | ✅ CRUD | ❌ | ❌ | ✅ Read (metadata only) | ❌ |
| NetworkPolicies | ✅ CRUD | ✅ Read | ❌ | ❌ | ✅ Read | ❌ |
| ServiceAccounts | ✅ CRUD | ✅ CRUD | ✅ Read | ✅ Read | ✅ Read | ❌ |
| Roles | ✅ CRUD | ✅ CRUD | ❌ | ❌ | ✅ Read | ❌ |
| RoleBindings | ✅ CRUD | ✅ CRUD | ❌ | ❌ | ✅ Read | ❌ |
| ResourceQuotas | ✅ CRUD | ✅ Read | ✅ Read | ❌ | ✅ Read | ❌ |
| Events | ✅ Read | ✅ Read | ✅ Read | ✅ Read | ✅ Read | ✅ Read |
| HorizontalPodAutoscalers | ✅ CRUD | ✅ CRUD | ✅ Read | ✅ CRUD | ✅ Read | ❌ |
| PodDisruptionBudgets | ✅ CRUD | ✅ CRUD | ✅ Read | ✅ CRUD | ✅ Read | ❌ |

### Special Permissions

| Action | Platform Admin | Namespace Admin | Developer | CI/CD SA | Security Auditor | Monitoring SA |
|--------|:------------:|:-------------:|:---------:|:--------:|:--------------:|:-------------:|
| Read Vault secrets | ✅ | ❌ (via SA only) | ❌ | ❌ (injected) | ❌ | ❌ |
| Access production exec | ✅ | ✅ | ❌ | ❌ | ❌ | ❌ |
| Modify production RBAC | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ |
| View audit logs | ✅ | ❌ | ❌ | ❌ | ✅ | ❌ |
| View Falco alerts | ✅ | ❌ | ❌ | ❌ | ✅ | ❌ |
| Trigger emergency break-glass | ✅ | ❌ | ❌ | ❌ | ❌ | ❌ |

## 3. Break-Glass Emergency Access

In the event of a critical incident requiring elevated access:

1. **Request:** On-call engineer files emergency ticket in ServiceNow
2. **Approval:** CISO (Priya) or VP Engineering (Sanjay) approves via PagerDuty
3. **Escalation:** Platform Admin grants temporary ClusterRoleBinding with 4-hour TTL
4. **Audit:** All break-glass actions logged at RequestResponse audit level
5. **Revocation:** Automatic revocation after TTL; manual review within 24 hours
6. **Post-Incident:** Security Auditor reviews all actions taken during break-glass

## 4. Service Account Matrix

| Service Account | Namespace | Bound Role | Used By |
|----------------|-----------|------------|---------|
| `payments-sa` | finserv-payments-* | payments-role | Payment Gateway, Transaction Processor, Settlement Engine, Refund Service, Recurring Payments |
| `risk-sa` | finserv-risk-* | risk-role | Fraud Detection, AML Screening, Risk Scoring, Compliance Reporting, Audit Log Aggregator |
| `customer-sa` | finserv-customer-* | customer-role | User Management, KYC Verification, Notification Service, Support Ticketing, Preference Manager |
| `platform-sa` | finserv-platform-* | platform-role | API Gateway, Service Registry, Configuration Service, Health Monitor, Report Generator |
| `cicd-dev-sa` | finserv-cicd-dev | cicd-deploy-role | GitHub Actions (dev deployments only) |
| `cicd-staging-sa` | finserv-cicd-staging | cicd-deploy-role | GitHub Actions (staging deployments only) |
| `cicd-prod-sa` | finserv-cicd-prod | cicd-deploy-role | GitHub Actions (prod deployments only) |
| `prometheus-sa` | finserv-monitoring-* | monitoring-role | Prometheus, Grafana |
| `falco-sa` | finserv-security-* | security-role | Falco DaemonSet |
| `vault-sa` | finserv-vault-* | vault-role | Vault server, Vault Agent Injector |

## 5. Verification Commands

```bash
# Verify developer cannot read secrets in production
kubectl auth can-i get secrets --as=developer-user -n finserv-payments-prod
# Expected: no

# Verify developer can read pods in their namespace
kubectl auth can-i get pods --as=developer-user -n finserv-payments-dev
# Expected: yes

# Verify CI/CD cannot access production from dev
kubectl auth can-i create deployments --as=system:serviceaccount:finserv-cicd-dev:cicd-dev-sa -n finserv-payments-prod
# Expected: no

# Verify security auditor can read across all namespaces
kubectl auth can-i get networkpolicies --as=security-auditor -n finserv-risk-prod
# Expected: yes

# Verify security auditor cannot modify anything
kubectl auth can-i delete pods --as=security-auditor -n finserv-payments-prod
# Expected: no
```
