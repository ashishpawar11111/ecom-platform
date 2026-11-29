aws_region         = "us-east-1"
environment        = "prod"
vpc_cidr           = "10.0.0.0/16"
availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"]
enable_nat_gateway = true

# Leave ami_id null to use Canonical's current Ubuntu 22.04 AMI. Prefer SSM
# Session Manager over an SSH key pair.
ami_id   = null
key_name = null
# SSH is disabled by default; use SSM Session Manager. Add your trusted public
# CIDR only when SSH access is explicitly required.
admin_cidr_blocks = []

# Replace with your production repository URL and an immutable release tag.
app_repository_url = "https://github.com/ashishpawar11111/ecom-platform.git"
app_git_ref        = "main"
domain_name        = null

web_instance_type  = "t3.medium"
app_instance_type  = "t3.medium"
app_instance_count = 3
app_port           = 3000

db_instance_class        = "db.r6g.large"
db_engine_version        = "16.4"
db_allocated_storage     = 100
db_backup_retention_days = 14

common_tags = {
  CostCenter = "platform"
}
