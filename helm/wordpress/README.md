# WordPress Helm Chart

This chart deploys the WordPress application with a Deployment, Service, ConfigMap, Secret, and Ingress.

## Install

```bash
helm install wordpress ./helm/wordpress --namespace dev --create-namespace
```

## Override values

```bash
helm install wordpress ./helm/wordpress --namespace dev --create-namespace \
  --set image.tag=dev \
  --set wordpress.dbPassword=supersecret \
  --set ingress.hosts[0].host=dev.wp.cloud-ip.cc
```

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
