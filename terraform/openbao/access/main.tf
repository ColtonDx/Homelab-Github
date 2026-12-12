# OpenBao access in code (the hashicorp/vault provider speaks its API): one policy and one AppRole per automation tier, each reading only its own KV paths, an admin policy, and a read-only Kubernetes login per cluster
# Normally run through ansible/playbooks/terraform/build-project.yaml, which fills the variables from the inventory as sources.yaml describes
# The token comes from var.vault_token (Vault path openbao in a build-project run), else VAULT_TOKEN; it needs rights to write policies and AppRoles
# A direct run also needs AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY and AWS_ENDPOINT_URL_S3 for Garage, and site values in terraform.tfvars
# No secret IDs are created here, so the state holds no credentials; each runner is enrolled separately

terraform {
  required_version = ">= 1.7.0"

  # Garage stores the state; its endpoint and credentials come from the AWS_* environment variables
  backend "s3" {
    bucket                      = "terraform"
    key                         = "openbao-access.tfstate"
    region                      = "garage"
    skip_requesting_account_id  = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    use_path_style              = true
  }

  required_providers {
    vault = {
      source  = "hashicorp/vault"
      version = "5.14.0"
    }
  }
}

# The address is set in code, not taken from the environment, so a token for another Vault can never apply here
# The token is separate from the runner's own Vault token, since the managed Vault can be a different one
provider "vault" {
  address = var.vault_address
  token   = var.vault_token
}

locals {
  # Each tier's policy: read its KV documents, use its other Vault endpoints, and replace its own secret ID (the runner's weekly rotation)
  role_policies = {
    for name, role in var.roles : name => join("\n\n", [for block in concat(
      [for path in role.read : <<-EOT
        path "${var.kv_mount}/data/${path}" {
          capabilities = ["read"]
        }
        EOT
      ],
      [for rule in role.extra : <<-EOT
        path "${rule.path}" {
          capabilities = ${jsonencode(rule.capabilities)}
        }
        EOT
      ],
      [<<-EOT
        path "auth/${var.approle_mount}/role/${name}/secret-id" {
          capabilities = ["update"]
        }

        path "auth/${var.approle_mount}/role/${name}/secret-id-accessor/destroy" {
          capabilities = ["update"]
        }
        EOT
      ]
    ) : trimspace(block)])
  }
}

resource "vault_policy" "role" {
  for_each = var.enabled ? var.roles : {}

  name   = "${var.name_prefix}${each.key}"
  policy = local.role_policies[each.key]
}

# Full rights for the human administrator's login, which is attached separately; automation never gets this policy
resource "vault_policy" "admin" {
  count = var.enabled ? 1 : 0

  name   = "${var.name_prefix}admin"
  policy = <<-EOT
    path "*" {
      capabilities = ["create", "read", "update", "delete", "list", "patch", "sudo"]
    }
    EOT
}

# The KV version 2 store the tier policies read from, one folder per tier
resource "vault_mount" "kv" {
  count = var.enabled ? 1 : 0

  path        = var.kv_mount
  type        = "kv"
  options     = { version = "2" }
  description = "Secrets, one folder per tier"
}

# Secrets only people use (restore passwords, recovery codes); no tier policy names this mount, so only the admin policy reads it
resource "vault_mount" "admin_kv" {
  count = var.enabled ? 1 : 0

  path        = var.admin_kv_mount
  type        = "kv"
  options     = { version = "2" }
  description = "Secrets for people only; no automation reads these"
}

# Its own AppRole mount, so the tiers never share or clash with a hand-made one
# Username and password logins for people; users and passwords are made by hand, so no password reaches the code or the state
resource "vault_auth_backend" "userpass" {
  count = var.enabled ? 1 : 0

  type        = "userpass"
  path        = var.userpass_mount
  description = "People: admin logins, users made by hand"
}

resource "vault_auth_backend" "approle" {
  count = var.enabled ? 1 : 0

  type        = "approle"
  path        = var.approle_mount
  description = "Automation runners, one role per tier"
}

# Secret IDs and tokens only work from the runner's own address, and tokens live an hour at most
resource "vault_approle_auth_backend_role" "role" {
  for_each = var.enabled ? var.roles : {}

  backend               = vault_auth_backend.approle[0].path
  role_name             = each.key
  token_policies        = [vault_policy.role[each.key].name]
  token_ttl             = var.token_ttl
  token_max_ttl         = var.token_ttl
  token_bound_cidrs     = each.value.cidrs
  secret_id_bound_cidrs = each.value.cidrs
  secret_id_ttl         = var.secret_id_ttl
  token_type            = "service"
}

# Keeps the existing single resources in place now that enabled can switch them off
moved {
  from = vault_policy.admin
  to   = vault_policy.admin[0]
}

moved {
  from = vault_auth_backend.approle
  to   = vault_auth_backend.approle[0]
}

# SSH certificate signer: OpenBao makes and keeps the CA's private key, so only the public key reaches the state
resource "vault_mount" "ssh" {
  count = var.enabled && length(var.ssh_cert_roles) > 0 ? 1 : 0

  path        = var.ssh_mount
  type        = "ssh"
  description = "Short-lived SSH user certificates for automation accounts"
}

resource "vault_ssh_secret_backend_ca" "ssh" {
  count = length(vault_mount.ssh)

  backend              = vault_mount.ssh[0].path
  generate_signing_key = true
  key_type             = "ed25519"
}

# One role per automation account: user certificates for that account only, from the runner's address, with no extensions
resource "vault_ssh_secret_backend_role" "ssh" {
  for_each = length(vault_mount.ssh) > 0 ? var.ssh_cert_roles : {}

  backend                  = vault_mount.ssh[0].path
  name                     = each.key
  key_type                 = "ca"
  allow_user_certificates  = true
  allow_host_certificates  = false
  allowed_users            = each.value.user
  default_user             = each.value.user
  allowed_extensions       = ""
  default_extensions       = {}
  allowed_critical_options = ""
  default_critical_options = { "source-address" = join(",", each.value.cidrs) }
  ttl                      = each.value.ttl
  max_ttl                  = each.value.max_ttl

  depends_on = [vault_ssh_secret_backend_ca.ssh]
}

# Kubernetes clusters' External Secrets: one Kubernetes login per cluster, checked against that cluster's own API, with a read-only policy
# No reviewer token is stored: OpenBao reviews each login with the caller's own token, which the cluster's auth-delegator binding allows
resource "vault_auth_backend" "kubernetes" {
  for_each = var.enabled ? var.kubernetes_clusters : {}

  type        = "kubernetes"
  path        = "kubernetes-${each.key}"
  description = "Kubernetes cluster ${each.key}"
}

resource "vault_kubernetes_auth_backend_config" "kubernetes" {
  for_each = vault_auth_backend.kubernetes

  backend              = each.value.path
  kubernetes_host      = var.kubernetes_clusters[each.key].host
  kubernetes_ca_cert   = var.kubernetes_clusters[each.key].ca_cert
  disable_local_ca_jwt = true
}

resource "vault_policy" "kubernetes" {
  for_each = vault_auth_backend.kubernetes

  name = "${var.name_prefix}kube-${each.key}"
  policy = join("\n\n", [for path in var.kubernetes_clusters[each.key].read : trimspace(<<-EOT
    path "${var.kv_mount}/data/${path}" {
      capabilities = ["read"]
    }
    EOT
  )])
}

# Only the External Secrets service account can log in, and its token lives an hour
resource "vault_kubernetes_auth_backend_role" "kubernetes" {
  for_each = vault_auth_backend.kubernetes

  backend                          = each.value.path
  role_name                        = var.kubernetes_clusters[each.key].role
  bound_service_account_names      = [var.kubernetes_clusters[each.key].service_account]
  bound_service_account_namespaces = [var.kubernetes_clusters[each.key].namespace]
  token_policies                   = [vault_policy.kubernetes[each.key].name]
  token_ttl                        = var.token_ttl
  token_max_ttl                    = var.token_ttl
}
