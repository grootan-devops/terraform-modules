locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//data"
}

inputs = {
  table        = local.env.table
  self_sign_up = local.project.self_sign_up
  protect_data = local.env.protect
  alarms       = local.env.alarms
  alarm_email  = local.env.alarm_email
}
