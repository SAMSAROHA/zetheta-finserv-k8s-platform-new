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
path "secret/data/prod/payments/*" {
  capabilities = []
}
path "secret/data/prod/customer/*" {
  capabilities = []
}
path "secret/data/prod/platform/*" {
  capabilities = []
}
