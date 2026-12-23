# One cloud VM with nested virtualization that stands in for the 64 GB lab host.
# Stop it between sessions: you pay for running hours plus disk storage.

resource "google_compute_instance" "lab_host" {
  name             = var.name
  machine_type     = var.machine_type
  min_cpu_platform = "Intel Cascade Lake"
  tags             = ["lab-host"]

  advanced_machine_features {
    enable_nested_virtualization = true
  }

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2404-lts-amd64"
      size  = var.boot_disk_gb
      type  = "pd-balanced"
    }
  }

  network_interface {
    network = "default"
    access_config {}
  }

  scheduling {
    provisioning_model          = var.spot ? "SPOT" : "STANDARD"
    preemptible                 = var.spot
    automatic_restart           = !var.spot
    on_host_maintenance         = "TERMINATE"
    instance_termination_action = var.spot ? "STOP" : null
  }

  metadata = {
    ssh-keys = "${var.ssh_user}:${trimspace(file(pathexpand(var.ssh_public_key_path)))}"
  }
}

# Only SSH is exposed. Reach the Proxmox UI, Horizon and Grafana through an
# SSH tunnel (scripts/tunnel.sh).
resource "google_compute_firewall" "lab_ssh" {
  name          = "${var.name}-ssh"
  network       = "default"
  source_ranges = [var.allowed_ssh_cidr]
  target_tags   = ["lab-host"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}
