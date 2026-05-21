#!/bin/bash
# Pre-deployment FinOps Governance Gate: Validates Terraform configurations and tag compliance

set -e

echo "=========================================================="
echo "🛡️  LendFlow FinOps Compliance & Governance Verification Gate"
echo "=========================================================="

WORKSPACE_DIR="terraform"
VIOLATIONS=0

echo "🔍 Step 1: Performing Terraform syntax validation..."
cd "$WORKSPACE_DIR"
terraform init -backend=false
if ! terraform validate; then
  echo "❌ Error: Terraform syntax validation failed! Please resolve code errors."
  exit 1
fi
echo "✅ Syntax validation passed successfully."

echo "🔍 Step 2: Evaluating mandatory FinOps tagging structures..."
# Scan variables.tf for mandatory tags
REQUIRED_KEYS=("business_unit" "environment" "owner" "team" "cost_center" "application" "compliance_scope" "ttl")

for key in "${REQUIRED_KEYS[@]}"; do
  if ! grep -q "$key" variables.tf; then
    echo "⚠️ Warning: Mandatory tag key '$key' was not declared in variables.tf!"
    ((VIOLATIONS++))
  fi
done

if [ $VIOLATIONS -gt 0 ]; then
  echo "❌ Error: Found $VIOLATIONS tagging compliance violations!"
  echo "   All deployments must incorporate full cost allocation metadata to pass security & finance gates."
  exit 2
else
  echo "✅ Tagging governance validation passed (All 8 mandatory tags present)."
fi

echo "=========================================================="
echo "🛡️  FinOps Policy Gate passed successfully. Proceeding..."
echo "=========================================================="
exit 0
