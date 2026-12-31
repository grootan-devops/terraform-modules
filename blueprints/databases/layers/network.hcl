locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//network"
}

inputs = {
  uses                  = local.project.uses
  private_endpoints     = local.project.private_endpoints
  cidr_block            = local.env.network.cidr_block
  zones                 = local.env.network.zones
  endpoint_zones        = local.env.network.endpoint_zones
  alarm_email           = local.env.alarm_email
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
