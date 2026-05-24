# Terraform — single root module (Proxmox + optional K8s platform)

See **[docs/terraform.md](../docs/terraform.md)** for setup and import. For the assignment rubric (VPC, LB, DB, k8s in one module), see **[docs/terraform-rubric-compliance.md](../docs/terraform-rubric-compliance.md)**.

```bash
cp terraform.tfvars.example terraform.tfvars
bash ../scripts/terraform-init.sh
bash ../scripts/terraform-import-existing.sh   # existing cluster
terraform plan
```
