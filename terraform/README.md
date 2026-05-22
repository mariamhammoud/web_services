# Terraform — Proxmox cluster VMs

See **[docs/terraform.md](../docs/terraform.md)** for setup, import workflow, and boundaries vs k8s/Docker.

```bash
cp terraform.tfvars.example terraform.tfvars
bash ../scripts/terraform-init.sh
bash ../scripts/terraform-import-existing.sh   # existing cluster
terraform plan
```
