output "policies" {
  description = "Policy name for each tier"
  value       = { for name, policy in vault_policy.role : name => policy.name }
}

output "approle_mount" {
  description = "Path of the runners' AppRole auth mount"
  value       = one(vault_auth_backend.approle[*].path)
}

output "ssh_ca_public_key" {
  description = "The SSH signer's CA public key, for the hosts' TrustedUserCAKeys"
  value       = one(vault_ssh_secret_backend_ca.ssh[*].public_key)
}
