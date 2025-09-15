# Variables for XpertGroup Infrastructure

variable "project_name" {
  description = "Name of the project"
  type        = string
  default     = "xpertgroup"

  validation {
    condition     = length(var.project_name) >= 3 && length(var.project_name) <= 20
    error_message = "Project name must be between 3 and 20 characters."
  }
}

variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "location" {
  description = "Azure region for resources"
  type        = string
  default     = "East US"

  validation {
    condition = contains([
      "East US", "East US 2", "West US", "West US 2", "West US 3",
      "Central US", "North Central US", "South Central US",
      "West Central US", "Canada Central", "Canada East",
      "North Europe", "West Europe", "UK South", "UK West",
      "France Central", "Germany West Central", "Switzerland North",
      "Norway East", "Sweden Central"
    ], var.location)
    error_message = "Location must be a valid Azure region."
  }
}

variable "kubernetes_version" {
  description = "Kubernetes version for AKS cluster"
  type        = string
  default     = "1.28"

  validation {
    condition     = can(regex("^1\\.(2[7-9]|[3-9][0-9])$", var.kubernetes_version))
    error_message = "Kubernetes version must be 1.27 or higher."
  }
}

variable "node_count" {
  description = "Number of nodes in the default node pool"
  type        = number
  default     = 2

  validation {
    condition     = var.node_count >= 1 && var.node_count <= 10
    error_message = "Node count must be between 1 and 10."
  }
}

variable "node_vm_size" {
  description = "VM size for system node pool"
  type        = string
  default     = "Standard_D2s_v5"

  validation {
    condition = contains([
      "Standard_D2s_v5", "Standard_D4s_v5", "Standard_D8s_v5",
      "Standard_D2s_v4", "Standard_D4s_v4", "Standard_D8s_v4",
      "Standard_B2s", "Standard_B4ms", "Standard_B8ms"
    ], var.node_vm_size)
    error_message = "VM size must be a valid Azure VM size for AKS."
  }
}

variable "app_node_count" {
  description = "Number of nodes in the application node pool"
  type        = number
  default     = 3

  validation {
    condition     = var.app_node_count >= 1 && var.app_node_count <= 20
    error_message = "Application node count must be between 1 and 20."
  }
}

variable "app_node_vm_size" {
  description = "VM size for application node pool"
  type        = string
  default     = "Standard_D4s_v5"

  validation {
    condition = contains([
      "Standard_D2s_v5", "Standard_D4s_v5", "Standard_D8s_v5", "Standard_D16s_v5",
      "Standard_D2s_v4", "Standard_D4s_v4", "Standard_D8s_v4", "Standard_D16s_v4"
    ], var.app_node_vm_size)
    error_message = "Application VM size must be a valid Azure VM size."
  }
}

variable "db_admin_username" {
  description = "Administrator username for PostgreSQL server"
  type        = string
  default     = "xpertadmin"

  validation {
    condition     = length(var.db_admin_username) >= 3 && length(var.db_admin_username) <= 20
    error_message = "Database admin username must be between 3 and 20 characters."
  }

  validation {
    condition = !contains([
      "admin", "administrator", "root", "postgres", "sa", "guest"
    ], lower(var.db_admin_username))
    error_message = "Database admin username cannot be a reserved word."
  }
}

variable "db_admin_password" {
  description = "Administrator password for PostgreSQL server"
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.db_admin_password) >= 12
    error_message = "Database admin password must be at least 12 characters long."
  }

  validation {
    condition = can(regex("^(?=.*[a-z])(?=.*[A-Z])(?=.*\\d)(?=.*[@$!%*?&])[A-Za-z\\d@$!%*?&]", var.db_admin_password))
    error_message = "Database admin password must contain uppercase, lowercase, number, and special character."
  }
}

variable "aks_admin_group_object_ids" {
  description = "Object IDs of Azure AD groups that will have admin access to AKS"
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for id in var.aks_admin_group_object_ids : can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", id))
    ])
    error_message = "All group object IDs must be valid UUIDs."
  }
}

variable "enable_auto_scaling" {
  description = "Enable auto-scaling for AKS node pools"
  type        = bool
  default     = true
}

variable "min_node_count" {
  description = "Minimum number of nodes for auto-scaling"
  type        = number
  default     = 1

  validation {
    condition     = var.min_node_count >= 1 && var.min_node_count <= 5
    error_message = "Minimum node count must be between 1 and 5."
  }
}

variable "max_node_count" {
  description = "Maximum number of nodes for auto-scaling"
  type        = number
  default     = 10

  validation {
    condition     = var.max_node_count >= 2 && var.max_node_count <= 50
    error_message = "Maximum node count must be between 2 and 50."
  }
}

variable "log_retention_days" {
  description = "Number of days to retain logs"
  type        = number
  default     = 90

  validation {
    condition     = var.log_retention_days >= 30 && var.log_retention_days <= 730
    error_message = "Log retention must be between 30 and 730 days."
  }
}

variable "backup_retention_days" {
  description = "Number of days to retain database backups"
  type        = number
  default     = 35

  validation {
    condition     = var.backup_retention_days >= 7 && var.backup_retention_days <= 35
    error_message = "Backup retention must be between 7 and 35 days."
  }
}

variable "enable_container_insights" {
  description = "Enable Azure Monitor for containers"
  type        = bool
  default     = true
}

variable "enable_network_policy" {
  description = "Enable network policy for AKS"
  type        = bool
  default     = true
}

variable "enable_private_cluster" {
  description = "Enable private cluster for AKS"
  type        = bool
  default     = true
}

variable "tags" {
  description = "Additional tags to apply to resources"
  type        = map(string)
  default     = {}

  validation {
    condition = alltrue([
      for tag_key, tag_value in var.tags : length(tag_key) <= 50 && length(tag_value) <= 150
    ])
    error_message = "Tag keys must be <= 50 characters and values <= 150 characters."
  }
}

# Common tags that will be applied to all resources
locals {
  common_tags = merge(
    {
      Project             = var.project_name
      Environment         = var.environment
      ManagedBy          = "Terraform"
      SecurityCompliance = "DevSecOps"
      Owner              = "XpertGroup"
      CostCenter         = "IT-Security"
      BackupSchedule     = "Daily"
      MonitoringEnabled  = "true"
      CreatedDate        = formatdate("YYYY-MM-DD", timestamp())
    },
    var.tags
  )
}