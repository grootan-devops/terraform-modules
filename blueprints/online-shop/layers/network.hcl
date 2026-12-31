locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//network"
}

inputs = {
  app_port              = local.project.app_port
  label_port            = local.project.label_port
  warehouse             = local.project.warehouse
  connect_warehouse     = local.env.connect_warehouse
  cidr_block            = local.env.network.cidr_block
  zones                 = local.env.network.zones
  nat_mode              = local.env.network.nat_mode
  endpoint_zones        = local.env.network.endpoint_zones
  private_endpoints     = local.env.network.private_endpoints
  alarm_email           = local.env.alarm_email
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
