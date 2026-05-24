# In-cluster load balancer + database (rubric) via Helm in the same root module.
# Disabled by default; set manage_kubernetes_platform = true and kubeconfig_path on terraform-runner.

variable "manage_kubernetes_platform" {
  type        = bool
  description = "Manage ingress-nginx (LB) and optional in-cluster MariaDB via Helm. Requires a working kubeconfig."
  default     = false
}

variable "kubeconfig_path" {
  type        = string
  description = "Path to kubeconfig (e.g. /etc/rancher/k3s/k3s.yaml copied to terraform-runner)."
  default     = ""
}

variable "kubernetes_platform_namespace_ingress" {
  type    = string
  default = "ingress-nginx"
}

variable "kubernetes_platform_namespace_data" {
  type    = string
  default = "data"
}

variable "deploy_in_cluster_mariadb" {
  type        = bool
  description = "When true, deploy Bitnami MariaDB via Helm (in addition to k8s-worker-mariadb VM)."
  default     = false
}

module "kubernetes_platform" {
  source = "./modules/kubernetes_platform"
  count  = var.manage_kubernetes_platform ? 1 : 0

  providers = {
    kubernetes = kubernetes.platform
    helm       = helm.platform
  }

  ingress_namespace          = var.kubernetes_platform_namespace_ingress
  data_namespace             = var.kubernetes_platform_namespace_data
  deploy_in_cluster_mariadb  = var.deploy_in_cluster_mariadb
  mariadb_auth_root_password = var.mariadb_auth_root_password
  mariadb_auth_database      = var.mariadb_auth_database
  mariadb_auth_username      = var.mariadb_auth_username
  mariadb_auth_password      = var.mariadb_auth_password
}

variable "mariadb_auth_root_password" {
  type        = string
  default     = ""
  sensitive   = true
  description = "Root password when deploy_in_cluster_mariadb = true (use TF_VAR_ or tfvars)."
}

variable "mariadb_auth_database" {
  type    = string
  default = "wordpress"
}

variable "mariadb_auth_username" {
  type    = string
  default = "wpuser"
}

variable "mariadb_auth_password" {
  type      = string
  default   = ""
  sensitive = true
}
