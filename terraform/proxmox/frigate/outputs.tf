# Where the server ended up, for the inventory and DNS
output "frigate_address" {
  description = "The Frigate VM's static IPv4 address"
  value       = var.ip_address
}

output "frigate_vmid" {
  description = "The Frigate VM's Proxmox VMID"
  value       = proxmox_vm_qemu.frigate.vmid
}

output "dns_reservations" {
  description = "Name, address and MAC of each VM, which build-project.yaml records in NetBox after an apply"
  value = [{
    name = proxmox_vm_qemu.frigate.name
    ip   = var.ip_address
    mac  = proxmox_vm_qemu.frigate.network[0].macaddr
  }]
}
