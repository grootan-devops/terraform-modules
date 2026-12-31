locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  root    = dirname(find_in_parent_folders("root.hcl"))
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//office"
}

dependency "hub" {
  config_path = "${local.root}/envs/network/hub"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    pool_ids = { home-shared = "ipam-pool-0123456789abcdef0", home-dev = "ipam-pool-0123456789abcdef1", home-prod = "ipam-pool-0123456789abcdef2", second-prod = "ipam-pool-0123456789abcdef3" }
  }
}

dependency "base" {
  config_path = "${get_original_terragrunt_dir()}/../base"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    vpc = {
      id              = "vpc-0123456789abcdef0"
      cidr_blocks     = [local.env.network.cidr_block]
      route_table_ids = { public = "rtb-0123456789abcdef0", app = "rtb-0123456789abcdef1", database = "rtb-0123456789abcdef2", hub = "rtb-0123456789abcdef3" }
    }
    security_group_ids = { app = "sg-0123456789abcdef2", database = "sg-0123456789abcdef3" }
    alarm_topic_arn    = "arn:aws:sns:${local.env.region}:${local.env.account_id}:alarms"
  }
}

inputs = {
  pool_id                = dependency.hub.outputs.pool_ids[local.env.address_pool]
  shop_vpc               = dependency.base.outputs.vpc
  shop_app_group_id      = dependency.base.outputs.security_group_ids["app"]
  shop_database_group_id = dependency.base.outputs.security_group_ids["database"]
  alarm_topic_arn        = dependency.base.outputs.alarm_topic_arn
  network                = local.env.office_network
  office_server_type     = local.env.office_server_type
  office_port            = local.project.office_port
  alarms                 = local.env.alarms
  log_retention_in_days  = local.env.log_retention_in_days
  protect                = local.env.protect
}
