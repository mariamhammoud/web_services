# WordPress Helm Chart

This chart deploys WordPress for dev and prod. It manages the WordPress Deployment, Service, ConfigMap, Secret, PVC, and Ingress. When `mariadb.enabled=true`, it also manages a MariaDB headless Service, Secret, StatefulSet, and StatefulSet PVC template.

When `certManager.enabled=true`, the chart creates cert-manager `Certificate` resources for the TLS entries in `ingress.tls`. The default values use the `letsencrypt-prod` ClusterIssuer.

## Secrets

Do not commit real passwords or salts. Copy the matching example file to a gitignored local file, edit it, and pass it as an extra `-f` values file.

Dev:

```bash
cp helm/wordpress/values-dev.secrets.example.yaml helm/wordpress/values-dev.secrets.yaml
```

Prod:

```bash
cp helm/wordpress/values-prod.secrets.example.yaml helm/wordpress/values-prod.secrets.yaml
```

For dev, `mariadb.password` can stay empty to reuse `wordpress.dbPassword` for the `wpuser` MariaDB account. Set `mariadb.rootPassword` separately.

## Install Or Upgrade

Before installing the chart, install cert-manager and apply the shared ClusterIssuer:

```bash
kubectl apply -f k8s/cert-manager/cluster-issuer.yaml
```

Dev:

```bash
helm upgrade --install wordpress ./helm/wordpress --namespace dev --create-namespace \
  -f helm/wordpress/values-dev.yaml \
  -f helm/wordpress/values-dev.secrets.yaml
```

Prod:

```bash
helm upgrade --install wordpress ./helm/wordpress --namespace prod --create-namespace \
  -f helm/wordpress/values-prod.yaml \
  -f helm/wordpress/values-prod.secrets.yaml
```

## Persistence

WordPress persistence is controlled by `persistence.enabled`. MariaDB persistence is created from the StatefulSet `volumeClaimTemplates` when `mariadb.enabled=true`.

```yaml
persistence:
  enabled: true
  size: 5Gi

mariadb:
  enabled: true
  size: 8Gi
```

## Validate

```bash
helm lint ./helm/wordpress -f helm/wordpress/values-dev.yaml -f helm/wordpress/values-dev.secrets.example.yaml
helm template wordpress ./helm/wordpress --namespace dev -f helm/wordpress/values-dev.yaml -f helm/wordpress/values-dev.secrets.example.yaml
```

## Uninstall

```bash
helm uninstall wordpress --namespace dev
```
