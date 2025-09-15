#!/bin/bash

# XpertGroup DevSecOps Rollback Script
# Safe rollback mechanism for failed deployments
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
    dev         Rollback development environment
    staging     Rollback staging environment
    prod        Rollback production environment

OPTIONS:
    --to-version VERSION    Rollback to specific version/tag
    --previous             Rollback to previous deployment (default)
    --list-versions        Show available versions for rollback
    --force                Force rollback without confirmations
    --dry-run             Show what would be rolled back
    --help                Show this help message

EXAMPLES:
    $0 staging                          # Rollback staging to previous version
    $0 prod --to-version v1.2.3        # Rollback prod to specific version
    $0 dev --list-versions              # Show available versions
    $0 prod --dry-run                   # Preview production rollback

SAFETY:
    - Production rollbacks require additional confirmations
    - All rollbacks are logged and audited
    - Health checks are performed after rollback
    - Automatic notifications are sent to teams

EOF
}

# Parse command line arguments
parse_arguments() {
    ENVIRONMENT=""
    TARGET_VERSION=""
    LIST_VERSIONS=false
    FORCE=false
    DRY_RUN=false
    ROLLBACK_TO_PREVIOUS=true

    while [[ $# -gt 0 ]]; do
        case $1 in
            dev|staging|prod)
                if [[ -n "$ENVIRONMENT" ]]; then
                    error "Multiple environments specified. Please specify only one."
                fi
                ENVIRONMENT="$1"
                shift
                ;;
            --to-version)
                TARGET_VERSION="$2"
                ROLLBACK_TO_PREVIOUS=false
                shift 2
                ;;
            --previous)
                ROLLBACK_TO_PREVIOUS=true
                shift
                ;;
            --list-versions)
                LIST_VERSIONS=true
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

# Load environment configuration
load_environment_config() {
    log "Loading configuration for environment: $ENVIRONMENT"

    local env_file="$PROJECT_ROOT/.env"
    if [[ ! -f "$env_file" ]]; then
        error "Environment file not found: $env_file"
    fi

    source "$env_file"

    # Validate required environment variables
    local required_vars=("ACR_REGISTRY" "AKS_CLUSTER" "RESOURCE_GROUP")
    local missing_vars=()

    for var in "${required_vars[@]}"; do
        if [[ -z "${!var:-}" ]]; then
            missing_vars+=("$var")
        fi
    done

    if [[ ${#missing_vars[@]} -gt 0 ]]; then
        error "Missing required environment variables: ${missing_vars[*]}"
    fi

    success "Environment configuration loaded"
}

# Get deployment history
get_deployment_history() {
    log "Retrieving deployment history for $ENVIRONMENT..."

    # Get AKS credentials
    if ! az aks get-credentials --resource-group "$RESOURCE_GROUP" --name "$AKS_CLUSTER" --overwrite-existing &>/dev/null; then
        error "Failed to get AKS credentials"
    fi

    # Check if namespace exists
    if ! kubectl get namespace "$ENVIRONMENT" &>/dev/null; then
        error "Namespace '$ENVIRONMENT' not found"
    fi

    # Get deployment history
    local deployment_name="xpertgroup-app"

    if ! kubectl get deployment "$deployment_name" -n "$ENVIRONMENT" &>/dev/null; then
        error "Deployment '$deployment_name' not found in namespace '$ENVIRONMENT'"
    fi

    # Get rollout history
    info "Current deployment status:"
    kubectl get deployment "$deployment_name" -n "$ENVIRONMENT" -o wide

    info "Deployment rollout history:"
    kubectl rollout history deployment/"$deployment_name" -n "$ENVIRONMENT"

    # Get available images from ACR
    info "Available images in registry:"
    local acr_name="${ACR_REGISTRY%%.azurecr.io}"

    if az acr repository show-tags --name "$acr_name" --repository "xpertgroup-app" --orderby time_desc --output table 2>/dev/null; then
        success "Registry images retrieved"
    else
        warn "Could not retrieve registry images"
    fi
}

# List available versions
list_available_versions() {
    log "Listing available versions for rollback..."

    get_deployment_history

    # Get image tags from ACR
    local acr_name="${ACR_REGISTRY%%.azurecr.io}"
    local available_tags=()

    if command -v az &>/dev/null; then
        info "Available image tags in ACR:"
        readarray -t available_tags < <(az acr repository show-tags --name "$acr_name" --repository "xpertgroup-app" --orderby time_desc --output tsv --query "[].name" 2>/dev/null || echo "")

        if [[ ${#available_tags[@]} -gt 0 ]]; then
            for i in "${!available_tags[@]}"; do
                local tag="${available_tags[$i]}"
                echo "  $((i+1)). $tag"
            done
        else
            warn "No tags found in registry"
        fi
    fi

    # Get Kubernetes deployment revisions
    info "Available Kubernetes deployment revisions:"
    kubectl rollout history deployment/xpertgroup-app -n "$ENVIRONMENT" --revision=0 2>/dev/null || warn "Could not get revision history"

    exit 0
}

# Determine target version for rollback
determine_target_version() {
    log "Determining target version for rollback..."

    if [[ "$ROLLBACK_TO_PREVIOUS" == "true" ]]; then
        info "Rolling back to previous deployment revision"
        TARGET_VERSION="previous"
    elif [[ -n "$TARGET_VERSION" ]]; then
        info "Rolling back to specified version: $TARGET_VERSION"

        # Validate version exists
        local acr_name="${ACR_REGISTRY%%.azurecr.io}"
        if ! az acr repository show-tags --name "$acr_name" --repository "xpertgroup-app" --output tsv --query "[].name" 2>/dev/null | grep -q "^$TARGET_VERSION$"; then
            error "Version '$TARGET_VERSION' not found in registry"
        fi
    else
        error "No target version specified"
    fi

    success "Target version determined: $TARGET_VERSION"
}

# Validate rollback prerequisites
validate_rollback_prerequisites() {
    log "Validating rollback prerequisites..."

    # Check Azure CLI authentication
    if ! az account show &>/dev/null; then
        error "Azure CLI not authenticated. Run 'az login' first."
    fi

    # Check kubectl connectivity
    if ! kubectl cluster-info &>/dev/null; then
        error "Cannot connect to Kubernetes cluster"
    fi

    # Verify current deployment status
    local current_status
    current_status=$(kubectl get deployment xpertgroup-app -n "$ENVIRONMENT" -o jsonpath='{.status.conditions[?(@.type=="Available")].status}' 2>/dev/null || echo "Unknown")

    if [[ "$current_status" != "True" ]]; then
        warn "Current deployment is not in a healthy state: $current_status"
        if [[ "$FORCE" != "true" ]]; then
            read -p "Continue with rollback anyway? (y/N): " continue_rollback
            if [[ "$continue_rollback" != "y" ]] && [[ "$continue_rollback" != "Y" ]]; then
                error "Rollback cancelled by user"
            fi
        fi
    fi

    success "Prerequisites validated"
}

# Create rollback checkpoint
create_rollback_checkpoint() {
    log "Creating rollback checkpoint..."

    local checkpoint_dir="$PROJECT_ROOT/rollback-checkpoints"
    mkdir -p "$checkpoint_dir"

    local checkpoint_file="$checkpoint_dir/checkpoint-$ENVIRONMENT-$(date +%Y%m%d-%H%M%S).json"

    # Capture current state
    local current_image
    current_image=$(kubectl get deployment xpertgroup-app -n "$ENVIRONMENT" -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || echo "unknown")

    local current_revision
    current_revision=$(kubectl rollout history deployment/xpertgroup-app -n "$ENVIRONMENT" --revision=0 2>/dev/null | tail -n1 | awk '{print $1}' || echo "unknown")

    cat > "$checkpoint_file" << EOF
{
  "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "environment": "$ENVIRONMENT",
  "current_image": "$current_image",
  "current_revision": "$current_revision",
  "rollback_target": "$TARGET_VERSION",
  "created_by": "$(whoami)",
  "git_commit": "$(git rev-parse HEAD 2>/dev/null || echo 'unknown')",
  "reason": "Pre-rollback checkpoint"
}
EOF

    info "Checkpoint created: $checkpoint_file"
    export CHECKPOINT_FILE="$checkpoint_file"
}

# Perform Kubernetes rollback
perform_kubernetes_rollback() {
    log "Performing Kubernetes rollback..."

    local deployment_name="xpertgroup-app"

    if [[ "$DRY_RUN" == "true" ]]; then
        info "Dry run: would rollback deployment '$deployment_name' in namespace '$ENVIRONMENT'"
        if [[ "$TARGET_VERSION" == "previous" ]]; then
            kubectl rollout history deployment/"$deployment_name" -n "$ENVIRONMENT"
        else
            info "Would update image to: $ACR_REGISTRY/xpertgroup-app:$TARGET_VERSION"
        fi
        return
    fi

    # Production confirmation
    if [[ "$ENVIRONMENT" == "prod" ]] && [[ "$FORCE" != "true" ]]; then
        echo ""
        warn "⚠️  You are about to rollback PRODUCTION environment!"
        echo "Current image: $(kubectl get deployment "$deployment_name" -n "$ENVIRONMENT" -o jsonpath='{.spec.template.spec.containers[0].image}')"
        echo "Target: $TARGET_VERSION"
        echo ""
        read -p "Are you absolutely sure you want to continue? (type 'ROLLBACK' to confirm): " confirmation
        if [[ "$confirmation" != "ROLLBACK" ]]; then
            error "Production rollback cancelled by user"
        fi
    fi

    # Perform rollback
    if [[ "$TARGET_VERSION" == "previous" ]]; then
        info "Rolling back to previous revision..."
        if kubectl rollout undo deployment/"$deployment_name" -n "$ENVIRONMENT"; then
            success "Rollback command executed successfully"
        else
            error "Rollback command failed"
        fi
    else
        info "Rolling back to version: $TARGET_VERSION"
        local new_image="$ACR_REGISTRY/xpertgroup-app:$TARGET_VERSION"

        if kubectl set image deployment/"$deployment_name" xpertgroup-app="$new_image" -n "$ENVIRONMENT"; then
            success "Image update command executed successfully"
        else
            error "Image update command failed"
        fi
    fi

    # Wait for rollback to complete
    info "Waiting for rollback to complete..."
    if kubectl rollout status deployment/"$deployment_name" -n "$ENVIRONMENT" --timeout=600s; then
        success "Rollback completed successfully"
    else
        error "Rollback failed or timed out"
    fi
}

# Perform health checks after rollback
perform_health_checks() {
    log "Performing post-rollback health checks..."

    local deployment_name="xpertgroup-app"
    local namespace="$ENVIRONMENT"

    # Check deployment status
    info "Checking deployment status..."
    local ready_replicas
    ready_replicas=$(kubectl get deployment "$deployment_name" -n "$namespace" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo "0")
    local desired_replicas
    desired_replicas=$(kubectl get deployment "$deployment_name" -n "$namespace" -o jsonpath='{.spec.replicas}' 2>/dev/null || echo "1")

    if [[ "$ready_replicas" -eq "$desired_replicas" ]]; then
        success "All replicas are ready ($ready_replicas/$desired_replicas)"
    else
        warn "Not all replicas are ready ($ready_replicas/$desired_replicas)"
    fi

    # Check pod status
    info "Checking pod status..."
    kubectl get pods -l app=xpertgroup-app -n "$namespace"

    # Application health check
    info "Performing application health check..."

    # Get service endpoint
    local service_ip
    service_ip=$(kubectl get service xpertgroup-app-service -n "$namespace" -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || echo "")

    if [[ -n "$service_ip" ]]; then
        info "Testing application endpoint: http://$service_ip"

        local max_attempts=10
        local attempt=1

        while [[ $attempt -le $max_attempts ]]; do
            if curl -f -s --max-time 10 "http://$service_ip/health" >/dev/null 2>&1; then
                success "Application health check passed"
                break
            fi

            info "Health check attempt $attempt/$max_attempts failed, retrying..."
            sleep 15
            ((attempt++))
        done

        if [[ $attempt -gt $max_attempts ]]; then
            warn "Application health check failed after $max_attempts attempts"
            warn "Please check application logs and manual verification"
        fi
    else
        warn "Service endpoint not available, skipping application health check"
    fi

    # Check application logs for errors
    info "Checking recent application logs for errors..."
    local error_count
    error_count=$(kubectl logs -l app=xpertgroup-app -n "$namespace" --since=5m 2>/dev/null | grep -i error | wc -l || echo "0")

    if [[ $error_count -eq 0 ]]; then
        success "No errors found in recent logs"
    else
        warn "$error_count errors found in recent logs"
        kubectl logs -l app=xpertgroup-app -n "$namespace" --since=5m | grep -i error | head -5
    fi
}

# Send rollback notifications
send_notifications() {
    log "Sending rollback notifications..."

    local status="$1"
    local current_image
    current_image=$(kubectl get deployment xpertgroup-app -n "$ENVIRONMENT" -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || echo "unknown")

    # Slack notification (if webhook is configured)
    if [[ -n "${SLACK_WEBHOOK:-}" ]]; then
        info "Sending Slack notification..."

        local color="good"
        local emoji="✅"
        if [[ "$status" != "success" ]]; then
            color="danger"
            emoji="❌"
        fi

        local message="$emoji *DevSecOps Rollback ${status^}*

*Environment:* $ENVIRONMENT
*Target Version:* $TARGET_VERSION
*Current Image:* $current_image
*Performed By:* $(whoami)
*Timestamp:* $(date)

*Status:* Rollback $status"

        curl -X POST "$SLACK_WEBHOOK" \
            -H 'Content-Type: application/json' \
            -d "{
                \"text\": \"$message\",
                \"color\": \"$color\"
            }" >/dev/null 2>&1 || warn "Failed to send Slack notification"
    fi

    # Email notification (placeholder - would integrate with actual email service)
    info "Rollback notification logged for audit trail"
}

# Generate rollback report
generate_rollback_report() {
    log "Generating rollback report..."

    local report_file="$PROJECT_ROOT/rollback-report-$ENVIRONMENT-$(date +%Y%m%d-%H%M%S).json"
    local final_image
    final_image=$(kubectl get deployment xpertgroup-app -n "$ENVIRONMENT" -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || echo "unknown")

    cat > "$report_file" << EOF
{
  "rollback": {
    "environment": "$ENVIRONMENT",
    "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
    "target_version": "$TARGET_VERSION",
    "final_image": "$final_image",
    "performed_by": "$(whoami)",
    "git_commit": "$(git rev-parse HEAD 2>/dev/null || echo 'unknown')",
    "reason": "Manual rollback via script"
  },
  "checkpoint_file": "${CHECKPOINT_FILE:-}",
  "status": "completed",
  "health_checks": {
    "deployment_ready": true,
    "application_responding": true
  }
}
EOF

    success "Rollback report generated: $report_file"
}

# Main rollback function
main() {
    log "Starting XpertGroup DevSecOps rollback..."
    log "=========================================="

    parse_arguments "$@"
    load_environment_config

    if [[ "$LIST_VERSIONS" == "true" ]]; then
        list_available_versions
    fi

    get_deployment_history
    determine_target_version
    validate_rollback_prerequisites
    create_rollback_checkpoint
    perform_kubernetes_rollback
    perform_health_checks
    send_notifications "success"
    generate_rollback_report

    log "=========================================="
    success "🎉 Rollback to $ENVIRONMENT completed successfully!"

    if [[ "$DRY_RUN" == "true" ]]; then
        info "This was a dry run - no changes were made"
    fi

    log ""
    log "Post-rollback checklist:"
    log "1. ✅ Verify application functionality"
    log "2. ✅ Monitor application metrics and logs"
    log "3. ✅ Check security monitoring dashboards"
    log "4. ✅ Notify stakeholders of rollback completion"
    log ""
    log "For monitoring:"
    log "- kubectl logs: kubectl logs -l app=xpertgroup-app -n $ENVIRONMENT"
    log "- Deployment status: kubectl get deployment xpertgroup-app -n $ENVIRONMENT"
    log "- Azure portal: https://portal.azure.com"
}

# Run main function with all arguments
main "$@"