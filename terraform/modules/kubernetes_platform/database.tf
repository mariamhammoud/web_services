# Rubric: databases.
# Primary DB host in this project is often the k8s-worker-mariadb VM (see vms.tf).
# Optional in-cluster MariaDB for greenfield / demo when deploy_in_cluster_mariadb = true.

resource "helm_release" "mariadb" {
  count = var.deploy_in_cluster_mariadb ? 1 : 0

  name       = "mariadb"
  namespace  = kubernetes_namespace.data.metadata[0].name
  repository = "https://charts.bitnami.com/bitnami"
  chart      = "mariadb"
  version    = "20.2.1"

  wait    = true
  timeout = 600

  set_sensitive {
    name  = "auth.rootPassword"
    value = var.mariadb_auth_root_password
  }

  set_sensitive {
    name  = "auth.password"
    value = var.mariadb_auth_password
  }

  set {
    name  = "auth.database"
    value = var.mariadb_auth_database
  }

  set {
    name  = "auth.username"
    value = var.mariadb_auth_username
  }

  set {
    name  = "primary.persistence.enabled"
    value = "true"
  }

  set {
    name  = "primary.persistence.size"
    value = "8Gi"
  }
}
