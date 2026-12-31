locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  root    = dirname(find_in_parent_folders("root.hcl"))
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//watch"
}

dependency "organization" {
  config_path = "${local.root}/envs/company/organization"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    organization = { id = "o-a1b2c3d4e5", arn = "arn:aws:organizations::${local.project.account_ids.company}:organization/o-a1b2c3d4e5" }
  }
}

inputs = {
  organization       = dependency.organization.outputs.organization
  company_account_id = local.project.account_ids.company
  second_region      = local.project.second_region
  lake_sources       = local.project.lake_sources
  lake_ready         = local.env.lake_ready
  history_days       = local.env.history_days
}
