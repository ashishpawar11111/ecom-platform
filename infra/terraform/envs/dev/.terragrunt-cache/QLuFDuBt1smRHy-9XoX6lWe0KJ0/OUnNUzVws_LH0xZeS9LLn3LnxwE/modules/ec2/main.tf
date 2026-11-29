data "aws_ssm_parameter" "ubuntu_2204_ami" {
  name = "/aws/service/canonical/ubuntu/server/jammy/stable/current/amd64/hvm/ebs-gp2/ami-id"
}

data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "app_read_rds_secret" {
  statement {
    sid       = "ReadOnlyApplicationDatabaseSecret"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [var.db_secret_arn]
  }
}

locals {
  image_id             = coalesce(var.ami_id, data.aws_ssm_parameter.ubuntu_2204_ami.value)
  web_profile_name     = var.instance_profile_name != null ? var.instance_profile_name : aws_iam_instance_profile.web[0].name
  app_profile_name     = var.instance_profile_name != null ? var.instance_profile_name : aws_iam_instance_profile.app[0].name
  nginx_server_name    = coalesce(var.domain_name, "_")
  api_upstream_servers = join("\n", [for instance in aws_instance.app : "    server ${instance.private_ip}:${var.app_port} max_fails=3 fail_timeout=10s;"])
}

resource "aws_iam_role" "web" {
  count              = var.instance_profile_name == null ? 1 : 0
  name_prefix        = "${var.env}-ecom-web-"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
  tags               = merge(var.common_tags, { Name = "${var.env}-ecom-web-role" })
}

resource "aws_iam_role" "app" {
  count              = var.instance_profile_name == null ? 1 : 0
  name_prefix        = "${var.env}-ecom-app-"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
  tags               = merge(var.common_tags, { Name = "${var.env}-ecom-app-role" })
}

resource "aws_iam_role_policy_attachment" "web_ssm" {
  count      = var.instance_profile_name == null ? 1 : 0
  role       = aws_iam_role.web[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "app_ssm" {
  count      = var.instance_profile_name == null ? 1 : 0
  role       = aws_iam_role.app[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "app_read_rds_secret" {
  count  = var.instance_profile_name == null ? 1 : 0
  name   = "read-rds-secret"
  role   = aws_iam_role.app[0].id
  policy = data.aws_iam_policy_document.app_read_rds_secret.json
}

resource "aws_iam_instance_profile" "web" {
  count       = var.instance_profile_name == null ? 1 : 0
  name_prefix = "${var.env}-ecom-web-"
  role        = aws_iam_role.web[0].name
}

resource "aws_iam_instance_profile" "app" {
  count       = var.instance_profile_name == null ? 1 : 0
  name_prefix = "${var.env}-ecom-app-"
  role        = aws_iam_role.app[0].name
}

resource "aws_security_group" "web" {
  name_prefix = "${var.env}-ecom-web-"
  description = "Public ingress for the Nginx web tier"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  dynamic "ingress" {
    for_each = length(var.admin_cidr_blocks) > 0 ? [1] : []
    content {
      description = "SSH administration"
      from_port   = 22
      to_port     = 22
      protocol    = "tcp"
      cidr_blocks = var.admin_cidr_blocks
    }
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.common_tags, { Name = "${var.env}-ecom-web-sg", Tier = "web" })
}

resource "aws_security_group" "app" {
  name_prefix = "${var.env}-ecom-app-"
  description = "Node.js application tier ingress from Nginx only"
  vpc_id      = var.vpc_id

  ingress {
    description     = "Node.js from Nginx"
    from_port       = var.app_port
    to_port         = var.app_port
    protocol        = "tcp"
    security_groups = [aws_security_group.web.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.common_tags, { Name = "${var.env}-ecom-app-sg", Tier = "app" })
}

resource "aws_instance" "app" {
  count                       = var.app_instance_count
  ami                         = local.image_id
  instance_type               = var.app_instance_type
  subnet_id                   = var.private_subnet_ids[count.index % length(var.private_subnet_ids)]
  vpc_security_group_ids      = [aws_security_group.app.id]
  associate_public_ip_address = false
  key_name                    = var.key_name
  iam_instance_profile        = local.app_profile_name
  user_data_replace_on_change = true

  user_data = templatefile("${path.module}/templates/app-user-data.sh.tftpl", {
    app_repository_url = var.app_repository_url
    app_git_ref        = var.app_git_ref
    aws_region         = var.aws_region
    db_endpoint        = var.db_endpoint
    db_port            = var.db_port
    db_name            = var.db_name
    db_secret_arn      = var.db_secret_arn
  })

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    encrypted             = true
    volume_size           = var.root_volume_size
    delete_on_termination = true
  }

  depends_on = [
    aws_iam_role_policy_attachment.app_ssm,
    aws_iam_role_policy.app_read_rds_secret,
  ]

  tags = merge(var.common_tags, {
    Name = "${var.env}-ecom-node-${count.index + 1}"
    Tier = "app"
    Role = "nodejs"
  })
}

resource "aws_instance" "web" {
  ami                         = local.image_id
  instance_type               = var.web_instance_type
  subnet_id                   = var.public_subnet_ids[0]
  vpc_security_group_ids      = [aws_security_group.web.id]
  key_name                    = var.key_name
  iam_instance_profile        = local.web_profile_name
  user_data_replace_on_change = true

  user_data = templatefile("${path.module}/templates/web-user-data.sh.tftpl", {
    app_repository_url   = var.app_repository_url
    app_git_ref          = var.app_git_ref
    app_port             = var.app_port
    nginx_server_name    = local.nginx_server_name
    api_upstream_servers = local.api_upstream_servers
  })

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    encrypted             = true
    volume_size           = var.root_volume_size
    delete_on_termination = true
  }

  depends_on = [aws_iam_role_policy_attachment.web_ssm]

  tags = merge(var.common_tags, { Name = "${var.env}-ecom-nginx-1", Tier = "web", Role = "nginx" })
}

resource "aws_eip" "web" {
  domain   = "vpc"
  instance = aws_instance.web.id

  tags = merge(var.common_tags, { Name = "${var.env}-ecom-web-eip" })
}
