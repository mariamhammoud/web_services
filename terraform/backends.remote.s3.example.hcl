# Optional remote backend — copy snippets into versions.tf when you have S3 (or MinIO).
#
# 1. Create bucket + IAM/credentials for terraform state only.
# 2. Replace bucket/region/key below.
# 3. Migrate: terraform init -migrate-state
#
# Example for versions.tf (replace the local backend block):

# terraform {
#   backend "s3" {
#     bucket                      = "your-terraform-state-bucket"
#     key                         = "web_services/proxmox/terraform.tfstate"
#     region                      = "eu-west-1"
#     encrypt                     = true
#     skip_credentials_validation = false
#     skip_metadata_api_check     = false
#   }
# }

# MinIO on LAN example:
#   endpoint = "https://minio.example.com"
#   skip_credentials_validation = true
#   skip_metadata_api_check     = true
#   skip_region_validation      = true
#   use_path_style              = true
