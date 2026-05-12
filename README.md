# Web Services

This repository includes a WordPress deployment with Kubernetes manifests and a Helm chart.

## Helm

The Helm chart is available at `helm/wordpress`.

Install with the dev values file (non-secret settings) plus a **local** secrets file (never committed):

```bash
cp helm/wordpress/values-dev.secrets.example.yaml helm/wordpress/values-dev.secrets.yaml
# Edit values-dev.secrets.yaml with real DB password and WordPress salts, then:
helm install wordpress ./helm/wordpress --namespace dev --create-namespace \
  -f helm/wordpress/values-dev.yaml \
  -f helm/wordpress/values-dev.secrets.yaml
```

Install with the prod values file:

```bash
cp helm/wordpress/values-prod.secrets.example.yaml helm/wordpress/values-prod.secrets.yaml
# Edit values-prod.secrets.yaml, then:
helm install wordpress ./helm/wordpress --namespace prod --create-namespace \
  -f helm/wordpress/values-prod.yaml \
  -f helm/wordpress/values-prod.secrets.yaml
```

Upgrade with the appropriate values file:

```bash
helm upgrade wordpress ./helm/wordpress --namespace dev \
  -f helm/wordpress/values-dev.yaml \
  -f helm/wordpress/values-dev.secrets.yaml
helm upgrade wordpress ./helm/wordpress --namespace prod \
  -f helm/wordpress/values-prod.yaml \
  -f helm/wordpress/values-prod.secrets.yaml
```
