# Values arrive from lab.auto.tfvars.json, which the 30-api-access playbook
# renders from inventory/group_vars/all.yml. Edit the inventory, not this file.

variable "pve_endpoint" {
  description = "Proxmox API URL, for example https://10.10.0.11:8006/"
  type        = string
}

variable "pve_api_token" {
  description = "API token in the form user@realm!tokenid=secret"
  type        = string
  sensitive   = true
}

variable "pve_nodes" {
  description = "Proxmox node name to management IP"
  type        = map(string)
}

variable "ssh_private_key_path" {
  type = string
}

variable "ssh_public_key_path" {
  type = string
}

variable "vm_datastore" {
  description = "Proxmox storage ID for VM disks (the Ceph RBD pool)"
  type        = string
  default     = "vm-pool"
}

variable "image_datastore" {
  description = "Node-local storage that holds the downloaded cloud image"
  type        = string
  default     = "local"
}

variable "ubuntu_image_url" {
  type    = string
  default = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
}

variable "mgmt_gateway" {
  type = string
}

variable "dns_servers" {
  type = list(string)
}

variable "vms" {
  description = "VMs to create. NIC order: net0 mgmt (ens18), net1 Ceph (ens19), net2 provider (ens20)."
  type = map(object({
    node         = string
    vm_id        = number
    cores        = number
    memory_mb    = number
    disk_gb      = number
    ip           = string
    ceph_ip      = string
    provider_nic = bool
  }))

  validation {
    condition     = alltrue([for vm in values(var.vms) : !vm.provider_nic || vm.ceph_ip != ""])
    error_message = "A VM with a provider NIC also needs a ceph_ip, so the provider NIC is always ens20."
  }
}
