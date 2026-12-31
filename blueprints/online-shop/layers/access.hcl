locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//access"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    vpc_id                 = "vpc-0123456789abcdef0"
    app_subnet_ids_by_zone = { eu-west-1a = "subnet-0123456789abcdef2", eu-west-1b = "subnet-0123456789abcdef3" }
    route_table_ids        = { public = "rtb-0123456789abcdef0", app = "rtb-0123456789abcdef1", database = "rtb-0123456789abcdef2" }
    alarm_topic_arn        = "arn:aws:sns:eu-west-1:111122223333:alarms"
    security_group_ids = {
      team = "sg-0123456789abcdef4"
    }
  }
}

inputs = {
  vpc_id                 = dependency.network.outputs.vpc_id
  app_subnet_ids_by_zone = dependency.network.outputs.app_subnet_ids_by_zone
  route_table_ids        = dependency.network.outputs.route_table_ids
  security_group_ids     = dependency.network.outputs.security_group_ids
  alarm_topic_arn        = dependency.network.outputs.alarm_topic_arn
  domain_name            = local.env.domain_name
  hosted_zone            = local.env.hosted_zone
  cidr_block             = local.env.network.cidr_block
  warehouse              = local.project.warehouse
  connect_warehouse      = local.env.connect_warehouse
  team_vpn               = local.env.team_vpn
  endpoint_zones         = local.env.network.endpoint_zones
  team_cidr_block        = local.project.team_cidr_block
  team_groups            = local.project.team_groups
  company_login          = local.project.company_login
  alarms                 = local.env.alarms
  log_retention_in_days  = local.env.log_retention_in_days
  protect                = local.env.protect
}
