locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//organization"
}

inputs = {
  account_emails = local.project.account_emails
  regions        = [local.project.home_region, local.project.second_region]
  people_ready   = local.env.people_ready

  backup_services = local.env.backup_services
}
