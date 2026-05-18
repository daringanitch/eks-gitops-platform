#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_ROOT="$(dirname "$SCRIPT_DIR")"

echo "==> EKS GitOps Platform — One-Shot Deploy"
echo ""

# Step 1: Bootstrap remote state if not already done
BOOTSTRAP_OUTPUT="$TF_ROOT/bootstrap/.terraform"
if [ ! -d "$BOOTSTRAP_OUTPUT" ]; then
  echo "==> Running bootstrap (first time only)..."
  bash "$SCRIPT_DIR/bootstrap.sh"
else
  echo "==> Bootstrap already initialized. Checking outputs..."
  cd "$TF_ROOT/bootstrap"
  if ! terraform output -raw state_bucket_name &>/dev/null 2>&1; then
    echo "==> Bootstrap state missing — re-running bootstrap..."
    bash "$SCRIPT_DIR/bootstrap.sh"
  else
    echo "==> Bootstrap already complete, skipping."
  fi
fi

# Step 2: Initialize root module
cd "$TF_ROOT"
echo ""
echo "==> Initializing Terraform root module..."
terraform init -input=false

# Step 3: Apply everything
echo ""
echo "==> Applying platform configuration..."
terraform apply -input=false

# Step 4: Show cluster status
echo ""
echo "==> Platform status:"
aws eks update-kubeconfig --name "$(terraform output -raw cluster_name)" --region "$(terraform output -raw aws_region 2>/dev/null || echo us-west-2)" 2>/dev/null || true
kubectl get pods -A 2>/dev/null || echo "  (kubectl not configured yet — run: aws eks update-kubeconfig --name <cluster_name>)"
kubectl get kustomizations -A 2>/dev/null || true
kubectl get gitrepositories -A 2>/dev/null || true

echo ""
echo "✅ One-shot deployment complete!"
