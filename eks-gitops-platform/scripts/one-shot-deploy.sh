#!/bin/bash

set -euo pipefail

CLUSTER_NAME="eks-cluster"
REGION="us-west-2"

# Step 1: Set AWS credentials and region
export AWS_REGION=$REGION

# Step 2: Initialize and apply all Terraform modules
for module in eks flux istio postgres cert_manager vault komodor; do
  echo "\n>>> Deploying module: $module"
  pushd $module
  terraform init -input=false
  terraform apply -auto-approve
  popd
done

# Step 3: Apply Flux app deployment
pushd flux
if kubectl get namespace flux-system &>/dev/null; then
  echo "\n>>> Applying Flux GitRepository + Kustomization"
  kubectl apply -f app-deploy.yaml
fi
popd

# Step 4: Apply cert-manager TLS certificate
kubectl apply -f cert_manager/certificate.yaml

# Step 5: Apply Istio mTLS + AuthZ policies
kubectl apply -f istio/mtls-policy.yaml

# Step 6: Confirm status
kubectl get pods -A
kubectl get certificate -A
kubectl get gateways -A
kubectl get kustomizations -A

echo "\n✅ One-shot deployment complete!"
