variable "project_id" {
  type = string
}

variable "region" {
  type    = string
  default = "us-west1"
}

variable "zone" {
  type    = string
  default = "us-west1-b"
}

variable "name" {
  type    = string
  default = "proxmox-openstack-lab-host"
}

variable "machine_type" {
  description = "8 vCPU / 64 GB is the minimum that fits the whole lab"
  type        = string
  default     = "n2-highmem-8"
}

variable "boot_disk_gb" {
  type    = number
  default = 400
}

variable "spot" {
  description = "Use a Spot VM (much cheaper, can be stopped by Google at any time)"
  type        = bool
  default     = true
}

variable "ssh_user" {
  type    = string
  default = "lab"
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}

variable "allowed_ssh_cidr" {
  description = "Your public IP in CIDR form, for example 203.0.113.7/32"
  type        = string
}
