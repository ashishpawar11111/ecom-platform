module "vpc" {
  source = "./modules/vpc"

  env                = var.environment
  vpc_cidr           = var.vpc_cidr
  azs                = var.availability_zones
  enable_nat_gateway = var.enable_nat_gateway
  common_tags        = var.common_tags
}

module "compute" {
  source = "./modules/ec2"

  env                   = var.environment
  vpc_id                = module.vpc.vpc_id
  public_subnet_ids     = module.vpc.public_subnets
  private_subnet_ids    = module.vpc.private_subnets
  ami_id                = var.ami_id
  key_name              = var.key_name
  web_instance_type     = var.web_instance_type
  app_instance_type     = var.app_instance_type
  app_instance_count    = var.app_instance_count
  app_port              = var.app_port
  admin_cidr_blocks     = var.admin_cidr_blocks
  root_volume_size      = var.root_volume_size
  instance_profile_name = var.instance_profile_name
  app_repository_url    = var.app_repository_url
  app_git_ref           = var.app_git_ref
  domain_name           = var.domain_name
  aws_region            = var.aws_region
  db_endpoint           = module.rds.db_endpoint
  db_port               = module.rds.db_port
  db_name               = module.rds.db_name
  db_secret_arn         = module.rds.db_master_user_secret_arn
  common_tags           = var.common_tags
}

module "rds" {
  source = "./modules/rds"

  env                   = var.environment
  vpc_id                = module.vpc.vpc_id
  private_subnets       = module.vpc.private_subnets
  app_security_group_id = module.compute.app_security_group_id
  instance_class        = var.db_instance_class
  engine_version        = var.db_engine_version
  allocated_storage     = var.db_allocated_storage
  database_name         = var.db_name
  master_username       = var.db_master_username
  backup_retention_days = var.db_backup_retention_days
  common_tags           = var.common_tags
}
