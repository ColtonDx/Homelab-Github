# Builds the HashiCorp Vault VM on Proxmox from a cloud-init template; ansible/playbooks/terraform/build-project.yaml applies this and then installs Vault with app-vault.yaml
# Normally run through ansible/playbooks/terraform/build-project.yaml, which fills variables from the inventory, NetBox and Vault as sources.yaml describes
# A direct run needs AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY and AWS_ENDPOINT_URL_S3 for Garage, TF_VAR_proxmox_api_url, TF_VAR_proxmox_api_token_id and TF_VAR_proxmox_api_token_secret, and site values in terraform.tfvars
# Rebuilding while Vault is down: build-project.yaml with tf_backend=local, the Proxmox credentials in tf_vars from a file (-e @file), and ip_address and ip_prefix set so NetBox is not needed
# The import block at the end adopts the existing VM on the first apply; set adopt_existing_vm to false to build a new VM instead

terraform {
  # The import block below uses for_each, which needs Terraform 1.7 or later
  required_version = ">= 1.7.0"

  # Garage stores the state; its endpoint and credentials come from the AWS_* environment variables
  backend "s3" {
    bucket                      = "terraform"
    key                         = "vault.tfstate"
    region                      = "garage"
    skip_requesting_account_id  = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    use_path_style              = true
  }

  # Same provider and version as the adhoc-vm module; 3.0.2 is required for Proxmox 9
  required_providers {
    proxmox = {
      source  = "telmate/proxmox"
      version = "3.0.2-rc06"
    }
  }
}

# Credentials come from TF_VAR_* environment variables, so they never appear in files
provider "proxmox" {
  pm_api_url          = var.proxmox_api_url
  pm_api_token_id     = var.proxmox_api_token_id
  pm_api_token_secret = var.proxmox_api_token_secret
  pm_tls_insecure     = false
}

# Vault holds every other service's secrets, so it gets a dedicated VM rather than a container, per the design doc
resource "proxmox_vm_qemu" "vault" {
  name        = var.vm_name
  vmid        = var.vm_id
  target_node = var.target_node
  description = var.description
  tags        = var.tags

  # Proxmox's own defaults (any order, default delay and timeout); the provider always reads this block back, so leaving it out shows a change on every plan
  startup_shutdown {}

  # Cloned once from the template; ignored afterwards, see lifecycle below
  clone      = var.template_name
  full_clone = true

  # Every other service reads its secrets from Vault, so it must come back on its own after a host reboot
  start_at_node_boot = var.start_at_node_boot

  os_type    = "cloud-init"
  qemu_os    = "other"
  bios       = "seabios"
  boot       = "order=scsi0"
  scsihw     = "virtio-scsi-pci"
  memory     = var.memory
  balloon    = 0
  agent      = 1
  hotplug    = "network,disk,usb"
  tablet     = true
  kvm        = true
  protection = true # Proxmox refuses to delete the VM or its disks, even from its UI, while this is on

  cpu {
    cores   = var.cores
    sockets = 1
    # A fixed CPU model every node supports, so the VM can live-migrate between hosts with different CPUs ("host" cannot)
    type = "x86-64-v3"
    numa = false
  }

  # Console over the serial port, which cloud images expect
  serial {
    id   = 0
    type = "socket"
  }

  vga {
    type = "serial0"
  }

  disks {
    ide {
      ide3 {
        cloudinit {
          storage = var.storage_pool
        }
      }
    }

    scsi {
      scsi0 {
        disk {
          size      = var.os_disk_size
          storage   = var.storage_pool
          replicate = false
        }
      }
    }
  }

  # A static address, so DNS and the reverse proxy always find Vault in the same place
  ipconfig0 = "ip=${var.ip_address}/${var.ip_prefix},gw=${var.gateway}"
  ciupgrade = false

  network {
    id      = 0
    model   = "virtio"
    bridge  = var.bridge
    macaddr = var.mac_address != "" ? var.mac_address : null
  }

  # Never reboot the VM to apply a change; changes that need a restart wait for a planned one
  automatic_reboot = false

  lifecycle {
    # Refuse any plan that would destroy or replace this VM
    prevent_destroy = true

    # The template only matters at creation; the description, disks, network, cloud-init and console settings are left as they are on the live VM so an apply cannot disturb them
    ignore_changes = [
      clone, full_clone, description,
      disks, network, ipconfig0, ciupgrade, os_type,
      serial, vga, boot, scsihw, bios, startup_shutdown,
    ]
  }
}

# Takes the existing VM into state rather than creating a second one; does nothing once the VM is in state
import {
  for_each = var.adopt_existing_vm ? toset([tostring(var.vm_id)]) : toset([])
  to       = proxmox_vm_qemu.vault
  id       = "${var.target_node}/qemu/${each.value}"
}
