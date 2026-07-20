# Cluster Architecture Design

## 1. Design Principles

1. **Defense in Depth:** Security controls at Cloud, Cluster, Container, and Code layers
2. **Zero Trust:** Default-deny networking with explicit allow rules only
3. **Least Privilege:** Every identity has minimum necessary permissions
4. **Auditability:** Every action logged, every decision traceable
5. **Resilience:** HA control plane, multi-AZ distribution, automated recovery

## 2. Environment-Separated Cluster Topology

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                         PRODUCTION CLUSTER                                   │
│  ┌─────────────────────────────────────────────────────────────────────┐   │
│  │  Control Plane (3 nodes across 3 AZs)                                │   │
│  │  • kube-apiserver (x3, load-balanced)                               │   │
│  │  • etcd (x3, Raft consensus, encrypted at rest via AWS KMS)         │   │
│  │  • kube-scheduler + controller-manager (leader-elected)             │   │
│  └─────────────────────────────────────────────────────────────────────┘   │
│                                    │                                         │
│  ┌─────────────────────────────────┴─────────────────────────────────────┐   │
│  │  Worker Node Pools                                                    │   │
│  │  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐ ┌─────────────┐   │   │
│  │  │ System Pool │ │ Payments    │ │ Risk &      │ │ Customer &  │   │   │
│  │  │ (tainted)   │ │ Pool        │ │ Compliance  │ │ Platform    │   │   │
│  │  │ Monitoring  │ │ 8 nodes     │ │ Pool        │ │ Pool        │   │   │
│  │  │ Ingress     │ │ c5.2xlarge  │ │ 6 nodes     │ │ 6 nodes     │   │   │
│  │  │ Security    │ │ m5.2xlarge  │ │ c5.xlarge   │ │ m5.xlarge   │   │   │
│  │  │ Vault       │ │             │ │             │ │             │   │   │
│  │  └─────────────┘ └─────────────┘ └─────────────┘ └─────────────┘   │   │
│  └──────────────────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────┐
│                         STAGING CLUSTER                                      │
│  (Mirror of production at 50% scale, same security controls)                │
└─────────────────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────────────────┐
│                         DEVELOPMENT CLUSTER                                  │
│  (Reduced HA: 1 control plane node, 3 worker nodes, Baseline PSS warn)    │
└─────────────────────────────────────────────────────────────────────────────┘
```

## 3. Namespace Hierarchy

### Production Cluster Namespaces

| Namespace | Domain | Team | Criticality | PSS Level |
|-----------|--------|------|-------------|-----------|
| `finserv-payments-prod` | Payments | Payments Team | Critical | Restricted |
| `finserv-risk-prod` | Risk & Compliance | Risk Team | Critical | Restricted |
| `finserv-customer-prod` | Customer | Customer Team | High | Restricted |
| `finserv-platform-prod` | Platform | Platform Team | High | Restricted |
| `finserv-ingress-prod` | System | Platform Team | Critical | Baseline |
| `finserv-monitoring-prod` | System | Platform Team | High | Baseline |
| `finserv-security-prod` | System | Security Team | Critical | Baseline |
| `finserv-vault-prod` | System | Security Team | Critical | Baseline |

### Staging Cluster Namespaces
Same naming with `-staging` suffix, Baseline PSS enforce.

### Development Cluster Namespaces
Same naming with `-dev` suffix, Baseline PSS warn.

## 4. High Availability Design

### Control Plane HA
- **3 control plane nodes** across 3 availability zones (ap-south-1a, 1b, 1c)
- **etcd:** 3 members, each on separate control plane node, encrypted volumes via AWS KMS
- **API Server:** Load-balanced via AWS NLB with health checks
- **Certificate Rotation:** Automated via cert-manager, 30-day expiry warnings

### Worker Node HA
- **Pod anti-affinity:** Critical services (Payment Gateway, Transaction Processor) spread across AZs
- **Node affinity:** Vault and Falco DaemonSet pods prefer dedicated system nodes
- **Taints:** System nodes tainted to prevent application workload scheduling

## 5. Disaster Recovery

| Component | RTO | RPO | Strategy |
|-----------|-----|-----|----------|
| etcd | 15 min | 4 hours | Automated snapshots every 4h to S3 (cross-region) |
| Application Config | 30 min | 0 (GitOps) | All manifests in Git; ArgoCD continuous sync |
| Persistent Data | 1 hour | 1 hour | Velero backups + cloud-native snapshots |
| Full Cluster | 2 hours | 4 hours | Infrastructure-as-Code (Terraform); runbook documented |

## 6. Node Pool Specifications

### System Node Pool
```yaml
instanceType: c5.2xlarge
minSize: 3
maxSize: 6
diskSize: 100GB
taints:
  - key: "dedicated"
    value: "system"
    effect: "NoSchedule"
labels:
  node-type: system
```

### Application Node Pools
```yaml
payments-pool:
  instanceType: c5.2xlarge  # Compute-optimized for transaction processing
  minSize: 4
  maxSize: 20

risk-pool:
  instanceType: c5.xlarge   # Balanced for fraud detection ML workloads
  minSize: 3
  maxSize: 12

customer-pool:
  instanceType: m5.xlarge   # Memory-optimized for user sessions
  minSize: 3
  maxSize: 12

platform-pool:
  instanceType: m5.xlarge
  minSize: 3
  maxSize: 10
```

## 7. Network Architecture

### VPC Design
```
VPC: 10.0.0.0/16
├── Public Subnets (ALB, NAT GW): 10.0.1.0/24, 10.0.2.0/24, 10.0.3.0/24
├── Private Subnets (Worker Nodes): 10.0.10.0/24, 10.0.11.0/24, 10.0.12.0/24
├── Database Subnets (RDS, ElastiCache): 10.0.20.0/24, 10.0.21.0/24, 10.0.22.0/24
└── Vault Subnet (Isolated): 10.0.30.0/24
```

### CNI Configuration (Calico)
- **IP Pool:** 192.168.0.0/16 (Pod CIDR)
- **Mode:** BGP with route reflectors on system nodes
- **NetworkPolicy:** Enforced by Calico Felix daemon
- **Egress Gateway:** For controlled outbound internet access from specific namespaces
