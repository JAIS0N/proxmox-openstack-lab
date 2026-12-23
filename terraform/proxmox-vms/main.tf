locals {
  vm_nodes = toset([for vm in values(var.vms) : vm.node])
}

# Download the Ubuntu 24.04 cloud image once to each node that hosts a VM.
resource "proxmox_virtual_environment_download_file" "ubuntu" {
  for_each = local.vm_nodes

  node_name    = each.value
  datastore_id = var.image_datastore
  content_type = "iso"
  file_name    = "noble-server-cloudimg-amd64.img"
  url          = var.ubuntu_image_url
  overwrite    = false
}

resource "proxmox_virtual_environment_vm" "vm" {
  for_each = var.vms

  name            = each.key
  node_name       = each.value.node
  vm_id           = each.value.vm_id
  description     = "Managed by Terraform (proxmox-openstack-lab)"
  tags            = ["lab", "terraform", each.key]
  on_boot         = true
  stop_on_destroy = true

  operating_system {
    type = "l26"
  }

  cpu {
    cores = each.value.cores
    type  = "host"
  }

  memory {
    dedicated = each.value.memory_mb
  }

  agent {
    enabled = false
  }

  # Ubuntu cloud images expect a serial console.
  serial_device {}

  disk {
    datastore_id = var.vm_datastore
    file_id      = proxmox_virtual_environment_download_file.ubuntu[each.value.node].id
    interface    = "virtio0"
    discard      = "on"
    size         = each.value.disk_gb
  }

  # net0 -> ens18: management
  network_device {
    bridge = "vmbr0"
    model  = "virtio"
  }

  # net1 -> ens19: Ceph network (only for VMs that talk to Ceph directly)
  dynamic "network_device" {
    for_each = each.value.ceph_ip != "" ? [1] : []
    content {
      bridge = "vmbr2"
      model  = "virtio"
    }
  }

  # net2 -> ens20: OpenStack provider network, no IP (Neutron owns it)
  dynamic "network_device" {
    for_each = each.value.provider_nic ? [1] : []
    content {
      bridge   = "vmbr1"
      model    = "virtio"
      firewall = false
    }
  }

  initialization {
    datastore_id = var.vm_datastore

    dns {
      servers = var.dns_servers
    }

    ip_config {
      ipv4 {
        address = "${each.value.ip}/24"
        gateway = var.mgmt_gateway
      }
    }

    dynamic "ip_config" {
      for_each = each.value.ceph_ip != "" ? [1] : []
      content {
        ipv4 {
          address = "${each.value.ceph_ip}/24"
        }
      }
    }

    user_account {
      username = "ubuntu"
      keys     = [trimspace(file(var.ssh_public_key_path))]
    }
  }

  lifecycle {
    ignore_changes = [disk[0].file_id]
  }
}
