variable "proxmox_api_url" {
  type        = string
  description = "Proxmox API URL, e.g. https://pve.example.com:8006/api2/json"
}

variable "proxmox_api_token_id" {
  type        = string
  description = "Proxmox API token ID, e.g. terraform@pve!terraform"
}

variable "proxmox_api_token_secret" {
  type        = string
  description = "Proxmox API token secret"
  sensitive   = true
}

variable "target_node" {
  type        = string
  description = "Proxmox node the VM runs on"
}

variable "template_id" {
  type        = number
  description = "VMID of the cloud-init template to clone when building the VM; takes precedence over template_name (needed for a template on local storage)"
  default     = null
}

variable "template_name" {
  type        = string
  description = "Cloud-init template to clone when building the VM, if template_id is not set"
  default     = null
}

variable "storage_pool" {
  type        = string
  description = "Storage for the OS, data and cloud-init disks; local storage keeps the member independent of the NAS"
}

variable "ip_address" {
  type        = string
  description = "Static IPv4 address, without the prefix"
}

variable "gateway" {
  type        = string
  description = "Default gateway"
}

variable "ip_prefix" {
  type        = number
  description = "Subnet prefix length"
  default     = 24
}

variable "mac_address" {
  type        = string
  description = "MAC address to keep across rebuilds; empty lets Proxmox generate one"
  default     = ""
}

variable "vm_name" {
  type        = string
  description = "VM name"
  default     = "Garage-1"
}

variable "vm_id" {
  type        = number
  description = "Proxmox VMID"
}

variable "description" {
  type        = string
  description = "Proxmox description"
  default     = "Garage object storage cluster member, managed by Terraform"
}

variable "tags" {
  type        = string
  description = "Semicolon-separated Proxmox tags"
  default     = "terraform"
}

variable "cores" {
  type        = number
  description = "CPU cores"
  default     = 2
}

variable "memory" {
  type        = number
  description = "Memory in MB"
  default     = 2048
}

variable "os_disk_size" {
  type        = string
  description = "OS disk size; can grow but never shrink"
  default     = "16G"
}

variable "data_disk_size" {
  type        = string
  description = "Garage data disk size (metadata and objects); can grow but never shrink"
  default     = "100G"
}

variable "bridge" {
  type        = string
  description = "Network bridge"
  default     = "vmbr0"
}
