aws_region         = "us-east-1"
environment        = "dev"
vpc_cidr           = "10.1.0.0/16"
availability_zones = ["us-east-1a", "us-east-1b"]
enable_nat_gateway = true

# Leave ami_id null to use Canonical's current Ubuntu 22.04 AMI. Prefer SSM
# Session Manager over an SSH key pair.
ami_id   = null
key_name = null
# SSH is disabled by default; use SSM Session Manager. Add your trusted public
# CIDR only when SSH access is explicitly required.
admin_cidr_blocks = []

# Replace with the URL of the repository that contains this application.
app_repository_url = "https://github.com/ashishpawar11111/ecom-platform.git"
app_git_ref        = "d8cd926c953800ab8cd6a54fe4fc27a0dfbdcbb3"
domain_name        = null

web_instance_type  = "t3.micro"
app_instance_type  = "t3.micro"
app_instance_count = 1
app_port           = 3000

db_instance_class        = "db.t3.micro"
db_engine_version        = "16.16"
db_allocated_storage     = 20
db_backup_retention_days = 1

common_tags = {
  CostCenter = "engineering"
}
