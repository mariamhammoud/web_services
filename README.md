# Web Services

This repository includes a WordPress deployment with Kubernetes manifests and a Helm chart.

## Helm

The Helm chart is available at `helm/wordpress`.

Install with the dev values file:

```bash
helm install wordpress ./helm/wordpress --namespace dev --create-namespace -f helm/wordpress/values-dev.yaml
```

Install with the prod values file:

```bash
helm install wordpress ./helm/wordpress --namespace prod --create-namespace -f helm/wordpress/values-prod.yaml
```

Upgrade with the appropriate values file:

```bash
helm upgrade wordpress ./helm/wordpress --namespace dev -f helm/wordpress/values-dev.yaml
```
```
helm upgrade wordpress ./helm/wordpress --namespace prod -f helm/wordpress/values-prod.yaml
```
