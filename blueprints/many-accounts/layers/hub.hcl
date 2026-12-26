locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  root    = dirname(find_in_parent_folders("root.hcl"))
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//hub"
}

dependency "organization" {
  config_path = "${local.root}/envs/company/organization"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    organization = { id = "o-a1b2c3d4e5", arn = "arn:aws:organizations::${local.project.account_ids.company}:organization/o-a1b2c3d4e5" }
  }
}

# The company account names the network account as the planner of all addresses first.
dependencies {
  paths = ["${local.root}/envs/company/central"]
}

inputs = {
  organization          = dependency.organization.outputs.organization
  account_ids           = local.project.account_ids
  second_region         = local.project.second_region
  address_plan          = local.project.address_plan
  members_ready         = local.env.members_ready
  alarm_email           = local.env.alarm_email
  log_retention_in_days = local.env.log_retention_in_days
}
