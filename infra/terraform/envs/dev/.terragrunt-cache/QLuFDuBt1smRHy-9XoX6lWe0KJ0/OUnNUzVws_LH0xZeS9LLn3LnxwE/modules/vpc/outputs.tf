output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.main.id
}

output "public_subnets" {
  description = "IDs of public subnets"
  value       = [for s in aws_subnet.public : s.id]
}

output "public_subnet_cidr_blocks" {
  description = "CIDR blocks of public subnets, ordered by availability zone."
  value       = [for s in aws_subnet.public : s.cidr_block]
}

output "private_subnets" {
  description = "IDs of private subnets"
  value       = [for s in aws_subnet.private : s.id]
}

output "private_subnet_cidr_blocks" {
  description = "CIDR blocks of private subnets, ordered by availability zone."
  value       = [for s in aws_subnet.private : s.cidr_block]
}

output "internet_gateway_id" {
  description = "Internet gateway ID, useful for network troubleshooting."
  value       = aws_internet_gateway.igw.id
}
