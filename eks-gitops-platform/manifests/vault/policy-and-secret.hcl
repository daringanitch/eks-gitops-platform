# vault/policy-and-secret.hcl
# Vault Policy
path "secret/data/testapp/*" {
  capabilities = ["read"]
}

---
# vault/kv-secret.sh
#!/bin/bash
# Enable KV v2 and add a test secret

vault secrets enable -path=secret kv-v2

vault kv put secret/testapp/config \
  username="appuser" \
  password="s3cr3tpass"

vault policy write testapp-policy ./policy-and-secret.hcl
