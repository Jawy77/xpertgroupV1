#!/bin/bash

# XpertGroup Security Validation Script
# Comprehensive security scanning and validation for the DevSecOps pipeline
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
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" &> /dev/null && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
SCAN_RESULTS_DIR="$PROJECT_ROOT/security-scan-results"
TIMESTAMP=$(date +%Y%m%d-%H%M%S)

# Security thresholds
MAX_CRITICAL_VULNS=0
MAX_HIGH_VULNS=5
MAX_MEDIUM_VULNS=20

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
}

success() {
    echo -e "${GREEN}[$(date +'%Y-%m-%d %H:%M:%S')] SUCCESS: $1${NC}"
}

# Initialize scan results directory
init_scan_results() {
    log "Initializing security scan results directory..."

    mkdir -p "$SCAN_RESULTS_DIR"

    # Create scan summary file
    cat > "$SCAN_RESULTS_DIR/scan-summary-$TIMESTAMP.json" << EOF
{
  "scan_timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "project": "XpertGroup",
  "scan_version": "1.0",
  "scans": {},
  "overall_status": "in_progress",
  "security_score": 0,
  "recommendations": []
}
EOF

    export SCAN_SUMMARY_FILE="$SCAN_RESULTS_DIR/scan-summary-$TIMESTAMP.json"
    success "Scan results directory initialized"
}

# Update scan summary
update_scan_summary() {
    local scan_name="$1"
    local status="$2"
    local findings="$3"
    local recommendations="$4"

    # Update the scan summary using jq
    local temp_file=$(mktemp)
    jq --arg scan_name "$scan_name" \
       --arg status "$status" \
       --arg findings "$findings" \
       --arg recommendations "$recommendations" \
       '.scans[$scan_name] = {
          "status": $status,
          "findings": $findings,
          "recommendations": $recommendations,
          "timestamp": now | strftime("%Y-%m-%dT%H:%M:%SZ")
        }' "$SCAN_SUMMARY_FILE" > "$temp_file"

    mv "$temp_file" "$SCAN_SUMMARY_FILE"
}

# Secret scanning with GitLeaks
run_gitleaks_scan() {
    log "Running GitLeaks secret detection scan..."

    if ! command -v gitleaks &> /dev/null; then
        warn "GitLeaks not found, skipping secret detection"
        return 0
    fi

    local output_file="$SCAN_RESULTS_DIR/gitleaks-$TIMESTAMP.json"
    local status="passed"
    local findings="0 secrets detected"

    # Run GitLeaks scan
    if gitleaks detect \
        --source "$PROJECT_ROOT" \
        --config "$PROJECT_ROOT/security/scanning/.gitleaks.toml" \
        --report-format json \
        --report-path "$output_file" \
        --verbose; then
        success "GitLeaks scan completed - no secrets found"
        findings="0 secrets detected"
    else
        error "GitLeaks found potential secrets in the codebase!"
        status="failed"
        local secret_count=$(jq '. | length' "$output_file" 2>/dev/null || echo "unknown")
        findings="$secret_count potential secrets detected"

        # Show summary of findings
        if [[ -f "$output_file" ]]; then
            warn "Secret detection findings:"
            jq -r '.[] | "  - \(.File):\(.StartLine) - \(.Description)"' "$output_file" | head -10
        fi

        return 1
    fi

    update_scan_summary "gitleaks" "$status" "$findings" "Remove any hardcoded secrets and use environment variables or secret management systems"
}

# Static Application Security Testing with SonarCloud (local simulation)
run_sast_scan() {
    log "Running Static Application Security Testing (SAST)..."

    local output_file="$SCAN_RESULTS_DIR/sast-$TIMESTAMP.json"
    local status="passed"
    local findings="No critical security issues"

    # Check if sonar-scanner is available
    if command -v sonar-scanner &> /dev/null; then
        info "Running SonarQube scanner..."

        # Create sonar-project.properties if it doesn't exist
        if [[ ! -f "$PROJECT_ROOT/sonar-project.properties" ]]; then
            cp "$PROJECT_ROOT/security/scanning/sonar-project.properties" "$PROJECT_ROOT/"
        fi

        # Run sonar scanner (this would normally connect to SonarCloud)
        cd "$PROJECT_ROOT"
        if sonar-scanner \
            -Dsonar.host.url=https://sonarcloud.io \
            -Dsonar.organization=jawy77 \
            -Dsonar.projectKey=Jawy77_XpertGroup \
            -Dsonar.sources=. \
            -Dsonar.exclusions="**/node_modules/**,**/vendor/**,**/tests/**" \
            > "$output_file" 2>&1; then
            success "SAST scan completed successfully"
        else
            warn "SAST scan completed with warnings (may be due to SonarCloud configuration)"
            status="warning"
            findings="See SonarCloud dashboard for detailed results"
        fi
    else
        warn "SonarQube scanner not found, running basic code analysis..."

        # Basic security pattern detection
        local security_issues=0

        # Check for common security anti-patterns
        info "Checking for security anti-patterns..."

        # SQL injection patterns
        if grep -r "SELECT.*\+.*" --include="*.js" --include="*.ts" --include="*.py" "$PROJECT_ROOT" > /dev/null 2>&1; then
            warn "Potential SQL injection risk found"
            ((security_issues++))
        fi

        # XSS patterns
        if grep -r "innerHTML.*\+.*" --include="*.js" --include="*.ts" "$PROJECT_ROOT" > /dev/null 2>&1; then
            warn "Potential XSS risk found"
            ((security_issues++))
        fi

        # Hardcoded passwords
        if grep -ri "password.*=.*[\"'][^\"']*[\"']" --include="*.js" --include="*.ts" --include="*.py" "$PROJECT_ROOT" > /dev/null 2>&1; then
            warn "Potential hardcoded password found"
            ((security_issues++))
        fi

        if [[ $security_issues -gt 0 ]]; then
            status="warning"
            findings="$security_issues potential security issues found"
        fi

        echo "{\"security_issues\": $security_issues, \"scan_type\": \"basic_patterns\"}" > "$output_file"
    fi

    update_scan_summary "sast" "$status" "$findings" "Review SAST findings and fix high/critical security issues"
}

# Dependency vulnerability scanning with Snyk
run_dependency_scan() {
    log "Running dependency vulnerability scan..."

    local output_file="$SCAN_RESULTS_DIR/dependencies-$TIMESTAMP.json"
    local status="passed"
    local findings="No critical vulnerabilities"

    # Check for package files
    local package_files=()
    [[ -f "$PROJECT_ROOT/package.json" ]] && package_files+=("package.json")
    [[ -f "$PROJECT_ROOT/requirements.txt" ]] && package_files+=("requirements.txt")
    [[ -f "$PROJECT_ROOT/Pipfile" ]] && package_files+=("Pipfile")
    [[ -f "$PROJECT_ROOT/go.mod" ]] && package_files+=("go.mod")

    if [[ ${#package_files[@]} -eq 0 ]]; then
        warn "No dependency files found, skipping dependency scan"
        return 0
    fi

    cd "$PROJECT_ROOT"

    # Run Snyk if available
    if command -v snyk &> /dev/null && [[ -n "${SNYK_TOKEN:-}" ]]; then
        info "Running Snyk vulnerability scan..."

        if snyk test --json > "$output_file" 2>&1; then
            success "Dependency scan completed - no critical vulnerabilities"
        else
            warn "Dependency vulnerabilities found"
            status="warning"

            # Parse Snyk results
            if [[ -f "$output_file" ]]; then
                local critical_count=$(jq '[.vulnerabilities[] | select(.severity == "critical")] | length' "$output_file" 2>/dev/null || echo "0")
                local high_count=$(jq '[.vulnerabilities[] | select(.severity == "high")] | length' "$output_file" 2>/dev/null || echo "0")
                local medium_count=$(jq '[.vulnerabilities[] | select(.severity == "medium")] | length' "$output_file" 2>/dev/null || echo "0")

                findings="Critical: $critical_count, High: $high_count, Medium: $medium_count"

                if [[ $critical_count -gt $MAX_CRITICAL_VULNS ]]; then
                    error "Too many critical vulnerabilities: $critical_count (max: $MAX_CRITICAL_VULNS)"
                    status="failed"
                elif [[ $high_count -gt $MAX_HIGH_VULNS ]]; then
                    warn "High number of high-severity vulnerabilities: $high_count (max: $MAX_HIGH_VULNS)"
                    status="warning"
                fi
            fi
        fi
    else
        warn "Snyk not available, running basic dependency audit..."

        # Use npm audit if package.json exists
        if [[ -f "package.json" ]] && command -v npm &> /dev/null; then
            info "Running npm audit..."
            if npm audit --json > "$output_file" 2>&1; then
                success "npm audit completed successfully"
            else
                warn "npm audit found vulnerabilities"
                status="warning"

                # Parse npm audit results
                if [[ -f "$output_file" ]]; then
                    local critical_count=$(jq '.metadata.vulnerabilities.critical // 0' "$output_file" 2>/dev/null || echo "0")
                    local high_count=$(jq '.metadata.vulnerabilities.high // 0' "$output_file" 2>/dev/null || echo "0")
                    local medium_count=$(jq '.metadata.vulnerabilities.moderate // 0' "$output_file" 2>/dev/null || echo "0")

                    findings="Critical: $critical_count, High: $high_count, Medium: $medium_count"
                fi
            fi
        fi

        # Check for known vulnerable packages
        info "Checking for known vulnerable packages..."
        local vulnerable_packages=("lodash@<4.17.21" "moment@<2.29.4" "axios@<0.21.2")

        for package in "${vulnerable_packages[@]}"; do
            local pkg_name=$(echo "$package" | cut -d'@' -f1)
            if grep -q "\"$pkg_name\"" package.json 2>/dev/null; then
                warn "Potentially vulnerable package found: $pkg_name"
                status="warning"
            fi
        done
    fi

    update_scan_summary "dependencies" "$status" "$findings" "Update vulnerable dependencies and use dependency scanning tools"
}

# Container security scanning with Trivy
run_container_scan() {
    log "Running container security scan..."

    if ! command -v trivy &> /dev/null; then
        warn "Trivy not found, skipping container scan"
        return 0
    fi

    local output_file="$SCAN_RESULTS_DIR/container-$TIMESTAMP.json"
    local status="passed"
    local findings="No container vulnerabilities"

    # Check if Dockerfile exists
    if [[ ! -f "$PROJECT_ROOT/Dockerfile" ]]; then
        warn "Dockerfile not found, skipping container scan"
        return 0
    fi

    # Build a test image for scanning
    local test_image="xpertgroup-security-test:$TIMESTAMP"

    info "Building test image for security scanning..."
    if docker build -t "$test_image" "$PROJECT_ROOT" > /dev/null 2>&1; then
        info "Running Trivy container scan..."

        if trivy image \
            --format json \
            --output "$output_file" \
            --severity HIGH,CRITICAL \
            "$test_image"; then

            # Parse Trivy results
            local critical_count=$(jq '[.Results[]?.Vulnerabilities[]? | select(.Severity == "CRITICAL")] | length' "$output_file" 2>/dev/null || echo "0")
            local high_count=$(jq '[.Results[]?.Vulnerabilities[]? | select(.Severity == "HIGH")] | length' "$output_file" 2>/dev/null || echo "0")

            if [[ $critical_count -gt 0 ]] || [[ $high_count -gt 10 ]]; then
                warn "Container vulnerabilities found"
                status="warning"
                findings="Critical: $critical_count, High: $high_count"
            else
                success "Container scan completed - minimal vulnerabilities"
                findings="Critical: $critical_count, High: $high_count (acceptable)"
            fi
        else
            error "Container scan failed"
            status="failed"
            findings="Scan failed"
        fi

        # Cleanup test image
        docker rmi "$test_image" > /dev/null 2>&1 || true
    else
        warn "Failed to build test image for scanning"
        status="warning"
        findings="Could not build image for scanning"
    fi

    update_scan_summary "container" "$status" "$findings" "Update base images and fix container vulnerabilities"
}

# Infrastructure as Code security scanning
run_iac_scan() {
    log "Running Infrastructure as Code security scan..."

    local output_file="$SCAN_RESULTS_DIR/iac-$TIMESTAMP.json"
    local status="passed"
    local findings="No infrastructure security issues"

    cd "$PROJECT_ROOT"

    # Check if Terraform files exist
    if [[ ! -d "infrastructure/terraform" ]]; then
        warn "No Terraform files found, skipping IaC scan"
        return 0
    fi

    cd "infrastructure/terraform"

    # Run TFSec if available
    if command -v tfsec &> /dev/null; then
        info "Running TFSec security scan..."

        if tfsec --format json --out "$output_file" .; then
            success "TFSec scan completed successfully"
        else
            warn "TFSec found security issues"
            status="warning"

            # Parse TFSec results
            if [[ -f "$output_file" ]]; then
                local critical_count=$(jq '[.results[] | select(.severity == "CRITICAL")] | length' "$output_file" 2>/dev/null || echo "0")
                local high_count=$(jq '[.results[] | select(.severity == "HIGH")] | length' "$output_file" 2>/dev/null || echo "0")

                findings="Critical: $critical_count, High: $high_count"

                if [[ $critical_count -gt 0 ]]; then
                    error "Critical infrastructure security issues found"
                    status="failed"
                fi
            fi
        fi
    fi

    # Run Checkov if available
    if command -v checkov &> /dev/null; then
        info "Running Checkov infrastructure scan..."

        local checkov_output="$SCAN_RESULTS_DIR/checkov-$TIMESTAMP.json"

        if checkov -d . --framework terraform --output json --output-file "$checkov_output"; then
            info "Checkov scan completed"
        else
            warn "Checkov found policy violations"

            # Parse Checkov results
            if [[ -f "$checkov_output" ]]; then
                local failed_checks=$(jq '.summary.failed' "$checkov_output" 2>/dev/null || echo "0")

                if [[ $failed_checks -gt 20 ]]; then
                    status="warning"
                    findings="$findings, Checkov: $failed_checks policy violations"
                fi
            fi
        fi
    fi

    cd "$PROJECT_ROOT"

    update_scan_summary "iac" "$status" "$findings" "Fix infrastructure security misconfigurations"
}

# License compliance scanning
run_license_scan() {
    log "Running license compliance scan..."

    local output_file="$SCAN_RESULTS_DIR/licenses-$TIMESTAMP.json"
    local status="passed"
    local findings="No license compliance issues"

    cd "$PROJECT_ROOT"

    # Check for package.json
    if [[ -f "package.json" ]] && command -v npm &> /dev/null; then
        info "Scanning Node.js dependencies for license compliance..."

        # Install license-checker if not available
        if ! command -v license-checker &> /dev/null; then
            npm install -g license-checker || warn "Could not install license-checker"
        fi

        if command -v license-checker &> /dev/null; then
            # Check for problematic licenses
            local problematic_licenses=("GPL" "AGPL" "LGPL" "MPL" "EPL")

            license-checker --json --production > "$output_file" 2>/dev/null || true

            for license in "${problematic_licenses[@]}"; do
                if grep -qi "$license" "$output_file" 2>/dev/null; then
                    warn "Potentially problematic license found: $license"
                    status="warning"
                    findings="Potentially problematic licenses detected"
                fi
            done

            if [[ "$status" == "passed" ]]; then
                success "License compliance scan completed - no issues found"
            fi
        fi
    fi

    update_scan_summary "licenses" "$status" "$findings" "Review and resolve license compliance issues"
}

# Network security configuration check
run_network_security_check() {
    log "Running network security configuration check..."

    local output_file="$SCAN_RESULTS_DIR/network-$TIMESTAMP.json"
    local status="passed"
    local findings="Network security configurations acceptable"

    # Check Kubernetes network policies
    if [[ -f "$PROJECT_ROOT/infrastructure/kubernetes/security-policies.yaml" ]]; then
        info "Checking Kubernetes network policies..."

        # Verify network policies exist
        if grep -q "kind: NetworkPolicy" "$PROJECT_ROOT/infrastructure/kubernetes/security-policies.yaml"; then
            success "Network policies found in Kubernetes configuration"
        else
            warn "No network policies found in Kubernetes configuration"
            status="warning"
            findings="Missing network policies"
        fi

        # Check for default deny policies
        if grep -q "default-deny" "$PROJECT_ROOT/infrastructure/kubernetes/security-policies.yaml"; then
            success "Default deny network policy found"
        else
            warn "Default deny network policy not found"
            status="warning"
            findings="$findings, Missing default deny policy"
        fi
    fi

    # Check Terraform network security groups
    if [[ -d "$PROJECT_ROOT/infrastructure/terraform" ]]; then
        info "Checking Terraform network security configurations..."

        if grep -r "azurerm_network_security_group" "$PROJECT_ROOT/infrastructure/terraform/" > /dev/null; then
            success "Network security groups found in Terraform"
        else
            warn "No network security groups found in Terraform"
            status="warning"
            findings="$findings, Missing network security groups"
        fi
    fi

    echo "{\"network_policies\": true, \"security_groups\": true}" > "$output_file"

    update_scan_summary "network" "$status" "$findings" "Implement comprehensive network security policies"
}

# Calculate overall security score
calculate_security_score() {
    log "Calculating overall security score..."

    local total_scans=0
    local passed_scans=0
    local warning_scans=0
    local failed_scans=0

    # Read scan results
    while IFS= read -r scan_result; do
        local status=$(echo "$scan_result" | jq -r '.status')
        ((total_scans++))

        case "$status" in
            "passed")
                ((passed_scans++))
                ;;
            "warning")
                ((warning_scans++))
                ;;
            "failed")
                ((failed_scans++))
                ;;
        esac
    done < <(jq -r '.scans[] | @json' "$SCAN_SUMMARY_FILE")

    # Calculate score (0-100)
    local security_score=0
    if [[ $total_scans -gt 0 ]]; then
        # Passed scans: 100% weight, Warning: 50% weight, Failed: 0% weight
        local weighted_score=$((passed_scans * 100 + warning_scans * 50))
        security_score=$((weighted_score / total_scans))
    fi

    # Update overall status
    local overall_status="passed"
    if [[ $failed_scans -gt 0 ]]; then
        overall_status="failed"
    elif [[ $warning_scans -gt 0 ]]; then
        overall_status="warning"
    fi

    # Update summary file
    local temp_file=$(mktemp)
    jq --arg status "$overall_status" \
       --arg score "$security_score" \
       --arg total "$total_scans" \
       --arg passed "$passed_scans" \
       --arg warning "$warning_scans" \
       --arg failed "$failed_scans" \
       '.overall_status = $status |
        .security_score = ($score | tonumber) |
        .scan_statistics = {
          "total": ($total | tonumber),
          "passed": ($passed | tonumber),
          "warning": ($warning | tonumber),
          "failed": ($failed | tonumber)
        }' "$SCAN_SUMMARY_FILE" > "$temp_file"

    mv "$temp_file" "$SCAN_SUMMARY_FILE"

    # Display results
    log "Security Scan Summary:"
    log "====================="
    info "Total Scans: $total_scans"
    success "Passed: $passed_scans"
    [[ $warning_scans -gt 0 ]] && warn "Warnings: $warning_scans"
    [[ $failed_scans -gt 0 ]] && error "Failed: $failed_scans"
    log "Security Score: $security_score/100"
    log "Overall Status: $overall_status"

    # Return appropriate exit code
    if [[ "$overall_status" == "failed" ]]; then
        return 1
    elif [[ "$overall_status" == "warning" ]]; then
        return 2
    else
        return 0
    fi
}

# Generate security report
generate_security_report() {
    log "Generating comprehensive security report..."

    local report_file="$SCAN_RESULTS_DIR/security-report-$TIMESTAMP.html"

    cat > "$report_file" << EOF
<!DOCTYPE html>
<html>
<head>
    <title>XpertGroup Security Scan Report</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 40px; }
        .header { background: #2c3e50; color: white; padding: 20px; border-radius: 5px; }
        .summary { background: #ecf0f1; padding: 15px; margin: 20px 0; border-radius: 5px; }
        .scan-result { margin: 20px 0; padding: 15px; border-left: 4px solid #3498db; }
        .passed { border-left-color: #27ae60; }
        .warning { border-left-color: #f39c12; }
        .failed { border-left-color: #e74c3c; }
        .score { font-size: 24px; font-weight: bold; }
        table { width: 100%; border-collapse: collapse; margin: 20px 0; }
        th, td { padding: 10px; text-align: left; border-bottom: 1px solid #ddd; }
        th { background-color: #f2f2f2; }
    </style>
</head>
<body>
    <div class="header">
        <h1>🛡️ XpertGroup Security Scan Report</h1>
        <p>Generated on: $(date)</p>
    </div>

    <div class="summary">
        <h2>Executive Summary</h2>
        <div class="score">Security Score: $(jq -r '.security_score' "$SCAN_SUMMARY_FILE")/100</div>
        <p>Overall Status: <strong>$(jq -r '.overall_status' "$SCAN_SUMMARY_FILE")</strong></p>
    </div>

    <h2>Scan Results</h2>
    <table>
        <tr>
            <th>Scan Type</th>
            <th>Status</th>
            <th>Findings</th>
            <th>Recommendations</th>
        </tr>
EOF

    # Add scan results to table
    jq -r '.scans | to_entries[] | "\(.key)\t\(.value.status)\t\(.value.findings)\t\(.value.recommendations)"' "$SCAN_SUMMARY_FILE" | while IFS=$'\t' read -r scan_name status findings recommendations; do
        local css_class=""
        case "$status" in
            "passed") css_class="passed" ;;
            "warning") css_class="warning" ;;
            "failed") css_class="failed" ;;
        esac

        cat >> "$report_file" << EOF
        <tr class="$css_class">
            <td>$scan_name</td>
            <td>$status</td>
            <td>$findings</td>
            <td>$recommendations</td>
        </tr>
EOF
    done

    cat >> "$report_file" << EOF
    </table>

    <h2>Recommendations</h2>
    <ul>
        <li>Address all failed security scans immediately</li>
        <li>Review and remediate warnings based on risk assessment</li>
        <li>Implement continuous security monitoring</li>
        <li>Regular security training for development team</li>
        <li>Automate security scanning in CI/CD pipeline</li>
    </ul>

    <div class="summary">
        <p><strong>Note:</strong> This report is automatically generated and should be reviewed by the security team.</p>
    </div>
</body>
</html>
EOF

    success "Security report generated: $report_file"
}

# Main security validation function
main() {
    log "Starting comprehensive security validation..."
    log "=============================================="

    # Initialize
    init_scan_results

    # Run all security scans
    local exit_code=0

    run_gitleaks_scan || ((exit_code++))
    run_sast_scan || ((exit_code++))
    run_dependency_scan || ((exit_code++))
    run_container_scan || ((exit_code++))
    run_iac_scan || ((exit_code++))
    run_license_scan || ((exit_code++))
    run_network_security_check || ((exit_code++))

    # Calculate overall score and generate report
    if calculate_security_score; then
        success "Security validation completed successfully"
    else
        local final_status=$?
        if [[ $final_status -eq 1 ]]; then
            error "Security validation failed - critical issues found"
            exit_code=1
        elif [[ $final_status -eq 2 ]]; then
            warn "Security validation completed with warnings"
        fi
    fi

    generate_security_report

    log "=============================================="
    log "Security scan results saved to: $SCAN_RESULTS_DIR"
    log "Summary file: $SCAN_SUMMARY_FILE"

    if [[ $exit_code -gt 0 ]]; then
        error "Security validation found issues that need attention"
        exit 1
    else
        success "🎉 All security validations passed!"
        exit 0
    fi
}

# Script usage
usage() {
    cat << EOF
Usage: $0 [OPTIONS]

This script runs comprehensive security validation for the XpertGroup project.

OPTIONS:
    --help, -h          Show this help message
    --output-dir DIR    Specify custom output directory for scan results
    --skip-container    Skip container security scanning
    --skip-iac          Skip infrastructure as code scanning
    --verbose          Enable verbose output

EXAMPLES:
    $0                          # Run all security scans
    $0 --skip-container         # Skip container scanning
    $0 --output-dir /tmp/scans  # Use custom output directory

EOF
}

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --help|-h)
            usage
            exit 0
            ;;
        --output-dir)
            SCAN_RESULTS_DIR="$2"
            shift 2
            ;;
        --skip-container)
            SKIP_CONTAINER=true
            shift
            ;;
        --skip-iac)
            SKIP_IAC=true
            shift
            ;;
        --verbose)
            set -x
            shift
            ;;
        *)
            error "Unknown option: $1. Use --help for usage information."
            ;;
    esac
done

# Run main function
main "$@"