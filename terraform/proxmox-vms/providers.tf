provider "proxmox" {
  endpoint  = var.pve_endpoint
  api_token = var.pve_api_token
  insecure  = true # lab cluster uses Proxmox's self-signed certificate

  # Some operations (disk import from a downloaded image) run over SSH.
  ssh {
    agent       = false
    username    = "root"
    private_key = file(var.ssh_private_key_path)

    dynamic "node" {
      for_each = var.pve_nodes
      content {
        name    = node.key
        address = node.value
      }
    }
  }
}
