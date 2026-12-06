# infra/terraform/envs/terragrunt.hcl — root config

remote_state {
  backend = "s3"
  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }
  config = {
    bucket         = "ecom-terraform-state-${get_aws_account_id()}"
    # Match the keys used by the existing Terraform environments: dev/terraform.tfstate, etc.
    key            = "${replace(path_relative_to_include(), "envs/", "")}/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "ecom-platform-tf-locks"
  }
}

