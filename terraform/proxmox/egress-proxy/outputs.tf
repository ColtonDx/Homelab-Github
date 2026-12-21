# Where the proxy ended up, for the inventory and DNS
output "egress_proxy_address" {
  description = "The proxy's static IPv4 address"
  value       = var.ip_address
}

output "egress_proxy_vmid" {
  description = "The proxy's Proxmox VMID"
  value       = proxmox_vm_qemu.egress_proxy.vmid
}

output "dns_reservations" {
  description = "Name, address and MAC of each VM, which build-project.yaml records in NetBox after an apply"
  value = [{
    name = proxmox_vm_qemu.egress_proxy.name
    ip   = var.ip_address
    mac  = proxmox_vm_qemu.egress_proxy.network[0].macaddr
  }]
}
