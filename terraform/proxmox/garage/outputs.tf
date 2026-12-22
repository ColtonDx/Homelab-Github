# Where the member ended up, for the inventory and DNS
output "garage_address" {
  description = "The member's static IPv4 address"
  value       = var.ip_address
}

output "garage_vmid" {
  description = "The member's Proxmox VMID"
  value       = proxmox_vm_qemu.garage.vmid
}

output "dns_reservations" {
  description = "Name, address and MAC of each VM, which build-project.yaml records in NetBox after an apply"
  value = [{
    name = proxmox_vm_qemu.garage.name
    ip   = var.ip_address
    mac  = proxmox_vm_qemu.garage.network[0].macaddr
  }]
}
