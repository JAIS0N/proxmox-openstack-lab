# Build order: preflight -> host -> proxmox -> ceph -> api -> vms -> openstack -> monitoring -> verify
SHELL := /bin/bash
PLAY  := ansible-playbook -i inventory/hosts.yml
TFDIR := terraform/proxmox-vms

.PHONY: help preflight host proxmox ceph api vms openstack monitoring verify chaos all destroy-vms teardown lint

help: ## List targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-12s %s\n", $$1, $$2}'

preflight: ## Check CPU, nested virtualization, RAM, disk and tools
	./scripts/preflight.sh

host: ## Create libvirt networks and the three nested Proxmox VMs
	$(PLAY) ansible/playbooks/00-host.yml

proxmox: ## Install Proxmox VE 9, bridges, and form the cluster
	$(PLAY) ansible/playbooks/10-proxmox.yml

ceph: ## Deploy Ceph (3 mons, 3 mgrs, 3 OSDs) and the VM pool
	$(PLAY) ansible/playbooks/20-ceph.yml

api: ## Create API tokens and render Terraform variables
	$(PLAY) ansible/playbooks/30-api-access.yml

vms: ## Terraform: create the OpenStack and monitoring VMs on Proxmox
	cd $(TFDIR) && terraform init -upgrade && terraform apply

openstack: ## Deploy OpenStack all-in-one with Kolla-Ansible and boot a test VM
	$(PLAY) ansible/playbooks/50-openstack.yml

monitoring: ## Deploy Prometheus, Alertmanager and Grafana
	$(PLAY) ansible/playbooks/60-monitoring.yml

verify: ## Health-check every layer
	./scripts/verify.sh

chaos: ## Power off pve3 and prove the cluster keeps serving
	./scripts/chaos-node-down.sh pve3

all: preflight host proxmox ceph api vms openstack monitoring verify ## Full build

destroy-vms: ## Terraform destroy (OpenStack and monitoring VMs)
	cd $(TFDIR) && terraform destroy

teardown: ## Delete the nested Proxmox VMs and networks (keeps the base image)
	$(PLAY) ansible/playbooks/99-teardown.yml

lint: ## Static checks used in CI
	yamllint .
	ansible-lint
	terraform fmt -check -recursive
	ansible-playbook -i inventory/hosts.yml tests/render-templates.yml
	shellcheck scripts/*.sh
	promtool check rules ansible/roles/monitoring/files/rules/*.yml
