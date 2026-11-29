provider "aws" {
  region = var.aws_region

  default_tags {
    tags = merge(var.common_tags, {
      Project     = "ecom-platform"
      ManagedBy   = "terraform"
      Environment = var.environment
    })
  }
}
