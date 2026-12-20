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

variable "template_name" {
  type        = string
  description = "Cloud-init template to clone when building the VM from scratch"
}

variable "storage_pool" {
  type        = string
  description = "Storage for the OS and cloud-init disks"
}

variable "cloudinit_storage" {
  type        = string
  description = "Storage for the cloud-init disk when it differs from storage_pool (e.g. node-local storage)"
  default     = null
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
  default     = "Frigate"
}

variable "vm_id" {
  type        = number
  description = "Proxmox VMID"
  default     = 506
}

variable "description" {
  type        = string
  description = "Proxmox description"
  default     = "Frigate NVR (camera recording and object detection), managed by Terraform"
}

variable "tags" {
  type        = string
  description = "Semicolon-separated Proxmox tags"
  default     = "terraform"
}

variable "cores" {
  type        = number
  description = "CPU cores"
  default     = 4
}

variable "memory" {
  type        = number
  description = "Memory in MB; the detector and the camera stream buffers are the main users"
  default     = 6144
}

variable "os_disk_size" {
  type        = string
  description = "OS disk size; recordings go to network storage, so this holds only the OS, the image and Frigate's database"
  default     = "32G"
}

variable "bridge" {
  type        = string
  description = "Network bridge"
  default     = "vmbr0"
}

variable "start_at_node_boot" {
  type        = bool
  description = "Start the VM when its Proxmox node boots"
  default     = true
}

variable "gpu_mapping" {
  type        = string
  description = "Proxmox PCI resource mapping of a GPU to pass through for detection and video decoding; empty for none. A VM with a passed-through device cannot live-migrate, so it stays on its node and shuts down with it"
  default     = ""
}

variable "cpu_type" {
  type        = string
  description = "CPU model the VM sees; x86-64-v2-AES for hosts without AVX2 (e.g. Celeron N5100), x86-64-v3 otherwise"
  default     = "x86-64-v2-AES"
}

variable "adopt_existing_vm" {
  type        = bool
  description = "Import the VM that already has vm_id on target_node instead of creating it; set false when building it from scratch"
  default     = true
}
