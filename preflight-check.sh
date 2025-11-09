#!/bin/bash
# Quick verification script to check if everything is ready for deployment

echo "Apache Doris K8s Deployment - Pre-flight Check"
echo "=============================================="
echo ""

ERRORS=0

# Check Terraform
if command -v terraform &> /dev/null; then
    TERRAFORM_VERSION=$(terraform version | head -n1)
    echo "✓ Terraform installed: $TERRAFORM_VERSION"
else
    echo "✗ Terraform not found - Please install Terraform"
    ERRORS=$((ERRORS+1))
fi

# Check SSH keys
if [ -f "id_rsa" ] && [ -f "id_rsa.pub" ]; then
    echo "✓ SSH keys found"
else
    echo "✗ SSH keys missing (id_rsa, id_rsa.pub)"
    ERRORS=$((ERRORS+1))
fi

# Check terraform.tfvars
if [ -f "terraform.tfvars" ]; then
    echo "✓ terraform.tfvars exists"
    if grep -q "YOUR_HETZNER_API_TOKEN_HERE" terraform.tfvars; then
        echo "  ⚠ Warning: API token not configured in terraform.tfvars"
        ERRORS=$((ERRORS+1))
    else
        echo "  ✓ API token configured"
    fi
else
    echo "✗ terraform.tfvars not found"
    ERRORS=$((ERRORS+1))
fi

# Check required files
REQUIRED_FILES=(
    "main.tf"
    "variables.tf"
    "outputs.tf"
    "cloud-init-master.yaml"
    "cloud-init-worker.yaml"
    "doris-values.yaml"
    "deploy.sh"
)

for file in "${REQUIRED_FILES[@]}"; do
    if [ -f "$file" ]; then
        echo "✓ $file exists"
    else
        echo "✗ $file missing"
        ERRORS=$((ERRORS+1))
    fi
done

echo ""
echo "=============================================="
if [ $ERRORS -eq 0 ]; then
    echo "✓ All checks passed! Ready to deploy."
    echo ""
    echo "To deploy, run:"
    echo "  ./deploy.sh"
    exit 0
else
    echo "✗ Found $ERRORS error(s). Please fix before deploying."
    exit 1
fi
