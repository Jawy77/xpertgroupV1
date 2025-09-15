# Monitoring and Alerting Configuration for XpertGroup

# Action Group for alerts
resource "azurerm_monitor_action_group" "security_team" {
  name                = "ag-security-team-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  short_name          = "SecTeam"

  email_receiver {
    name          = "security-team"
    email_address = "security-team@xpertgroup.com"
  }

  sms_receiver {
    name         = "security-oncall"
    country_code = "1"
    phone_number = "8005551234"
  }

  webhook_receiver {
    name        = "slack-security"
    service_uri = "https://hooks.slack.com/services/PLACEHOLDER/SECURITY/WEBHOOK"
  }

  tags = local.common_tags
}

resource "azurerm_monitor_action_group" "operations_team" {
  name                = "ag-operations-team-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  short_name          = "OpsTeam"

  email_receiver {
    name          = "operations-team"
    email_address = "operations@xpertgroup.com"
  }

  webhook_receiver {
    name        = "slack-operations"
    service_uri = "https://hooks.slack.com/services/PLACEHOLDER/OPERATIONS/WEBHOOK"
  }

  tags = local.common_tags
}

# Security Alert Rules
resource "azurerm_monitor_metric_alert" "high_cpu_usage" {
  name                = "alert-high-cpu-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  scopes              = [azurerm_kubernetes_cluster.main.id]
  description         = "High CPU usage detected on AKS cluster"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"

  criteria {
    metric_namespace = "Microsoft.ContainerService/managedClusters"
    metric_name      = "node_cpu_usage_percentage"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 80
  }

  action {
    action_group_id = azurerm_monitor_action_group.operations_team.id
  }

  tags = local.common_tags
}

resource "azurerm_monitor_metric_alert" "high_memory_usage" {
  name                = "alert-high-memory-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  scopes              = [azurerm_kubernetes_cluster.main.id]
  description         = "High memory usage detected on AKS cluster"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"

  criteria {
    metric_namespace = "Microsoft.ContainerService/managedClusters"
    metric_name      = "node_memory_working_set_percentage"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 85
  }

  action {
    action_group_id = azurerm_monitor_action_group.operations_team.id
  }

  tags = local.common_tags
}

resource "azurerm_monitor_metric_alert" "pod_failures" {
  name                = "alert-pod-failures-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  scopes              = [azurerm_kubernetes_cluster.main.id]
  description         = "Pod failures detected in AKS cluster"
  severity            = 1
  frequency           = "PT1M"
  window_size         = "PT5M"

  criteria {
    metric_namespace = "Microsoft.ContainerService/managedClusters"
    metric_name      = "kube_pod_status_phase"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 5

    dimension {
      name     = "phase"
      operator = "Include"
      values   = ["Failed"]
    }
  }

  action {
    action_group_id = azurerm_monitor_action_group.security_team.id
  }

  tags = local.common_tags
}

# Log Analytics Queries for Security Monitoring
resource "azurerm_log_analytics_saved_search" "failed_logins" {
  name                       = "failed-login-attempts"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  category                   = "Security"
  display_name               = "Failed Login Attempts"

  query = <<-EOT
    AuditLogs
    | where TimeGenerated > ago(1h)
    | where OperationName == "Sign-in activity"
    | where Result == "Failed"
    | summarize FailedAttempts = count() by UserPrincipalName, bin(TimeGenerated, 5m)
    | where FailedAttempts > 5
    | order by TimeGenerated desc
  EOT

  tags = local.common_tags
}

resource "azurerm_log_analytics_saved_search" "privileged_operations" {
  name                       = "privileged-operations"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  category                   = "Security"
  display_name               = "Privileged Operations"

  query = <<-EOT
    AzureActivity
    | where TimeGenerated > ago(1h)
    | where Authorization has "Microsoft.Authorization/roleAssignments/write"
       or Authorization has "Microsoft.Authorization/policyAssignments/write"
       or Authorization has "Microsoft.KeyVault/vaults/secrets/write"
    | project TimeGenerated, Caller, OperationName, Resource, ResourceGroup
    | order by TimeGenerated desc
  EOT

  tags = local.common_tags
}

resource "azurerm_log_analytics_saved_search" "security_center_alerts" {
  name                       = "security-center-alerts"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  category                   = "Security"
  display_name               = "Security Center High/Critical Alerts"

  query = <<-EOT
    SecurityAlert
    | where TimeGenerated > ago(1h)
    | where AlertSeverity in ("High", "Critical")
    | project TimeGenerated, AlertName, AlertSeverity, Description, CompromisedEntity
    | order by TimeGenerated desc
  EOT

  tags = local.common_tags
}

# Scheduled Query Rules for Log Analytics
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "security_incidents" {
  name                = "alert-security-incidents-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location

  evaluation_frequency = "PT5M"
  window_duration      = "PT10M"
  scopes               = [azurerm_log_analytics_workspace.main.id]
  severity             = 1

  criteria {
    query = <<-EOT
      SecurityAlert
      | where TimeGenerated > ago(10m)
      | where AlertSeverity in ("High", "Critical")
      | summarize AlertCount = count() by AlertName
      | where AlertCount > 0
    EOT

    time_aggregation_method = "Count"
    threshold               = 0
    operator                = "GreaterThan"
  }

  action {
    action_groups = [azurerm_monitor_action_group.security_team.id]
  }

  description = "Alert when high or critical security incidents are detected"
  enabled     = true

  tags = local.common_tags
}

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "unusual_activity" {
  name                = "alert-unusual-activity-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location

  evaluation_frequency = "PT15M"
  window_duration      = "PT30M"
  scopes               = [azurerm_log_analytics_workspace.main.id]
  severity             = 2

  criteria {
    query = <<-EOT
      AuditLogs
      | where TimeGenerated > ago(30m)
      | where OperationName has "delete" or OperationName has "remove"
      | where Result == "Success"
      | summarize Operations = count() by UserPrincipalName, bin(TimeGenerated, 5m)
      | where Operations > 10
    EOT

    time_aggregation_method = "Count"
    threshold               = 0
    operator                = "GreaterThan"
  }

  action {
    action_groups = [azurerm_monitor_action_group.security_team.id]
  }

  description = "Alert on unusual deletion/removal activity"
  enabled     = true

  tags = local.common_tags
}

# Application Insights alerts
resource "azurerm_monitor_metric_alert" "application_errors" {
  name                = "alert-app-errors-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  scopes              = [azurerm_application_insights.main.id]
  description         = "High error rate in application"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"

  criteria {
    metric_namespace = "Microsoft.Insights/components"
    metric_name      = "exceptions/count"
    aggregation      = "Count"
    operator         = "GreaterThan"
    threshold        = 10
  }

  action {
    action_group_id = azurerm_monitor_action_group.operations_team.id
  }

  tags = local.common_tags
}

resource "azurerm_monitor_metric_alert" "response_time" {
  name                = "alert-response-time-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  scopes              = [azurerm_application_insights.main.id]
  description         = "High response time detected"
  severity            = 3
  frequency           = "PT1M"
  window_size         = "PT5M"

  criteria {
    metric_namespace = "Microsoft.Insights/components"
    metric_name      = "requests/duration"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 5000  # 5 seconds
  }

  action {
    action_group_id = azurerm_monitor_action_group.operations_team.id
  }

  tags = local.common_tags
}

# Database monitoring
resource "azurerm_monitor_metric_alert" "database_cpu" {
  name                = "alert-db-cpu-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  scopes              = [azurerm_postgresql_flexible_server.main.id]
  description         = "High CPU usage on database server"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"

  criteria {
    metric_namespace = "Microsoft.DBforPostgreSQL/flexibleServers"
    metric_name      = "cpu_percent"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 80
  }

  action {
    action_group_id = azurerm_monitor_action_group.operations_team.id
  }

  tags = local.common_tags
}

resource "azurerm_monitor_metric_alert" "database_connections" {
  name                = "alert-db-connections-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  scopes              = [azurerm_postgresql_flexible_server.main.id]
  description         = "High number of database connections"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"

  criteria {
    metric_namespace = "Microsoft.DBforPostgreSQL/flexibleServers"
    metric_name      = "active_connections"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 80
  }

  action {
    action_group_id = azurerm_monitor_action_group.operations_team.id
  }

  tags = local.common_tags
}

# Workbook for security dashboard
resource "azurerm_application_insights_workbook" "security_dashboard" {
  name                = "security-dashboard-${var.environment}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  display_name        = "XpertGroup Security Dashboard"
  data_json = jsonencode({
    version = "Notebook/1.0"
    items = [
      {
        type = 3
        content = {
          version = "KqlItem/1.0"
          query = "SecurityAlert | where TimeGenerated > ago(24h) | summarize count() by AlertSeverity | render piechart"
          size = 1
          title = "Security Alerts by Severity (24h)"
          timeContext = {
            durationMs = 86400000
          }
          queryType = 0
          resourceType = "microsoft.operationalinsights/workspaces"
        }
      }
    ]
  })

  source_id = azurerm_application_insights.main.id

  tags = local.common_tags
}

# Outputs for monitoring
output "log_analytics_workspace_name" {
  description = "Name of the Log Analytics workspace"
  value       = azurerm_log_analytics_workspace.main.name
}

output "application_insights_name" {
  description = "Name of the Application Insights instance"
  value       = azurerm_application_insights.main.name
}

output "security_action_group_id" {
  description = "ID of the security team action group"
  value       = azurerm_monitor_action_group.security_team.id
}

output "operations_action_group_id" {
  description = "ID of the operations team action group"
  value       = azurerm_monitor_action_group.operations_team.id
}