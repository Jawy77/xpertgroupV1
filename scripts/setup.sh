#!/bin/bash

# XpertGroup DevSecOps Setup Script
# This script sets up the complete DevSecOps environment for the XpertGroup project
# Author: XpertGroup Security Team
# Version: 1.0

set -euo pipefail

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
PROJECT_NAME="xpertgroup"
TERRAFORM_VERSION="1.6.0"
KUBECTL_VERSION="1.28.0"
HELM_VERSION="3.13.0"

# Logging function
log() {
    echo -e "${GREEN}[$(date +'%Y-%m-%d %H:%M:%S')] $1${NC}"
}

warn() {
    echo -e "${YELLOW}[$(date +'%Y-%m-%d %H:%M:%S')] WARNING: $1${NC}"
}

error() {
    echo -e "${RED}[$(date +'%Y-%m-%d %H:%M:%S')] ERROR: $1${NC}"
    exit 1
}

# Check if running as root
check_root() {
    if [[ $EUID -eq 0 ]]; then
        error "This script should not be run as root for security reasons"
    fi
}

# Check OS compatibility
check_os() {
    log "Checking operating system compatibility..."

    if [[ "$OSTYPE" == "linux-gnu"* ]]; then
        OS="linux"
        log "Detected Linux OS"
    elif [[ "$OSTYPE" == "darwin"* ]]; then
        OS="darwin"
        log "Detected macOS"
    else
        error "Unsupported operating system: $OSTYPE"
    fi
}

# Check and install prerequisites
install_prerequisites() {
    log "Installing prerequisites..."

    # Check if we're on Ubuntu/Debian or CentOS/RHEL
    if command -v apt-get &> /dev/null; then
        PKG_MANAGER="apt"
        UPDATE_CMD="sudo apt-get update"
        INSTALL_CMD="sudo apt-get install -y"
    elif command -v yum &> /dev/null; then
        PKG_MANAGER="yum"
        UPDATE_CMD="sudo yum update -y"
        INSTALL_CMD="sudo yum install -y"
    elif command -v brew &> /dev/null; then
        PKG_MANAGER="brew"
        UPDATE_CMD="brew update"
        INSTALL_CMD="brew install"
    else
        error "No supported package manager found (apt, yum, or brew)"
    fi

    log "Using package manager: $PKG_MANAGER"

    # Update package lists
    log "Updating package lists..."
    $UPDATE_CMD

    # Install basic tools
    log "Installing basic tools..."
    if [[ "$PKG_MANAGER" == "apt" ]]; then
        $INSTALL_CMD curl wget unzip git jq build-essential
    elif [[ "$PKG_MANAGER" == "yum" ]]; then
        $INSTALL_CMD curl wget unzip git jq gcc gcc-c++ make
    elif [[ "$PKG_MANAGER" == "brew" ]]; then
        $INSTALL_CMD curl wget unzip git jq
    fi
}

# Install Azure CLI
install_azure_cli() {
    log "Installing Azure CLI..."

    if command -v az &> /dev/null; then
        log "Azure CLI already installed: $(az version --output tsv --query '\"azure-cli\"')"
        return
    fi

    if [[ "$OS" == "linux" ]]; then
        curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash
    elif [[ "$OS" == "darwin" ]]; then
        brew install azure-cli
    fi

    log "Azure CLI installed successfully"
}

# Install Terraform
install_terraform() {
    log "Installing Terraform..."

    if command -v terraform &> /dev/null; then
        CURRENT_VERSION=$(terraform version -json | jq -r '.terraform_version')
        if [[ "$CURRENT_VERSION" == "$TERRAFORM_VERSION" ]]; then
            log "Terraform $TERRAFORM_VERSION already installed"
            return
        fi
    fi

    TERRAFORM_ZIP="terraform_${TERRAFORM_VERSION}_${OS}_amd64.zip"
    TERRAFORM_URL="https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/${TERRAFORM_ZIP}"

    log "Downloading Terraform $TERRAFORM_VERSION..."
    curl -LO "$TERRAFORM_URL"

    unzip -o "$TERRAFORM_ZIP"
    sudo mv terraform /usr/local/bin/
    rm "$TERRAFORM_ZIP"

    log "Terraform installed successfully: $(terraform version | head -n1)"
}

# Install kubectl
install_kubectl() {
    log "Installing kubectl..."

    if command -v kubectl &> /dev/null; then
        CURRENT_VERSION=$(kubectl version --client --output=json | jq -r '.clientVersion.gitVersion' | sed 's/v//')
        if [[ "$CURRENT_VERSION" == "$KUBECTL_VERSION" ]]; then
            log "kubectl $KUBECTL_VERSION already installed"
            return
        fi
    fi

    KUBECTL_URL="https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/${OS}/amd64/kubectl"

    log "Downloading kubectl $KUBECTL_VERSION..."
    curl -LO "$KUBECTL_URL"
    chmod +x kubectl
    sudo mv kubectl /usr/local/bin/

    log "kubectl installed successfully: $(kubectl version --client --short)"
}

# Install Helm
install_helm() {
    log "Installing Helm..."

    if command -v helm &> /dev/null; then
        CURRENT_VERSION=$(helm version --template='{{.Version}}' | sed 's/v//')
        if [[ "$CURRENT_VERSION" == "$HELM_VERSION" ]]; then
            log "Helm $HELM_VERSION already installed"
            return
        fi
    fi

    curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

    log "Helm installed successfully: $(helm version --short)"
}

# Install Docker
install_docker() {
    log "Installing Docker..."

    if command -v docker &> /dev/null; then
        log "Docker already installed: $(docker --version)"
        return
    fi

    if [[ "$OS" == "linux" ]]; then
        curl -fsSL https://get.docker.com -o get-docker.sh
        sh get-docker.sh
        sudo usermod -aG docker $USER
        rm get-docker.sh

        log "Docker installed. Please log out and back in to use Docker without sudo"
    elif [[ "$OS" == "darwin" ]]; then
        warn "Please install Docker Desktop for Mac manually from https://docker.com"
    fi
}

# Install security tools
install_security_tools() {
    log "Installing security tools..."

    # Install gitleaks
    if ! command -v gitleaks &> /dev/null; then
        log "Installing GitLeaks..."
        if [[ "$PKG_MANAGER" == "brew" ]]; then
            brew install gitleaks
        else
            GITLEAKS_VERSION="8.18.0"
            GITLEAKS_URL="https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_${OS}_x64.tar.gz"
            curl -LO "$GITLEAKS_URL"
            tar -xzf "gitleaks_${GITLEAKS_VERSION}_${OS}_x64.tar.gz"
            sudo mv gitleaks /usr/local/bin/
            rm "gitleaks_${GITLEAKS_VERSION}_${OS}_x64.tar.gz"
        fi
        log "GitLeaks installed successfully"
    fi

    # Install trivy
    if ! command -v trivy &> /dev/null; then
        log "Installing Trivy..."
        if [[ "$PKG_MANAGER" == "brew" ]]; then
            brew install trivy
        else
            curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh | sh -s -- -b /usr/local/bin
        fi
        log "Trivy installed successfully"
    fi

    # Install cosign
    if ! command -v cosign &> /dev/null; then
        log "Installing Cosign..."
        if [[ "$PKG_MANAGER" == "brew" ]]; then
            brew install cosign
        else
            COSIGN_VERSION="2.2.2"
            COSIGN_URL="https://github.com/sigstore/cosign/releases/download/v${COSIGN_VERSION}/cosign-${OS}-amd64"
            curl -LO "$COSIGN_URL"
            chmod +x "cosign-${OS}-amd64"
            sudo mv "cosign-${OS}-amd64" /usr/local/bin/cosign
        fi
        log "Cosign installed successfully"
    fi
}

# Install development tools
install_dev_tools() {
    log "Installing development tools..."

    # Install Node.js (using NodeSource repository)
    if ! command -v node &> /dev/null; then
        log "Installing Node.js..."
        if [[ "$PKG_MANAGER" == "apt" ]]; then
            curl -fsSL https://deb.nodesource.com/setup_18.x | sudo -E bash -
            sudo apt-get install -y nodejs
        elif [[ "$PKG_MANAGER" == "yum" ]]; then
            curl -fsSL https://rpm.nodesource.com/setup_18.x | sudo bash -
            sudo yum install -y nodejs npm
        elif [[ "$PKG_MANAGER" == "brew" ]]; then
            brew install node
        fi
        log "Node.js installed: $(node --version)"
    fi

    # Install Python and pip
    if ! command -v python3 &> /dev/null; then
        log "Installing Python3..."
        if [[ "$PKG_MANAGER" == "apt" ]]; then
            $INSTALL_CMD python3 python3-pip
        elif [[ "$PKG_MANAGER" == "yum" ]]; then
            $INSTALL_CMD python3 python3-pip
        elif [[ "$PKG_MANAGER" == "brew" ]]; then
            brew install python3
        fi
        log "Python3 installed: $(python3 --version)"
    fi
}

# Setup environment
setup_environment() {
    log "Setting up environment..."

    # Create .env file template
    if [[ ! -f ".env.example" ]]; then
        log "Creating .env.example file..."
        cat > .env.example << 'EOF'
# Azure Configuration
AZURE_SUBSCRIPTION_ID=your-subscription-id
AZURE_CLIENT_ID=your-client-id
AZURE_CLIENT_SECRET=your-client-secret
AZURE_TENANT_ID=your-tenant-id

# Security Tools
SONAR_TOKEN=your-sonarcloud-token
SNYK_TOKEN=your-snyk-token

# Infrastructure
ACR_REGISTRY=your-acr-registry.azurecr.io
AKS_CLUSTER=your-aks-cluster
RESOURCE_GROUP=your-resource-group

# Notifications
SLACK_WEBHOOK=your-slack-webhook-url
EOF
        log ".env.example created. Please copy to .env and configure your values"
    fi

    # Setup git hooks
    if [[ -d ".git" ]]; then
        log "Setting up git hooks..."

        # Create pre-commit hook
        cat > .git/hooks/pre-commit << 'EOF'
#!/bin/bash
# Pre-commit hook for security checks

echo "Running pre-commit security checks..."

# Check for secrets
if command -v gitleaks &> /dev/null; then
    echo "Checking for secrets with GitLeaks..."
    gitleaks detect --source . --verbose
    if [[ $? -ne 0 ]]; then
        echo "❌ GitLeaks found potential secrets. Please review and fix."
        exit 1
    fi
    echo "✅ No secrets detected"
fi

# Check for large files
echo "Checking for large files..."
large_files=$(find . -type f -size +10M -not -path "./.git/*" -not -path "./node_modules/*" 2>/dev/null)
if [[ -n "$large_files" ]]; then
    echo "❌ Large files detected (>10MB):"
    echo "$large_files"
    echo "Please use Git LFS for large files or add to .gitignore"
    exit 1
fi
echo "✅ No large files detected"

echo "✅ All pre-commit checks passed"
EOF
        chmod +x .git/hooks/pre-commit
        log "Pre-commit hook installed"
    fi
}

# Validate installation
validate_installation() {
    log "Validating installation..."

    local tools=("az" "terraform" "kubectl" "helm" "docker" "git" "curl" "jq")
    local missing_tools=()

    for tool in "${tools[@]}"; do
        if ! command -v "$tool" &> /dev/null; then
            missing_tools+=("$tool")
        fi
    done

    if [[ ${#missing_tools[@]} -eq 0 ]]; then
        log "✅ All required tools are installed"
    else
        error "❌ Missing tools: ${missing_tools[*]}"
    fi

    # Test Azure CLI
    if command -v az &> /dev/null; then
        if az account show &> /dev/null; then
            log "✅ Azure CLI is authenticated"
        else
            warn "Azure CLI is not authenticated. Run 'az login' to authenticate"
        fi
    fi

    # Test Docker
    if command -v docker &> /dev/null; then
        if docker info &> /dev/null; then
            log "✅ Docker is running"
        else
            warn "Docker is not running. Please start Docker daemon"
        fi
    fi
}

# Setup Terraform backend
setup_terraform_backend() {
    log "Setting up Terraform backend..."

    if [[ ! -f "infrastructure/terraform/backend.tf" ]]; then
        log "Creating Terraform backend configuration..."

        cat > infrastructure/terraform/backend.tf << 'EOF'
# Terraform Backend Configuration
# This file is generated by setup.sh

terraform {
  backend "azurerm" {
    # These values will be set during terraform init
    # resource_group_name  = "rg-terraform-state"
    # storage_account_name = "stterraformstate"
    # container_name       = "tfstate"
    # key                  = "xpertgroup.terraform.tfstate"
  }
}
EOF
        log "Terraform backend configuration created"
    fi
}

# Main setup function
main() {
    log "Starting XpertGroup DevSecOps setup..."
    log "========================================="

    check_root
    check_os
    install_prerequisites
    install_azure_cli
    install_terraform
    install_kubectl
    install_helm
    install_docker
    install_security_tools
    install_dev_tools
    setup_environment
    setup_terraform_backend
    validate_installation

    log "========================================="
    log "✅ XpertGroup DevSecOps setup completed successfully!"
    log ""
    log "Next steps:"
    log "1. Copy .env.example to .env and configure your values"
    log "2. Run 'az login' to authenticate with Azure"
    log "3. Configure GitHub secrets for CI/CD pipeline"
    log "4. Run './scripts/deploy.sh dev' to deploy to development environment"
    log ""
    log "For more information, see the README.md file"

    # Show version information
    log ""
    log "Installed tool versions:"
    log "- Azure CLI: $(az version --output tsv --query '\"azure-cli\"' 2>/dev/null || echo 'Not authenticated')"
    log "- Terraform: $(terraform version | head -n1 | cut -d' ' -f2)"
    log "- kubectl: $(kubectl version --client --short 2>/dev/null | cut -d' ' -f3)"
    log "- Helm: $(helm version --short 2>/dev/null)"
    log "- Docker: $(docker --version 2>/dev/null | cut -d' ' -f3 | sed 's/,//')"
    log "- Node.js: $(node --version 2>/dev/null || echo 'Not installed')"
    log "- Python: $(python3 --version 2>/dev/null | cut -d' ' -f2)"
}

# Run main function
main "$@"