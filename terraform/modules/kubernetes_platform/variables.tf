variable "ingress_namespace" {
  type    = string
  default = "ingress-nginx"
}

variable "data_namespace" {
  type    = string
  default = "data"
}

variable "deploy_in_cluster_mariadb" {
  type    = bool
  default = false
}

variable "mariadb_auth_root_password" {
  type      = string
  sensitive = true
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
  sensitive = true
}
