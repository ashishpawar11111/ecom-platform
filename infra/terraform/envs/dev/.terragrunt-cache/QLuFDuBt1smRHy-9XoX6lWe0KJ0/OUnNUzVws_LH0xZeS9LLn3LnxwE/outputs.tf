output "vpc_id" {
  description = "VPC ID."
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "Public subnet IDs hosting Nginx."
  value       = module.vpc.public_subnets
}

output "public_subnet_cidr_blocks" {
  description = "Calculated CIDR blocks of public subnets."
  value       = module.vpc.public_subnet_cidr_blocks
}

output "private_subnet_ids" {
  description = "Private subnet IDs hosting Node.js and RDS."
  value       = module.vpc.private_subnets
}

output "private_subnet_cidr_blocks" {
  description = "Calculated CIDR blocks of private subnets."
  value       = module.vpc.private_subnet_cidr_blocks
}

output "nginx_instance_id" {
  description = "Nginx web host instance ID."
  value       = module.compute.web_instance_id
}

output "nginx_public_ip" {
  description = "Public IP Ansible uses to configure Nginx."
  value       = module.compute.web_public_ip
}

output "nginx_public_dns" {
  description = "Public DNS name of the Nginx web host."
  value       = module.compute.web_public_dns
}

output "nginx_private_ip" {
  description = "Private Nginx IP for Ansible ProxyJump."
  value       = module.compute.web_private_ip
}

output "admin_cidr_blocks" {
  description = "Trusted CIDRs allowed to SSH to the web instance. An empty value means SSH is disabled and access is through SSM Session Manager."
  value       = var.admin_cidr_blocks
}

output "app_instance_ids" {
  description = "Node.js app-server instance IDs."
  value       = module.compute.app_instance_ids
}

output "app_private_ips" {
  description = "Private Node.js app-server IPs Ansible configures through Nginx."
  value       = module.compute.app_private_ips
}

output "app_private_dns" {
  description = "Private DNS records for Node.js app servers."
  value       = module.compute.app_private_dns
}

output "db_endpoint" {
  description = "Private PostgreSQL DNS endpoint."
  value       = module.rds.db_endpoint
}

output "db_port" {
  description = "PostgreSQL port."
  value       = module.rds.db_port
}

output "db_name" {
  description = "Application PostgreSQL database name."
  value       = module.rds.db_name
}

output "db_master_username" {
  description = "PostgreSQL master username."
  value       = module.rds.db_master_username
}

output "db_master_user_secret_arn" {
  description = "AWS-managed RDS credentials secret ARN."
  value       = module.rds.db_master_user_secret_arn
  sensitive   = true
}
