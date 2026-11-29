output "web_instance_id" {
  description = "Nginx EC2 instance ID."
  value       = aws_instance.web.id
}

output "web_public_ip" {
  description = "Elastic public IP of the Nginx host."
  value       = aws_eip.web.public_ip
}

output "web_public_dns" {
  description = "AWS public DNS name for the Nginx host."
  value       = aws_instance.web.public_dns
}

output "web_private_ip" {
  description = "Private IP of the Nginx host, used as the Ansible bastion."
  value       = aws_instance.web.private_ip
}

output "app_instance_ids" {
  description = "Node.js EC2 instance IDs."
  value       = aws_instance.app[*].id
}

output "app_private_ips" {
  description = "Private Node.js IPs Ansible uses through the Nginx bastion."
  value       = aws_instance.app[*].private_ip
}

output "app_private_dns" {
  description = "Private Node.js DNS names."
  value       = aws_instance.app[*].private_dns
}

output "app_security_group_id" {
  description = "Security group ID allowed to connect to PostgreSQL."
  value       = aws_security_group.app.id
}
