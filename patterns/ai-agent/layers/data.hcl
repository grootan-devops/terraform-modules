locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//data"
}

inputs = {
  read_documents_every  = local.env.read_documents_every
  protect_data          = local.env.protect
  tracing               = local.env.tracing
  alarms                = local.env.alarms
  alarm_email           = local.env.alarm_email
  log_retention_in_days = local.env.log_retention_in_days
}
