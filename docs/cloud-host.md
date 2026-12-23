# Running the lab on a cloud VM

The lab needs about 64 GB of RAM and nested virtualization. If your own machine
is smaller, rent a cloud VM for build sessions and stop it in between.

## Google Cloud (Terraform included)

```bash
cd infra/gcp-host
cp terraform.tfvars.example terraform.tfvars   # set project_id and your IP
terraform init
terraform apply
ssh lab@$(terraform output -raw external_ip)
```

The VM is `n2-highmem-8` (8 vCPU, 64 GB), Ubuntu 24.04, 400 GB balanced disk,
nested virtualization enabled, and only SSH open to your IP. It defaults to a
Spot VM, which costs much less but can be stopped by Google at any time; set
`spot = false` for uninterrupted sessions. Check current pricing for your region
before you start.

Stop it between sessions to pay only for disk storage:

```bash
gcloud compute instances stop proxmox-openstack-lab-host --zone us-west1-b
gcloud compute instances start proxmox-openstack-lab-host --zone us-west1-b
```

Open the UIs from your laptop through SSH:

```bash
scripts/tunnel.sh lab@<external-ip>
```

## Other options

- **Azure:** Dv5/Ev5 sizes support nested virtualization (an E8s_v5 has 64 GB).
- **A rented dedicated server** with 64 GB or more works the same way as a local machine.
- **A smaller local machine:** reduce `vm_memory_mb` in the inventory and skip
  `make openstack`; Proxmox, Ceph, Terraform and monitoring fit in about 24 GB.
