output "ingress_nginx_release" {
  value = helm_release.ingress_nginx.name
}

output "ingress_class" {
  value = "nginx"
}

output "mariadb_release" {
  value = try(helm_release.mariadb[0].name, null)
}

output "mariadb_service" {
  value = var.deploy_in_cluster_mariadb ? "mariadb.${var.data_namespace}.svc.cluster.local:3306" : null
}
