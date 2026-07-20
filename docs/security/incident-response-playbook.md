# Incident Response Playbook — FinServ Digital Kubernetes Platform

## 1. Incident Classification

| Severity | Definition | Response Time | Escalation |
|----------|-----------|---------------|------------|
| **P1 — Critical** | Active data breach, production outage, ransomware | 15 minutes | CISO + VP Engineering immediately |
| **P2 — High** | Confirmed compromise attempt, significant vulnerability | 1 hour | Security Architect + Team Lead |
| **P3 — Medium** | Policy violation, suspicious activity, minor misconfiguration | 4 hours | Security Team |
| **P4 — Low** | Informational alert, best practice deviation | 24 hours | Next business day |

## 2. Detection Sources

| Source | Alert Type | Routing | Response |
|--------|-----------|---------|----------|
| **Falco** | Runtime anomaly (shell spawn, unexpected connection) | AlertManager → PagerDuty (SOC) | Immediate investigation |
| **API Audit Logs** | RBAC violation, unauthorized access attempt | Fluent Bit → Loki → Grafana Alert | Security team review |
| **Network Policies** | Blocked connection attempt | Calico flow logs → Loki | Weekly security review |
| **Kyverno** | Admission denial (non-compliant Pod) | Kubernetes Events → Slack #security | Immediate developer notification |
| **Vault Audit** | Unauthorized secret access, policy violation | Vault audit device → SIEM | Immediate security review |
| **Prometheus** | Resource exhaustion, HPA maxed out | AlertManager → PagerDuty (SRE) | Capacity review |

## 3. Response Procedures

### Scenario: Compromised Pod (P1)

#### Detection
Falco alert fires:
```
Alert: Shell spawned in container
Pod: payment-gateway-7d9f4b2c-abc12
Namespace: finserv-payments-prod
Rule: Terminal shell in container
Priority: CRITICAL
```

#### Containment (0-15 minutes)
1. **Isolate the Pod:**
   ```bash
   # Cordon the node to prevent new Pod scheduling
   kubectl cordon <node-name>

   # Add taint to evict non-critical workloads
   kubectl taint node <node-name> incident=active:NoSchedule

   # Network isolation: apply emergency deny policy
   kubectl apply -f k8s/network-policies/emergency-deny.yaml
   ```

2. **Preserve Evidence:**
   ```bash
   # Capture running processes
   kubectl exec payment-gateway-7d9f4b2c-abc12 -- ps aux > /evidence/processes.txt

   # Capture network connections
   kubectl exec payment-gateway-7d9f4b2c-abc12 -- netstat -tulpn > /evidence/connections.txt

   # Capture container filesystem (before termination)
   kubectl debug payment-gateway-7d9f4b2c-abc12 -it --image=busybox -- cp -r / /evidence/fs/
   ```

3. **Rotate Credentials:**
   ```bash
   # Revoke dynamic database credentials
   vault lease revoke -force -prefix database/creds/payment-gateway

   # Rotate static secrets
   vault kv put secret/data/prod/payments/payment-gateway api_key=$(openssl rand -hex 32)

   # Restart dependent services to pick up new credentials
   kubectl rollout restart deployment/transaction-processor -n finserv-payments-prod
   ```

#### Eradication (15-60 minutes)
1. **Terminate compromised Pod:**
   ```bash
   kubectl delete pod payment-gateway-7d9f4b2c-abc12 --force --grace-period=0
   ```

2. **Verify no persistence:**
   ```bash
   # Check for unexpected CronJobs
   kubectl get cronjobs --all-namespaces

   # Check for unexpected RBAC bindings
   kubectl get clusterrolebindings --sort-by=.metadata.creationTimestamp | tail -20

   # Check for unexpected secrets
   kubectl get secrets --all-namespaces -l app.kubernetes.io/managed-by!=platform-team
   ```

3. **Scan node for rootkit:**
   ```bash
   # Run Falco-sidekick forensic scan
   kubectl apply -f k8s/security/forensic-daemonset.yaml
   ```

#### Recovery (1-4 hours)
1. **Redeploy from known-good image:**
   ```bash
   # Verify image signature before redeploy
   cosign verify --certificate-identity-regexp "https://github.com/finserv-digital/.*" \
     finserv-registry/payment-gateway@sha256:<known-good-digest>

   # Rolling restart with verified image
   kubectl set image deployment/payment-gateway \
     payment-gateway=finserv-registry/payment-gateway@sha256:<known-good-digest> \
     -n finserv-payments-prod
   ```

2. **Verify service health:**
   ```bash
   # Check all Pods running
   kubectl get pods -n finserv-payments-prod

   # Check service endpoints
   kubectl get endpoints payment-gateway -n finserv-payments-prod

   # Verify no Falco alerts for 30 minutes
   ```

3. **Remove node taint:**
   ```bash
   kubectl taint node <node-name> incident:NoSchedule-
   kubectl uncordon <node-name>
   ```

#### Post-Incident (4-24 hours)
1. **Forensic Analysis:**
   - Review API audit logs for unauthorized actions
   - Analyze Falco syscall traces
   - Correlate with SIEM timeline
   - Determine blast radius (affected namespaces, secrets, data)

2. **Root Cause Analysis:**
   - How did attacker gain initial access? (vulnerable image? exposed service?)
   - Why did controls fail? (misconfigured NetworkPolicy? excessive RBAC?)
   - Timeline reconstruction from logs

3. **Documentation:**
   - Complete incident report in ServiceNow
   - Update threat model if new TTPs discovered
   - Schedule lessons-learned meeting within 48 hours

## 4. Alert Routing Configuration

### AlertManager Configuration
```yaml
route:
  group_by: ['alertname', 'namespace', 'severity']
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 12h
  receiver: 'default'
  routes:
  - match:
      severity: critical
    receiver: 'pagerduty-critical'
    continue: true
  - match:
      severity: high
    receiver: 'pagerduty-high'
    continue: true
  - match:
      alertname: 'FalcoAlert'
    receiver: 'slack-security'
    continue: true
  - match:
      alertname: 'KyvernoViolation'
    receiver: 'slack-dev-team'

receivers:
- name: 'default'
  slack_configs:
  - channel: '#platform-alerts'

- name: 'pagerduty-critical'
  pagerduty_configs:
  - service_key: <P1_SERVICE_KEY>
    severity: critical

- name: 'slack-security'
  slack_configs:
  - channel: '#security-alerts'
    title: '🔒 Security Alert: {{ .GroupLabels.alertname }}'
    text: 'Namespace: {{ .GroupLabels.namespace }}\nPriority: {{ .CommonLabels.priority }}'
```

## 5. Contact Information

| Role | Primary | Secondary | Escalation |
|------|---------|-----------|------------|
| CISO | Priya Venkatesh | Rahul Deshpande | CEO |
| VP Engineering | Sanjay Mehta | — | CTO |
| Security Architect | Rahul Deshpande | — | CISO |
| Platform Lead | [Your Name] | — | VP Engineering |
| On-Call SRE | PagerDuty rotation | — | Platform Lead |
| SOC Team | soc@finserv-digital.com | +91-XXXX-XXXXXX | CISO |

## 6. Compliance Mapping

| PCI-DSS Requirement | IR Control | Evidence |
|---------------------|-----------|----------|
| Req 10.6 (Review logs) | Daily log review by SOC team | Loki queries, SIEM dashboards |
| Req 10.7 (Retain audit trail) | 1-year log retention | Loki retention policy |
| Req 11.4 (Intrusion detection) | Falco runtime detection | Falco rules, alert history |
| Req 12.10 (Incident response plan) | This playbook | `docs/security/incident-response-playbook.md` |
| Req 12.10.1 (Test IR plan) | Quarterly tabletop exercises | Exercise reports in ServiceNow |
