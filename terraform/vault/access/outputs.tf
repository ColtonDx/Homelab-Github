output "policies" {
  description = "Policy name for each tier"
  value       = { for name, policy in vault_policy.role : name => policy.name }
}

output "approle_mount" {
  description = "Path of the runners' AppRole auth mount"
  value       = one(vault_auth_backend.approle[*].path)
}
