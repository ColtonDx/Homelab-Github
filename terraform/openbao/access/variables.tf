variable "vault_address" {
  type        = string
  description = "The Vault this project manages, e.g. https://vault.example.com:8200; VAULT_ADDR is ignored"
}

variable "vault_token" {
  type        = string
  default     = null
  sensitive   = true
  description = "Token for the Vault at vault_address, with rights to write policies and AppRoles; null falls back to VAULT_TOKEN"
}

variable "enabled" {
  type        = bool
  description = "False removes everything this project manages from the Vault it points at, e.g. before pointing it at another Vault"
  default     = true
}

variable "kv_mount" {
  type        = string
  description = "KV version 2 mount that holds the secrets"
  default     = "secret"
}

variable "admin_kv_mount" {
  type        = string
  description = "KV version 2 mount for secrets only people use; no tier policy can read it"
  default     = "admin"
}

variable "approle_mount" {
  type        = string
  description = "Path of the AppRole auth mount for the automation runners"
  default     = "runners"
}

variable "userpass_mount" {
  type        = string
  default     = "userpass"
  description = "Mount path of the username and password login for people"
}

variable "name_prefix" {
  type        = string
  description = "Prefix for the policy names, so they stand apart from hand-made ones"
  default     = "iac-"
}

variable "roles" {
  type = map(object({
    # KV paths (under kv_mount, without data/) the tier reads; a trailing * covers everything below
    read = list(string)
    # Other Vault paths and capabilities, e.g. an SSH signing role
    extra = optional(list(object({
      path         = string
      capabilities = list(string)
    })), [])
    # Addresses (CIDR) the tier's runner logs in from
    cidrs = list(string)
  }))
  description = "One entry per automation tier: what it reads and where its runner logs in from"
}

variable "token_ttl" {
  type        = number
  description = "Lifetime of a runner's Vault token in seconds; it cannot be renewed past this"
  default     = 3600
}

variable "secret_id_ttl" {
  type        = number
  description = "Lifetime of a secret ID in seconds; the runner replaces its own well before this"
  default     = 2592000
}

variable "ssh_mount" {
  type        = string
  description = "Path of the SSH certificate signer mount"
  default     = "ssh-client-signer"
}

variable "ssh_cert_roles" {
  type = map(object({
    # The one account a certificate may log in as
    user = string
    # Addresses (CIDR) a certificate works from, written into it as source-address
    cidrs = list(string)
    # Certificate lifetime and the most a caller may ask for, in seconds: OpenBao reports them in seconds, so a unit (30m) shows as a change on every plan
    ttl     = optional(string, "1800")
    max_ttl = optional(string, "3600")
  }))
  description = "SSH signing roles by name; empty means no signer"
  default     = {}
}

variable "kubernetes_clusters" {
  type = map(object({
    # The cluster's API address and its CA certificate (PEM, public), as bootstrap-secrets.yaml shows them
    host    = string
    ca_cert = string
    # KV paths (under kv_mount, without data/) the cluster may read; a trailing * covers everything below
    read = list(string)
    # The role and the one service account allowed to use it
    role            = optional(string, "external-secrets")
    service_account = optional(string, "external-secrets")
    namespace       = optional(string, "external-secrets")
  }))
  description = "Kubernetes clusters whose External Secrets read from OpenBao, by cluster name (login path kubernetes-<name>)"
  default     = {}
}
