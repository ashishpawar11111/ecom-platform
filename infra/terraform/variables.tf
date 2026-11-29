variable "aws_region" {
  description = "AWS region for the complete environment."
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Deployment environment."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "vpc_cidr" {
  description = "IPv4 CIDR for the VPC."
  type        = string
}

variable "availability_zones" {
  description = "Availability zones. Use at least two because RDS needs a multi-AZ subnet group."
  type        = list(string)
}

variable "enable_nat_gateway" {
  description = "Enable outbound internet access for private Node.js instances."
  type        = bool
  default     = true
}

variable "ami_id" {
  description = "Optional Ubuntu 22.04 AMI ID. When null, Terraform resolves Canonical's current Ubuntu 22.04 AMI through the public SSM parameter."
  type        = string
  default     = null
  nullable    = true
}

variable "key_name" {
  description = "Optional existing EC2 key pair. Leave null when administering instances through SSM Session Manager."
  type        = string
  default     = null
  nullable    = true
}

variable "admin_cidr_blocks" {
  description = "Trusted SSH CIDRs for the Nginx bastion/web host."
  type        = list(string)
  default     = []
}

variable "web_instance_type" {
  description = "Nginx EC2 instance type."
  type        = string
  default     = "t3.micro"
}

variable "app_instance_type" {
  description = "Node.js EC2 instance type."
  type        = string
  default     = "t3.micro"
}

variable "app_instance_count" {
  description = "Number of private Node.js application instances."
  type        = number
  default     = 1
}

variable "app_port" {
  description = "Node.js listener port."
  type        = number
  default     = 3000
}

variable "root_volume_size" {
  description = "Root EBS volume capacity, in GiB."
  type        = number
  default     = 20
}

variable "instance_profile_name" {
  description = "Optional existing instance profile for both EC2 tiers. When null, Terraform creates scoped profiles for SSM and RDS-secret access."
  type        = string
  default     = null
}

variable "app_repository_url" {
  description = "HTTPS URL of the ecom-platform Git repository cloned during instance bootstrap. The repository must be publicly readable, or the AMI must already contain the application."
  type        = string
}

variable "app_git_ref" {
  description = "Immutable Git tag or commit to deploy. Use a release tag in staging and production."
  type        = string
  default     = "main"
}

variable "domain_name" {
  description = "Optional DNS name for the Nginx virtual host. Leave null to serve the application by Elastic IP during initial setup."
  type        = string
  default     = null
  nullable    = true
}

variable "db_instance_class" {
  description = "RDS PostgreSQL instance class."
  type        = string
  default     = "db.t3.micro"
}

variable "db_engine_version" {
  description = "PostgreSQL engine version."
  type        = string
  default     = "16.4"
}

variable "db_allocated_storage" {
  description = "Initial RDS storage, in GiB."
  type        = number
  default     = 20
}

variable "db_name" {
  description = "Initial application database name."
  type        = string
  default     = "ecom"
}

variable "db_master_username" {
  description = "RDS master username. Its password is AWS-managed and retrieved by the API instance at boot."
  type        = string
  default     = "ecom_admin"
}

variable "db_backup_retention_days" {
  description = "Automated RDS backup retention."
  type        = number
  default     = 1
}

variable "common_tags" {
  description = "Additional tags shared by all resources."
  type        = map(string)
  default     = {}
}
