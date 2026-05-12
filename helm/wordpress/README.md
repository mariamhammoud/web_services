# WordPress Helm Chart

This chart deploys the WordPress application with a Deployment, Service, ConfigMap, Secret, and Ingress.

**Secrets:** Do not put real passwords or salts in Git. Copy `values-dev.secrets.example.yaml` or `values-prod.secrets.example.yaml` to `values-*-secrets.yaml` (gitignored), edit, and pass it as an extra `-f` file alongside `values-dev.yaml` / `values-prod.yaml`. Include `wordpress.installAdminPassword` when `wordpress.autoInstall` is `true`. You can also use `--set` / `--set-file` from CI so the chart still creates a normal Kubernetes `Secret` object in the cluster.

## Install

```bash
helm install wordpress ./helm/wordpress --namespace dev --create-namespace \
  -f helm/wordpress/values-dev.yaml \
  -f helm/wordpress/values-dev.secrets.yaml
```

## Override values

```bash
helm install wordpress ./helm/wordpress --namespace dev --create-namespace \
  --set image.tag=dev \
  --set wordpress.dbPassword=supersecret \
  --set ingress.hosts[0].host=dev.wp.cloud-ip.cc
```

For production, prefer a gitignored `values-dev.secrets.yaml` or CI secrets instead of `--set` in shell history.

## Persistence

This chart can create a PersistentVolumeClaim for WordPress file storage and an optional MariaDB PVC.

- WordPress PVC: `persistence.enabled=true`
- MariaDB PVC: `mariadb.enabled=true`

The defaults are:

```yaml
persistence:
  enabled: true
  accessModes:
    - ReadWriteOnce
  size: 5Gi
  storageClass: ""

mariadb:
  enabled: false
  accessModes:
    - ReadWriteOnce
  size: 8Gi
  storageClass: ""
```

## Upgrade

```bash
helm upgrade wordpress ./helm/wordpress --namespace dev
```

## Uninstall

```bash
helm uninstall wordpress --namespace dev
```
