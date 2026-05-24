resource "kubernetes_namespace" "ingress" {
  metadata {
    name = var.ingress_namespace
    labels = {
      "app.kubernetes.io/managed-by" = "terraform"
    }
  }
}

resource "kubernetes_namespace" "data" {
  metadata {
    name = var.data_namespace
    labels = {
      "app.kubernetes.io/managed-by" = "terraform"
    }
  }
}
