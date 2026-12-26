locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//watch"
}

inputs = {
  security_email       = local.project.security_email
  checked_services     = local.project.checked_services
  watch                = local.env.watch
  record_changes_every = local.env.record_changes_every
  history_days         = local.env.history_days
  alert_regions        = local.project.alert_regions
  main_region          = local.env.main_region
}
