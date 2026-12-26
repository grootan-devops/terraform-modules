locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  # Only a project with parts in two Regions names a second one in project.hcl.
  second_region = try(local.project.second_region, null)
}

# With deploy_role_arn in env.hcl Terragrunt takes this role first, also to read outputs of a folder in another account. So one login is
# enough for several accounts. Without it the login of the terminal or pipeline counts.
iam_role = try(local.env.deploy_role_arn, null) == null ? "" : local.env.deploy_role_arn

remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = {
    bucket       = local.env.state_bucket
    key          = "${local.project.application}/${path_relative_to_include()}/terraform.tfstate"
    region       = local.env.state_region
    encrypt      = true
    use_lockfile = true
  }
}

generate "providers" {
  path      = "providers.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "aws" {
      region              = "${local.env.region}"
      allowed_account_ids = ["${local.env.account_id}"]

      default_tags {
        tags = { Project = "${local.project.application}", Stack = "${path_relative_to_include()}" }
      }
    }

    provider "aws" {
      alias               = "us_east_1"
      region              = "us-east-1"
      allowed_account_ids = ["${local.env.account_id}"]

      default_tags {
        tags = { Project = "${local.project.application}", Stack = "${path_relative_to_include()}" }
      }
    }
  EOF
}

generate "second_provider" {
  path      = "second_provider.tf"
  if_exists = "overwrite_terragrunt"
  disable   = local.second_region == null
  contents  = <<-EOF
    provider "aws" {
      alias               = "second"
      region              = "${coalesce(local.second_region, local.env.region)}"
      allowed_account_ids = ["${local.env.account_id}"]

      default_tags {
        tags = { Project = "${local.project.application}", Stack = "${path_relative_to_include()}" }
      }
    }
  EOF
}

inputs = {
  application = local.project.application
  environment = local.env.environment
}
