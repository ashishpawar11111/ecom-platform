terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Values are deliberately supplied by -backend-config. This prevents an
  # accidental local backend if an environment has not been initialized.
  /*backend "s3" {}*/
}
