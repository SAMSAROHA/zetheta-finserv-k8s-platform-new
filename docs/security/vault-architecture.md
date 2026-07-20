# HashiCorp Vault Architecture for FinServ Digital

## 1. Deployment Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    VAULT CLUSTER (HA)                           │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐             │
│  │ Vault-0     │  │ Vault-1     │  │ Vault-2     │             │
│  │ (Active)    │  │ (Standby)   │  │ (Standby)   │             │
│  │ Raft Leader │  │ Raft Follow │  │ Raft Follow │             │
│  └─────────────┘  └─────────────┘  └─────────────┘             │
│         │                │                │                      │
│         └────────────────┴────────────────┘                      │
│                    Integrated Storage (Raft)                     │
│                    Auto-Unseal: AWS KMS                          │
└─────────────────────────────────────────────────────────────────┘
                              │
                              │ Kubernetes Auth Method
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│              VAULT AGENT SIDECAR INJECTOR                       │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │  Application Pod                                         │   │
│  │  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐    │   │
│  │  │ App Container│  │ Vault Agent │  │ Istio Proxy │    │   │
│  │  │              │  │ (Sidecar)   │  │ (Sidecar)   │    │   │
│  │  │ Reads secrets│  │ Authenticates│  │ mTLS        │    │   │
│  │  │ from /vault  │  │ to Vault    │  │ encryption  │    │   │
│  │  │ (emptyDir)   │  │ Injects     │  │             │    │   │
│  │  │              │  │ credentials │  │             │    │   │
│  │  └─────────────┘  └─────────────┘  └─────────────┘    │   │
│  │         ▲                  │                  │         │   │
│  │         └──────────────────┴──────────────────┘         │   │
│  │                    Shared emptyDir Volume               │   │
│  └─────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────┘
```

## 2. Secrets Engines Configuration

### KV Secrets Engine v2 (Static Secrets)
```
Path: secret/data/<env>/<domain>/<service>
Example: secret/data/prod/payments/payment-gateway
Contents:
  - database_password
  - api_key
  - tls_certificate
```

### Database Secrets Engine (Dynamic Secrets)
```
Path: database/creds/<service>-role
Example: database/creds/payment-gateway-role
TTL: 1 hour (auto-rotated)
```

### Transit Secrets Engine (Encryption as a Service)
```
Path: transit/encrypt/<domain>-key
Example: transit/encrypt/payments-key
Use: Field-level encryption for card numbers, account numbers
```

### PKI Secrets Engine (Certificate Management)
```
Path: pki/issue/<domain>
Example: pki/issue/payments
TTL: 90 days (auto-rotation via cert-manager integration)
```

## 3. Vault Policies (HCL)

### payments-policy.hcl
```hcl
# Read static secrets for payments domain
path "secret/data/prod/payments/*" {
  capabilities = ["read", "list"]
}

# Read metadata for payments domain
path "secret/metadata/prod/payments/*" {
  capabilities = ["list"]
}

# Encrypt cardholder data
path "transit/encrypt/payments-key" {
  capabilities = ["update"]
}

# Decrypt cardholder data
path "transit/decrypt/payments-key" {
  capabilities = ["update"]
}

# Generate dynamic database credentials
path "database/creds/payments-*" {
  capabilities = ["read"]
}

# Deny access to other domains
path "secret/data/prod/risk/*" {
  capabilities = []
}
path "secret/data/prod/customer/*" {
  capabilities = []
}
path "secret/data/prod/platform/*" {
  capabilities = []
}
```

### risk-policy.hcl
```hcl
path "secret/data/prod/risk/*" {
  capabilities = ["read", "list"]
}
path "secret/metadata/prod/risk/*" {
  capabilities = ["list"]
}
path "transit/encrypt/risk-key" {
  capabilities = ["update"]
}
path "transit/decrypt/risk-key" {
  capabilities = ["update"]
}
path "database/creds/risk-*" {
  capabilities = ["read"]
}
```

### platform-admin-policy.hcl
```hcl
# Full access to all secrets paths (Platform Admin only)
path "secret/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}
path "transit/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}
path "database/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}
path "pki/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}
path "sys/*" {
  capabilities = ["read", "list"]
}
```

## 4. Kubernetes Auth Method Configuration

```bash
# Enable Kubernetes auth method
vault auth enable kubernetes

# Configure Kubernetes auth
vault write auth/kubernetes/config \
  token_reviewer_jwt="$(cat /var/run/secrets/kubernetes.io/serviceaccount/token)" \
  kubernetes_host="https://$KUBERNETES_PORT_443_TCP_ADDR:443" \
  kubernetes_ca_cert=@/var/run/secrets/kubernetes.io/serviceaccount/ca.crt \
  issuer="https://kubernetes.default.svc.cluster.local"

# Create role for payments service account
vault write auth/kubernetes/role/payments \
  bound_service_account_names=payments-sa \
  bound_service_account_namespaces=finserv-payments-prod \
  policies=payments-policy \
  ttl=1h
```

## 5. Vault Agent Sidecar Injection

### Deployment Annotations (Developer-Friendly Template)

```yaml
annotations:
  vault.hashicorp.com/agent-inject: "true"
  vault.hashicorp.com/role: "payments"
  vault.hashicorp.com/agent-pre-populate: "true"
  vault.hashicorp.com/agent-pre-populate-only: "false"
  # Secret 1: Database credentials
  vault.hashicorp.com/agent-inject-secret-db-creds: "database/creds/payment-gateway-role"
  vault.hashicorp.com/agent-inject-template-db-creds: |
    {{ with secret "database/creds/payment-gateway-role" }}
    DB_USER={{ .Data.username }}
    DB_PASS={{ .Data.password }}
    {{ end }}
  # Secret 2: API keys
  vault.hashicorp.com/agent-inject-secret-api-keys: "secret/data/prod/payments/payment-gateway"
  vault.hashicorp.com/agent-inject-template-api-keys: |
    {{ with secret "secret/data/prod/payments/payment-gateway" }}
    PAYMENT_API_KEY={{ .Data.data.api_key }}
    WEBHOOK_SECRET={{ .Data.data.webhook_secret }}
    {{ end }}
```

### Security Features
- **In-Memory Volume:** Secrets rendered to `emptyDir` with `medium: Memory` (tmpfs)
- **No Environment Variables:** Secrets never exposed as env vars (prevents `/proc` leakage)
- **Auto-Rotation:** Sidecar automatically renews leases and updates files
- **Audit Trail:** Every secret access logged with Pod identity, timestamp, and path

## 6. Compliance Mapping

| PCI-DSS Requirement | Vault Control | Evidence |
|---------------------|--------------|----------|
| Req 3.4 (Render PAN unreadable) | Transit engine encrypts cardholder data | `k8s/vault/vault-policies/transit-policy.hcl` |
| Req 3.5 (Protect encryption keys) | Auto-unseal via AWS KMS, HSM-ready | `docs/security/vault-architecture.md` |
| Req 7.2 (Restrict access by need-to-know) | Fine-grained policies per domain/service | `k8s/vault/vault-policies/*.hcl` |
| Req 8.2 (Strong authentication) | Kubernetes service account token auth | Vault auth method config |
| Req 10.2 (Audit trail) | Complete audit log of all Vault operations | Vault audit device config |
| Req 8.2.3 (Password rotation) | Dynamic secrets with 1-hour TTL | Database secrets engine config |
