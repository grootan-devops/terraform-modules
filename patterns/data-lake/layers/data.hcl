locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//data"
}

inputs = {
  tables        = local.project.tables
  landing_days  = local.env.landing_days
  go_back_hours = local.env.go_back_hours
  protect_data  = local.env.protect
  alarms        = local.env.alarms
  alarm_email   = local.env.alarm_email
}
