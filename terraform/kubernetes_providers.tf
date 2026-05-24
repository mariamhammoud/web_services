# Providers for modules/kubernetes_platform (passed via providers meta; not used when count = 0).

provider "kubernetes" {
  alias = "platform"

  config_path = var.kubeconfig_path
}

provider "helm" {
  alias = "platform"

  kubernetes {
    config_path = var.kubeconfig_path
  }
}
