# infra/terraform/modules/rds/main.tf

resource "aws_db_subnet_group" "main" {
  name       = "${var.env}-ecom-db"
  subnet_ids = var.private_subnets

  tags = merge(var.common_tags, { Name = "${var.env}-db-subnet-group" })
}

resource "aws_db_parameter_group" "postgres" {
  family = "postgres16"
  name   = "${var.env}-ecom-pg-params"

  parameter {
    name  = "log_connections"
    value = "1"
  }

  parameter {
    name  = "log_disconnections"
    value = "1"
  }

  parameter {
    name  = "log_min_duration_statement"
    value = "250" # log queries > 250ms
  }
}

resource "aws_db_instance" "main" {
  identifier     = "${var.env}-ecom-db"
  engine         = "postgres"
  engine_version = var.engine_version
  instance_class = var.instance_class

  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.allocated_storage * 2
  storage_encrypted     = true

  db_name  = var.database_name
  username = var.master_username

  manage_master_user_password = true

  multi_az               = var.env == "prod" ? true : false
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]
  parameter_group_name   = aws_db_parameter_group.postgres.name

  backup_retention_period   = var.backup_retention_days
  deletion_protection       = var.env == "prod"
  skip_final_snapshot       = var.env != "prod"
  final_snapshot_identifier = var.env == "prod" ? "${var.env}-ecom-db-final" : null
  publicly_accessible       = false

  tags = merge(var.common_tags, { Name = "${var.env}-ecom-db" })
}

resource "aws_security_group" "db" {
  name_prefix = "${var.env}-ecom-db-"
  description = "PostgreSQL access from the Node.js application tier"
  vpc_id      = var.vpc_id

  ingress {
    description     = "PostgreSQL from Node.js"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [var.app_security_group_id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.common_tags, { Name = "${var.env}-ecom-db-sg", Tier = "db" })
}
