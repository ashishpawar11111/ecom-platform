variable "env" {
  description = "Environment name."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID where the compute tiers are deployed."
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnet IDs for the Nginx web tier."
  type        = list(string)

  validation {
    condition     = length(var.public_subnet_ids) > 0
    error_message = "At least one public subnet ID is required."
  }
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for Node.js application instances."
  type        = list(string)

  validation {
    condition     = length(var.private_subnet_ids) > 0
    error_message = "At least one private subnet ID is required."
  }
}

variable "ami_id" {
  description = "Optional Ubuntu AMI ID for the Nginx and Node.js hosts."
  type        = string
  default     = null
  nullable    = true

  validation {
    condition     = var.ami_id == null || can(regex("^ami-[0-9a-f]+$", var.ami_id))
    error_message = "ami_id must be null or an AMI ID such as ami-0123456789abcdef0."
  }
}

variable "key_name" {
  description = "Optional existing EC2 key pair name."
  type        = string
  default     = null
  nullable    = true
}

variable "web_instance_type" {
  description = "EC2 instance type for Nginx."
  type        = string
  default     = "t3.micro"
}

variable "app_instance_type" {
  description = "EC2 instance type for Node.js application servers."
  type        = string
  default     = "t3.micro"
}

variable "app_instance_count" {
  description = "Number of Node.js application servers."
  type        = number
  default     = 1

  validation {
    condition     = var.app_instance_count >= 1 && var.app_instance_count <= 10
    error_message = "app_instance_count must be between 1 and 10."
  }
}

variable "app_port" {
  description = "TCP port on which Node.js listens."
  type        = number
  default     = 3000

  validation {
    condition     = var.app_port >= 1 && var.app_port <= 65535
    error_message = "app_port must be a valid TCP port."
  }
}

variable "admin_cidr_blocks" {
  description = "Trusted CIDRs permitted to SSH to the Nginx host. Empty disables SSH ingress."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for cidr in var.admin_cidr_blocks : can(cidrhost(cidr, 0))])
    error_message = "Every admin_cidr_blocks entry must be a valid CIDR."
  }
}

variable "root_volume_size" {
  description = "Encrypted root EBS volume size in GiB."
  type        = number
  default     = 20
}

variable "instance_profile_name" {
  description = "Optional pre-created IAM instance profile name."
  type        = string
  default     = null
}

variable "app_repository_url" {
  description = "HTTPS URL of the ecom-platform Git repository used by cloud-init."
  type        = string
  default     = "https://github.com/ashishpawar11111/ecom-platform.git"
}

variable "app_git_ref" {
  description = "Git branch, tag, or commit checked out by cloud-init."
  type        = string
}

variable "domain_name" {
  description = "Optional domain configured in Nginx."
  type        = string
  default     = null
  nullable    = true
}

variable "aws_region" {
  description = "AWS region used by the bootstrap script when retrieving the RDS secret."
  type        = string
}

variable "db_endpoint" {
  description = "RDS PostgreSQL hostname supplied to the API bootstrap script."
  type        = string
}

variable "db_port" {
  description = "RDS PostgreSQL port supplied to the API bootstrap script."
  type        = number
}

variable "db_name" {
  description = "Application database name supplied to the API bootstrap script."
  type        = string
}

variable "db_secret_arn" {
  description = "ARN of the RDS-managed secret the API uses at boot."
  type        = string
  sensitive   = true
}

variable "common_tags" {
  description = "Tags applied to compute resources."
  type        = map(string)
  default     = {}
}
