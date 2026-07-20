path "secret/data/prod/customer/*" {
  capabilities = ["read", "list"]
}
path "secret/metadata/prod/customer/*" {
  capabilities = ["list"]
}
path "transit/encrypt/customer-key" {
  capabilities = ["update"]
}
path "transit/decrypt/customer-key" {
  capabilities = ["update"]
}
path "database/creds/customer-*" {
  capabilities = ["read"]
}
path "secret/data/prod/payments/*" {
  capabilities = []
}
path "secret/data/prod/risk/*" {
  capabilities = []
}
path "secret/data/prod/platform/*" {
  capabilities = []
}
