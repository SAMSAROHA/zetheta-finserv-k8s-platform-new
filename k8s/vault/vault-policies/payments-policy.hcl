# Payments Domain Vault Policy
# Controls access to payment-related secrets and encryption keys

# Read static secrets for payments domain
path "secret/data/prod/payments/*" {
  capabilities = ["read", "list"]
}

# Read metadata
path "secret/metadata/prod/payments/*" {
  capabilities = ["list"]
}

# Encrypt cardholder data (PAN)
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

# Rotate encryption key
path "transit/keys/payments-key/rotate" {
  capabilities = ["update"]
}

# EXPLICIT DENY: Other domains
path "secret/data/prod/risk/*" {
  capabilities = []
}
path "secret/data/prod/customer/*" {
  capabilities = []
}
path "secret/data/prod/platform/*" {
  capabilities = []
}
