# Design decisions

**Proxmox VE installed on Debian, not from the ISO.** The ISO installer is
interactive. Starting from the Debian 13 cloud image with cloud-init and following
the official "Install Proxmox VE on Debian 13 Trixie" procedure makes the whole
build repeatable from Git.

**Three nodes.** Corosync and Ceph monitors both need a majority. Three is the
smallest cluster that survives one node failure without split-brain.

**Ceph size 3, min_size 2.** Every object has three copies on three hosts; I/O
continues with two. With min_size 1 a single surviving copy could accept writes
and then be lost.

**A separate Ceph network.** Replication traffic stays off the management
network. It is a bridge (`vmbr2`) rather than a plain NIC so the OpenStack VM can
join it when Glance and Cinder use the Proxmox Ceph cluster.

**Interfaces found by MAC address.** NIC names depend on PCI layout. Fixed MACs
from libvirt and a MAC lookup in Ansible remove the guesswork.

**Terraform for VMs, Ansible for configuration.** Terraform tracks what exists
(VMs, disks, NICs) and shows a plan before changing it. Ansible configures what
runs inside. The inventory is the single source of truth: Ansible renders
Terraform's variables from it.

**Least-privilege API tokens.** Terraform uses a custom role with only the
privileges the provider needs; the Proxmox exporter uses the read-only
`PVEAuditor` role. Secrets live in `artifacts/`, which is gitignored.

**Kolla-Ansible all-in-one.** Kolla runs every OpenStack service as a container,
so the deployment is reproducible and upgrades are image swaps. All-in-one keeps
the RAM budget realistic; the same globals scale to multinode.

**`nova_compute_virt_type: qemu`.** OpenStack instances run three levels deep.
Software emulation is slow but always works; `kvm` is a one-line change when the
hardware allows it.

**Blackbox probes next to metrics.** A service can report healthy metrics while
its API refuses requests. Probing the Proxmox UI, Keystone and Horizon catches that.

## Limits

- Everything runs on one physical machine, so it demonstrates software failure
  handling, not hardware redundancy.
- OpenStack is all-in-one, so OpenStack itself has no high availability; the VM it
  runs in does, through Proxmox HA and Ceph.
- Self-signed certificates and an isolated lab network; not hardened for internet exposure.
