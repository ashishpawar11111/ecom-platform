output "db_endpoint" {
  description = "Private PostgreSQL DNS endpoint Ansible and the Node.js tier use."
  value       = aws_db_instance.main.address
}

output "db_port" {
  description = "PostgreSQL TCP port."
  value       = aws_db_instance.main.port
}

output "db_name" {
  description = "Initial application database name."
  value       = aws_db_instance.main.db_name
}

output "db_master_username" {
  description = "RDS master username."
  value       = aws_db_instance.main.username
}

output "db_master_user_secret_arn" {
  description = "AWS-managed Secrets Manager ARN containing RDS master credentials."
  value       = aws_db_instance.main.master_user_secret[0].secret_arn
  sensitive   = true
}

output "db_security_group_id" {
  description = "Security group protecting PostgreSQL."
  value       = aws_security_group.db.id
}
