#!/usr/bin/env bash
# Start of a work session: create the platform stack, then hand the cluster to Argo CD.
#   scripts/session-up.sh              # prod
#   ENV=dev scripts/session-up.sh      # another environment (see infra/platform/envs/)
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/tf.sh platform apply -auto-approve
$(scripts/tf.sh platform output -raw configure_kubectl)

# Before Argo CD: CargoLens pods wait until Kyverno's image policies are ready (see the file)
kubectl apply -f gitops/bootstrap/cargolens-admission-gate.yaml

# An empty Helm configuration of its own: even with --repo, Helm reads the cached index of every repository in the
# user's list and stops if one is missing.
helm_home=$(mktemp -d); trap 'rm -rf "$helm_home"' EXIT
export HELM_REPOSITORY_CONFIG="$helm_home/repositories.yaml" HELM_REPOSITORY_CACHE="$helm_home/cache"
helm upgrade --install argocd argo-cd --repo https://argoproj.github.io/argo-helm --namespace argocd --create-namespace \
  --version 10.18.0 -f gitops/bootstrap/argocd-values.yaml --wait --timeout 10m

# Only the Kubernetes objects: argocd-values.yaml in the same folder is a Helm values file, not a manifest.
kubectl apply -f gitops/bootstrap/karpenter-oci-repo.yaml -f gitops/bootstrap/root.yaml -f gitops/bootstrap/apps-root.yaml
echo "Argo CD is syncing. Watch with: kubectl -n argocd get applications -w"
