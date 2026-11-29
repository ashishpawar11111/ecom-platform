include "root" {
  path = find_in_parent_folders()
}

terraform {
  source = "../.."

  extra_arguments "environment_variables" {
    commands           = get_terraform_commands_that_need_vars()
    required_var_files = ["${get_terragrunt_dir()}/../../environments/staging.tfvars"]
  }
}
