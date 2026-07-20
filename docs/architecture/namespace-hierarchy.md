# Namespace Hierarchy and Multi-Tenancy Design

## 1. Namespace Design Rationale

FinServ Digital's 20 microservices are organized into 4 functional domains, each owned by a separate engineering team. Within each environment (dev/staging/prod), we create domain-specific namespaces to achieve:

- **Team isolation:** Each team operates within their namespace without affecting others
- **Resource boundaries:** ResourceQuotas prevent one team from starving others
- **Network segmentation:** NetworkPolicies enforce zero-trust between domains
- **Compliance scope:** Audit logs can be filtered by namespace for domain-specific compliance reviews

## 2. Namespace Matrix

| Environment | Payments | Risk & Compliance | Customer | Platform | System |
|-------------|----------|-------------------|----------|----------|--------|
| **Production** | `finserv-payments-prod` | `finserv-risk-prod` | `finserv-customer-prod` | `finserv-platform-prod` | `finserv-*-prod` |
| **Staging** | `finserv-payments-staging` | `finserv-risk-staging` | `finserv-customer-staging` | `finserv-platform-staging` | `finserv-*-staging` |
| **Development** | `finserv-payments-dev` | `finserv-risk-dev` | `finserv-customer-dev` | `finserv-platform-dev` | `finserv-*-dev` |

## 3. System Namespaces (All Environments)

| Namespace | Purpose | Owner | Tainted |
|-----------|---------|-------|---------|
| `finserv-ingress-*` | Ingress controllers, WAF, cert-manager | Platform Team | Yes |
| `finserv-monitoring-*` | Prometheus, Grafana, Loki, AlertManager | Platform Team | Yes |
| `finserv-security-*` | Falco, audit log forwarders, security tools | Security Team | Yes |
| `finserv-vault-*` | Vault server, Vault Agent Injector | Security Team | Yes |
| `finserv-istio-*` | Istio control plane, ingress gateway | Platform Team | Yes |

## 4. Multi-Tenancy Controls

### Resource Isolation
Each namespace has:
- **ResourceQuota:** Hard limits on CPU, memory, pods, services, PVCs
- **LimitRange:** Default/min/max resource values for containers
- **NetworkPolicy:** Default-deny with explicit allow rules

### Access Isolation
- **RBAC:** Team members have RoleBindings only in their namespace
- **ServiceAccounts:** Each microservice has a dedicated ServiceAccount
- **Pod Security:** Restricted PSS in production prevents privilege escalation

### Data Isolation
- **Vault Paths:** `secret/data/<env>/<domain>/<service>` — domain-scoped
- **Network Segmentation:** Cross-domain communication only via API Gateway
- **Storage:** Separate StorageClasses per domain with encryption

## 5. Cross-Namespace Communication Rules

### Allowed Paths
```
┌─────────────────────────────────────────────────────────────┐
│  ALL TRAFFIC MUST FLOW THROUGH API GATEWAY (Istio Ingress)│
├─────────────────────────────────────────────────────────────┤
│  External User → API Gateway → Service Mesh → Microservice │
│                                                             │
│  Internal (service-to-service):                              │
│  Payment Gateway → Transaction Processor (port 8443)        │
│  Payment Gateway → Fraud Detection (port 8443)              │
│  Transaction Processor → Settlement Engine (port 8443)      │
│  Fraud Detection → AML Screening (port 8443)                │
│  User Management → KYC Verification (port 8443)             │
│  (All other paths DENIED by default)                        │
└─────────────────────────────────────────────────────────────┘
```

### Forbidden Paths
- ❌ Development namespace → Production namespace (any port)
- ❌ Customer domain → Payments domain (direct, bypassing API Gateway)
- ❌ Any namespace → kube-system (except system namespaces)
- ❌ Any Pod → 169.254.169.254 (IMDS — mitigates SSRF like Capital One breach)
