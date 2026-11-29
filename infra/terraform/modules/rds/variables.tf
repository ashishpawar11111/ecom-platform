variable "env" {
  description = "Environment name."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID where the RDS security group is created."
  type        = string
}

variable "private_subnets" {
  description = "Private subnet IDs for the DB subnet group."
  type        = list(string)

  validation {
    condition     = length(var.private_subnets) >= 2
    error_message = "RDS requires private subnets in at least two Availability Zones."
  }
}

variable "app_security_group_id" {
  description = "Node.js security group ID permitted to reach PostgreSQL."
  type        = string
}

variable "instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.t3.micro"
}

variable "engine_version" {
  description = "PostgreSQL engine version compatible with the parameter group family."
  type        = string
  default     = "16.4"

  validation {
    condition     = can(regex("^16\\.", var.engine_version))
    error_message = "engine_version must be a PostgreSQL 16.x version."
  }
}

variable "allocated_storage" {
  description = "Initial encrypted storage allocation in GiB."
  type        = number
  default     = 20

  validation {
    condition     = var.allocated_storage >= 20
    error_message = "allocated_storage must be at least 20 GiB."
  }
}

variable "database_name" {
  description = "Initial PostgreSQL database name."
  type        = string
  default     = "ecom"

  validation {
    condition     = can(regex("^[A-Za-z][A-Za-z0-9_]{0,62}$", var.database_name))
    error_message = "database_name must start with a letter and contain only letters, digits, or underscores."
  }
}

variable "master_username" {
  description = "RDS master username. The password is managed by AWS Secrets Manager."
  type        = string
  default     = "ecom_admin"
}

variable "backup_retention_days" {
  description = "Automated backup retention period in days."
  type        = number
  default     = 1

  validation {
    condition     = var.backup_retention_days >= 1 && var.backup_retention_days <= 35
    error_message = "backup_retention_days must be between 1 and 35."
  }
}

variable "common_tags" {
  description = "Tags applied to RDS resources."
  type        = map(string)
  default     = {}
}
