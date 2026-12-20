# Builds the Frigate NVR VM, which records the IP cameras to network storage, on Proxmox from a cloud-init template
# Normally run through ansible/playbooks/terraform/build-project.yaml, which fills variables from the inventory, NetBox and Vault as sources.yaml describes
# A direct run needs AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY and AWS_ENDPOINT_URL_S3 for Garage, TF_VAR_proxmox_api_url, TF_VAR_proxmox_api_token_id and TF_VAR_proxmox_api_token_secret, and site values in terraform.tfvars
# Recordings live on an NFS share and the configuration is in code, so a rebuild loses nothing

terraform {
  # Garage stores the state; its endpoint and credentials come from the AWS_* environment variables
  backend "s3" {
    bucket                      = "terraform"
    key                         = "frigate.tfstate"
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
      version = "3.0.2-rc10"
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

# Object detection is CPU-heavy, so the NVR runs on its own VM rather than on a shared Docker host
resource "proxmox_vm_qemu" "nvr" {
  name        = var.vm_name
  vmid        = var.vm_id
  target_node = var.target_node
  description = var.description
  tags        = var.tags

  # Cloned once from the template; ignored afterwards, see lifecycle below
  clone      = var.template_name
  full_clone = true

  # On by default, so recording resumes by itself after a node reboot
  start_at_node_boot = var.start_at_node_boot

  # Proxmox's own defaults (any order, default delay and timeout); the provider always reads this block back, so leaving it out shows a change on every plan
  startup_shutdown {}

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
    # A fixed CPU model the host supports ("host" would tie the VM to one CPU); x86-64-v2-AES for CPUs without AVX2
    type = var.cpu_type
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
      ide2 {
        cloudinit {
          storage = coalesce(var.cloudinit_storage, var.storage_pool)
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

  # The node's GPU, by its cluster resource mapping, for detection and video decoding; ties the VM to that node (no live migration)
  dynamic "pci" {
    for_each = var.gpu_mapping != "" ? [var.gpu_mapping] : []
    content {
      id         = 0
      mapping_id = pci.value
      pcie       = false
      rombar     = true
    }
  }

  # A static address, which the firewall rule to the camera network names
  ipconfig0 = "ip=${var.ip_address}/${var.ip_prefix},gw=${var.gateway}"
  ciupgrade = false

  network {
    id      = 0
    model   = "virtio"
    bridge  = var.bridge
    macaddr = var.mac_address != "" ? var.mac_address : null
  }

  # Never reboot the VM to apply a change; changes that need one wait for a planned shutdown and start
  automatic_reboot = false

  lifecycle {
    # Refuse any plan that would destroy or replace the VM, since it may have been restored from a backup rather than built here
    prevent_destroy = true

    # The template only matters at creation; disks and cloud-init are left as they are, so an adopted or restored VM is never rebuilt
    ignore_changes = [clone, full_clone, disks, ipconfig0, ciupgrade]
  }
}

# Takes an existing VM (e.g. one restored from a backup) into state rather than creating a second one; does nothing once it is in state
import {
  for_each = var.adopt_existing_vm ? toset([tostring(var.vm_id)]) : toset([])
  to       = proxmox_vm_qemu.nvr
  id       = "${var.target_node}/qemu/${each.value}"
}

# The VM this project managed before it moved hosts: dropped from state without deleting it, so it is removed by hand once no longer needed
removed {
  from = proxmox_vm_qemu.frigate

  lifecycle {
    destroy = false
  }
}
