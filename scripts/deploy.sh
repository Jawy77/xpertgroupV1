#!/bin/bash

# XpertGroup DevSecOps Deployment Script
# This script handles secure deployment to different environments
# Author: XpertGroup Security Team
# Version: 1.0

set -euo pipefail

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
NC='\033[0m' # No Color

# Configuration
PROJECT_NAME="xpertgroup"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" &> /dev/null && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# Logging functions
log() {
    echo -e "${GREEN}[$(date +'%Y-%m-%d %H:%M:%S')] $1${NC}"
}

info() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')] INFO: $1${NC}"
}

warn() {
    echo -e "${YELLOW}[$(date +'%Y-%m-%d %H:%M:%S')] WARNING: $1${NC}"
}

error() {
    echo -e "${RED}[$(date +'%Y-%m-%d %H:%M:%S')] ERROR: $1${NC}"
    exit 1
}

success() {
    echo -e "${GREEN}[$(date +'%Y-%m-%d %H:%M:%S')] SUCCESS: $1${NC}"
}

# Usage information
usage() {
    cat << EOF
Usage: $0 [ENVIRONMENT] [OPTIONS]

ENVIRONMENTS:
    dev         Deploy to development environment
    staging     Deploy to staging environment
    prod        Deploy to production environment

OPTIONS:
    --skip-tests        Skip running tests
    --skip-security     Skip security validation (NOT recommended)
    --force             Force deployment (bypass confirmations)
    --dry-run           Show what would be deployed without making changes
    --help              Show this help message

EXAMPLES:
    $0 dev                  # Deploy to development
    $0 staging --dry-run    # Preview staging deployment
    $0 prod --force         # Force production deployment

SECURITY:
    - All deployments include security validation by default
    - Production deployments require additional confirmations
    - Deployment logs are audited and stored for compliance

EOF
}

# Parse command line arguments
parse_arguments() {
    ENVIRONMENT=""
    SKIP_TESTS=false
    SKIP_SECURITY=false
    FORCE=false
    DRY_RUN=false

    while [[ $# -gt 0 ]]; do
        case $1 in
            dev|staging|prod)
                if [[ -n "$ENVIRONMENT" ]]; then
                    error "Multiple environments specified. Please specify only one."
                fi
                ENVIRONMENT="$1"
                shift
                ;;
            --skip-tests)
                SKIP_TESTS=true
                warn "Tests will be skipped"
                shift
                ;;
            --skip-security)
                SKIP_SECURITY=true
                warn "⚠️  Security validation will be skipped - NOT recommended!"
                shift
                ;;
            --force)
                FORCE=true
                warn "Force mode enabled - confirmations will be bypassed"
                shift
                ;;
            --dry-run)
                DRY_RUN=true
                info "Dry run mode - no changes will be made"
                shift
                ;;
            --help|-h)
                usage
                exit 0
                ;;
            *)
                error "Unknown option: $1. Use --help for usage information."
                ;;
        esac
    done

    if [[ -z "$ENVIRONMENT" ]]; then
        error "Environment not specified. Use --help for usage information."
    fi
}

# Validate prerequisites
validate_prerequisites() {
    log "Validating prerequisites..."

    local required_tools=("az" "terraform" "kubectl" "docker" "git" "jq")
    local missing_tools=()

    for tool in "${required_tools[@]}"; do
        if ! command -v "$tool" &> /dev/null; then
            missing_tools+=("$tool")
        fi
    done

    if [[ ${#missing_tools[@]} -gt 0 ]]; then
        error "Missing required tools: ${missing_tools[*]}. Run './scripts/setup.sh' first."
    fi

    # Check Azure authentication
    if ! az account show &> /dev/null; then
        error "Azure CLI not authenticated. Run 'az login' first."
    fi

    # Check Docker daemon
    if ! docker info &> /dev/null; then
        error "Docker daemon not running. Please start Docker."
    fi

    # Check if we're in the right directory
    if [[ ! -f "$PROJECT_ROOT/README.md" ]] || [[ ! -d "$PROJECT_ROOT/infrastructure" ]]; then
        error "Script must be run from the project root directory"
    fi

    success "Prerequisites validated"
}

# Load environment configuration
load_environment_config() {
    log "Loading configuration for environment: $ENVIRONMENT"

    local env_file="$PROJECT_ROOT/.env"
    local env_example="$PROJECT_ROOT/.env.example"

    if [[ ! -f "$env_file" ]]; then
        if [[ -f "$env_example" ]]; then
            error "Environment file not found. Copy .env.example to .env and configure your values."
        else
            error "No environment configuration found. Run './scripts/setup.sh' first."
        fi
    fi

    # Source environment variables
    source "$env_file"

    # Validate required environment variables
    local required_vars=("AZURE_SUBSCRIPTION_ID" "AZURE_CLIENT_ID" "AZURE_CLIENT_SECRET" "AZURE_TENANT_ID")
    local missing_vars=()

    for var in "${required_vars[@]}"; do
        if [[ -z "${!var:-}" ]]; then
            missing_vars+=("$var")
        fi
    done

    if [[ ${#missing_vars[@]} -gt 0 ]]; then
        error "Missing required environment variables: ${missing_vars[*]}"
    fi

    # Set environment-specific variables
    case "$ENVIRONMENT" in
        dev)
            export TF_VAR_environment="dev"
            export TF_VAR_node_count=1
            export TF_VAR_app_node_count=2
            ;;
        staging)
            export TF_VAR_environment="staging"
            export TF_VAR_node_count=2
            export TF_VAR_app_node_count=3
            ;;
        prod)
            export TF_VAR_environment="prod"
            export TF_VAR_node_count=3
            export TF_VAR_app_node_count=5
            ;;
    esac

    success "Environment configuration loaded"
}

# Run security validation
run_security_validation() {
    if [[ "$SKIP_SECURITY" == "true" ]]; then
        warn "⚠️  Skipping security validation"
        return
    fi

    log "Running security validation..."

    # Check for secrets in code
    if command -v gitleaks &> /dev/null; then
        info "Scanning for secrets with GitLeaks..."
        if ! gitleaks detect --source "$PROJECT_ROOT" --config "$PROJECT_ROOT/security/scanning/.gitleaks.toml"; then
            error "Security scan failed: secrets detected in code"
        fi
    fi

    # Validate Terraform security
    if [[ -d "$PROJECT_ROOT/infrastructure/terraform" ]]; then
        info "Validating Terraform security..."
        cd "$PROJECT_ROOT/infrastructure/terraform"

        # Run tfsec if available
        if command -v tfsec &> /dev/null; then
            if ! tfsec .; then
                warn "TFSec found security issues in Terraform code"
                if [[ "$FORCE" != "true" ]] && [[ "$ENVIRONMENT" == "prod" ]]; then
                    error "Security issues must be resolved before production deployment"
                fi
            fi
        fi

        # Run Checkov if available
        if command -v checkov &> /dev/null; then
            if ! checkov -d . --framework terraform; then
                warn "Checkov found security issues in Terraform code"
                if [[ "$FORCE" != "true" ]] && [[ "$ENVIRONMENT" == "prod" ]]; then
                    error "Security issues must be resolved before production deployment"
                fi
            fi
        fi

        cd "$PROJECT_ROOT"
    fi

    success "Security validation completed"
}

# Run tests
run_tests() {
    if [[ "$SKIP_TESTS" == "true" ]]; then
        warn "Skipping tests"
        return
    fi

    log "Running tests..."

    # Run unit tests if package.json exists
    if [[ -f "$PROJECT_ROOT/package.json" ]]; then
        info "Running Node.js tests..."
        cd "$PROJECT_ROOT"
        if npm test; then
            success "Unit tests passed"
        else
            error "Unit tests failed"
        fi
    fi

    # Run Terraform validation
    if [[ -d "$PROJECT_ROOT/infrastructure/terraform" ]]; then
        info "Validating Terraform configuration..."
        cd "$PROJECT_ROOT/infrastructure/terraform"

        terraform init -backend=false
        if terraform validate; then
            success "Terraform validation passed"
        else
            error "Terraform validation failed"
        fi

        cd "$PROJECT_ROOT"
    fi

    success "All tests completed"
}

# Deploy infrastructure
deploy_infrastructure() {
    log "Deploying infrastructure to $ENVIRONMENT..."

    cd "$PROJECT_ROOT/infrastructure/terraform"

    # Initialize Terraform
    info "Initializing Terraform..."
    terraform init

    # Create or select workspace
    info "Configuring Terraform workspace..."
    if terraform workspace list | grep -q "$ENVIRONMENT"; then
        terraform workspace select "$ENVIRONMENT"
    else
        terraform workspace new "$ENVIRONMENT"
    fi

    # Plan deployment
    info "Planning infrastructure deployment..."
    local plan_file="terraform-$ENVIRONMENT.tfplan"

    if [[ "$DRY_RUN" == "true" ]]; then
        terraform plan -var-file="$ENVIRONMENT.tfvars" -out="$plan_file"
        info "Dry run completed. Plan saved to $plan_file"
        cd "$PROJECT_ROOT"
        return
    fi

    terraform plan -var-file="$ENVIRONMENT.tfvars" -out="$plan_file"

    # Confirm deployment for production
    if [[ "$ENVIRONMENT" == "prod" ]] && [[ "$FORCE" != "true" ]]; then
        echo ""
        warn "⚠️  You are about to deploy to PRODUCTION environment!"
        echo "This will make changes to production infrastructure."
        echo ""
        read -p "Are you sure you want to continue? (type 'yes' to confirm): " confirmation
        if [[ "$confirmation" != "yes" ]]; then
            error "Production deployment cancelled by user"
        fi
    fi

    # Apply deployment
    info "Applying infrastructure changes..."
    if terraform apply "$plan_file"; then
        success "Infrastructure deployed successfully"
    else
        error "Infrastructure deployment failed"
    fi

    # Clean up plan file
    rm -f "$plan_file"

    cd "$PROJECT_ROOT"
}

# Build and push container images
build_and_push_images() {
    log "Building and pushing container images..."

    # Get ACR login server
    local acr_name="${ACR_REGISTRY%%.azurecr.io}"
    info "Logging in to Azure Container Registry: $acr_name"

    if ! az acr login --name "$acr_name"; then
        error "Failed to login to Azure Container Registry"
    fi

    # Build application image
    local image_tag="$(git rev-parse --short HEAD)"
    local image_name="$ACR_REGISTRY/${PROJECT_NAME}-app:$image_tag"

    info "Building application image: $image_name"

    # Create Dockerfile if it doesn't exist
    if [[ ! -f "$PROJECT_ROOT/Dockerfile" ]]; then
        warn "Dockerfile not found, creating a basic one..."
        cat > "$PROJECT_ROOT/Dockerfile" << 'EOF'
FROM node:18-alpine AS builder

# Security: Create non-root user
RUN addgroup -g 1001 -S nodejs && \
    adduser -S nextjs -u 1001

WORKDIR /app

# Copy package files
COPY package*.json ./
RUN npm ci --only=production && npm cache clean --force

# Copy source code
COPY . .

# Build application
RUN npm run build || echo "No build script found"

# Production stage
FROM node:18-alpine AS runner

# Security labels
LABEL org.opencontainers.image.title="XpertGroup Reporting System"
LABEL org.opencontainers.image.description="Secure reporting system with DevSecOps"
LABEL org.opencontainers.image.vendor="XpertGroup"

# Security: Install security updates
RUN apk upgrade --no-cache && \
    apk add --no-cache dumb-init

# Create non-root user
RUN addgroup -g 1001 -S nodejs && \
    adduser -S nextjs -u 1001

WORKDIR /app

# Copy from builder
COPY --from=builder --chown=nextjs:nodejs /app ./

# Switch to non-root user
USER nextjs

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD curl -f http://localhost:3000/health || exit 1

EXPOSE 3000

# Use dumb-init for proper signal handling
ENTRYPOINT ["dumb-init", "--"]
CMD ["npm", "start"]
EOF
    fi

    if [[ "$DRY_RUN" == "true" ]]; then
        info "Dry run: would build image $image_name"
        return
    fi

    # Build image
    if docker build -t "$image_name" "$PROJECT_ROOT"; then
        success "Image built successfully"
    else
        error "Failed to build image"
    fi

    # Scan image for vulnerabilities
    if command -v trivy &> /dev/null; then
        info "Scanning image for vulnerabilities..."
        if trivy image --exit-code 1 --severity HIGH,CRITICAL "$image_name"; then
            success "Container security scan passed"
        else
            warn "Container security scan found issues"
            if [[ "$ENVIRONMENT" == "prod" ]] && [[ "$FORCE" != "true" ]]; then
                error "High/Critical vulnerabilities found. Fix before production deployment"
            fi
        fi
    fi

    # Push image
    info "Pushing image to registry..."
    if docker push "$image_name"; then
        success "Image pushed successfully"
    else
        error "Failed to push image"
    fi

    # Tag as latest for the environment
    local latest_tag="$ACR_REGISTRY/${PROJECT_NAME}-app:$ENVIRONMENT-latest"
    docker tag "$image_name" "$latest_tag"
    docker push "$latest_tag"

    export IMAGE_TAG="$image_tag"
    export IMAGE_NAME="$image_name"
}

# Deploy to Kubernetes
deploy_to_kubernetes() {
    log "Deploying to Kubernetes cluster..."

    # Get AKS credentials
    info "Getting AKS cluster credentials..."
    if ! az aks get-credentials --resource-group "$RESOURCE_GROUP" --name "$AKS_CLUSTER" --overwrite-existing; then
        error "Failed to get AKS credentials"
    fi

    # Verify cluster connection
    if ! kubectl cluster-info &> /dev/null; then
        error "Cannot connect to Kubernetes cluster"
    fi

    # Create namespace if it doesn't exist
    local namespace="$ENVIRONMENT"
    if ! kubectl get namespace "$namespace" &> /dev/null; then
        info "Creating namespace: $namespace"
        kubectl create namespace "$namespace"
    fi

    # Apply Kubernetes manifests
    info "Applying Kubernetes manifests..."

    # Substitute environment variables in manifests
    local temp_dir=$(mktemp -d)

    # Process deployment manifest
    envsubst < "$PROJECT_ROOT/infrastructure/kubernetes/deployment.yaml" > "$temp_dir/deployment.yaml"
    envsubst < "$PROJECT_ROOT/infrastructure/kubernetes/service.yaml" > "$temp_dir/service.yaml"
    envsubst < "$PROJECT_ROOT/infrastructure/kubernetes/security-policies.yaml" > "$temp_dir/security-policies.yaml"

    if [[ "$DRY_RUN" == "true" ]]; then
        info "Dry run: would apply the following manifests:"
        kubectl diff -f "$temp_dir/" --namespace="$namespace" || true
        rm -rf "$temp_dir"
        return
    fi

    # Apply manifests
    if kubectl apply -f "$temp_dir/" --namespace="$namespace"; then
        success "Kubernetes manifests applied successfully"
    else
        error "Failed to apply Kubernetes manifests"
    fi

    # Wait for deployment to be ready
    info "Waiting for deployment to be ready..."
    if kubectl wait --for=condition=available --timeout=600s deployment/xpertgroup-app --namespace="$namespace"; then
        success "Deployment is ready"
    else
        error "Deployment failed to become ready"
    fi

    # Clean up temporary files
    rm -rf "$temp_dir"

    # Show deployment status
    info "Deployment status:"
    kubectl get pods,services,deployments --namespace="$namespace"
}

# Run post-deployment validation
run_post_deployment_validation() {
    log "Running post-deployment validation..."

    # Health check
    info "Performing health checks..."

    # Get service endpoint
    local service_ip
    service_ip=$(kubectl get service xpertgroup-app-service --namespace="$ENVIRONMENT" -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo "")

    if [[ -n "$service_ip" ]]; then
        info "Service available at: http://$service_ip"

        # Wait for service to be ready
        local max_attempts=30
        local attempt=1
        while [[ $attempt -le $max_attempts ]]; do
            if curl -f -s "http://$service_ip/health" &> /dev/null; then
                success "Health check passed"
                break
            fi

            info "Waiting for service to be ready... (attempt $attempt/$max_attempts)"
            sleep 10
            ((attempt++))
        done

        if [[ $attempt -gt $max_attempts ]]; then
            warn "Health check timed out, but deployment may still be starting"
        fi
    else
        warn "Service IP not yet available, health check skipped"
    fi

    # Security validation
    if [[ "$SKIP_SECURITY" != "true" ]]; then
        info "Running post-deployment security checks..."

        # Check pod security context
        local pods
        pods=$(kubectl get pods --namespace="$ENVIRONMENT" -l app=xpertgroup-app -o name)

        for pod in $pods; do
            local security_context
            security_context=$(kubectl get "$pod" --namespace="$ENVIRONMENT" -o jsonpath='{.spec.securityContext}')
            if [[ "$security_context" == *"runAsNonRoot\":true"* ]]; then
                success "Pod $pod is running with secure context"
            else
                warn "Pod $pod may not be running with secure context"
            fi
        done
    fi

    success "Post-deployment validation completed"
}

# Generate deployment report
generate_deployment_report() {
    log "Generating deployment report..."

    local report_file="deployment-report-$ENVIRONMENT-$(date +%Y%m%d-%H%M%S).json"

    cat > "$report_file" << EOF
{
  "deployment": {
    "environment": "$ENVIRONMENT",
    "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
    "version": "${IMAGE_TAG:-unknown}",
    "deployed_by": "$(whoami)",
    "git_commit": "$(git rev-parse HEAD)",
    "git_branch": "$(git rev-parse --abbrev-ref HEAD)"
  },
  "infrastructure": {
    "resource_group": "$RESOURCE_GROUP",
    "aks_cluster": "$AKS_CLUSTER",
    "acr_registry": "$ACR_REGISTRY"
  },
  "security": {
    "security_validation_skipped": $SKIP_SECURITY,
    "tests_skipped": $SKIP_TESTS,
    "force_deployment": $FORCE
  },
  "status": "success"
}
EOF

    success "Deployment report generated: $report_file"
}

# Cleanup function
cleanup() {
    if [[ -n "${temp_dir:-}" ]] && [[ -d "$temp_dir" ]]; then
        rm -rf "$temp_dir"
    fi
}

# Main deployment function
main() {
    log "Starting XpertGroup DevSecOps deployment..."
    log "============================================="

    # Set trap for cleanup
    trap cleanup EXIT

    parse_arguments "$@"
    validate_prerequisites
    load_environment_config
    run_security_validation
    run_tests
    deploy_infrastructure
    build_and_push_images
    deploy_to_kubernetes
    run_post_deployment_validation
    generate_deployment_report

    log "============================================="
    success "🎉 Deployment to $ENVIRONMENT completed successfully!"

    if [[ "$DRY_RUN" == "true" ]]; then
        info "This was a dry run - no changes were made"
    fi

    log ""
    log "Next steps:"
    log "1. Monitor the application in the Azure portal"
    log "2. Check the monitoring dashboards"
    log "3. Verify security alerts are working"
    log "4. Run integration tests if available"
    log ""
    log "For troubleshooting, check:"
    log "- kubectl logs: kubectl logs -l app=xpertgroup-app -n $ENVIRONMENT"
    log "- Azure portal: https://portal.azure.com"
    log "- Monitoring: Check configured dashboards and alerts"
}

# Run main function with all arguments
main "$@"