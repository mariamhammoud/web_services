# Kubernetes Manifests

This directory contains Kubernetes manifests for the WordPress application deployment and cluster support resources.

## Contents

- `namespaces.yaml` — Namespace definitions for the cluster.
- `cert-manager/` — Certificate management resources for issuing TLS certificates.
- `dev/` — Development environment manifests:
  - `configmap.yaml`
  - `deployment.yaml`
  - `ingress.yaml`
  - `secret.yaml`
  - `service.yaml`
- `prod/` — Not checked in here; use the Helm chart with `helm/wordpress/values-prod.yaml`, or add a `k8s/prod/` tree alongside `dev/` if you want raw manifests for production.

## Usage

1. Create namespaces:

   ```bash
   kubectl apply -f k8s/namespaces.yaml
   ```

2. Install or verify Cert-Manager, then apply the issuer configuration (if using TLS):

   ```bash
   kubectl apply -f k8s/cert-manager/cluster-issuer.yaml
   ```

3. Deploy an environment:

   ```bash
   kubectl apply -f k8s/dev/
   ```

   or

   ```bash
   kubectl apply -f k8s/prod/   # only if you maintain prod manifests in this repo
   ```

## Notes

- Raw manifests under `k8s/dev/` are for development; production is normally deployed via Helm (`values-prod.yaml`) unless you add `k8s/prod/`.
- `ingress.yaml` is configured for TLS and host routing.
- Secrets are expected to be provided in the environment `secret.yaml` manifests.
- If TLS certificate issuance fails, verify that the ingress host and DNS are properly configured.

## Validation

To confirm resources are created successfully:

```bash
kubectl get namespaces
kubectl get all -n dev
kubectl get all -n prod
```