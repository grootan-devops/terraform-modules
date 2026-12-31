locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//tables"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    database_subnet_ids         = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"]
    database_security_group_ids = { items = "sg-0123456789abcdef6" }
    alarm_topic_arn             = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

inputs = {
  uses               = local.project.uses
  items_keys         = local.project.items_keys
  wide_tables        = local.project.wide_tables
  subnet_ids         = dependency.network.outputs.database_subnet_ids
  security_group_ids = dependency.network.outputs.database_security_group_ids
  alarm_topic_arn    = dependency.network.outputs.alarm_topic_arn
  items_cache        = local.env.items_cache
  backup_days        = local.env.backup_days
  protect_data       = local.env.protect
  alarms             = local.env.alarms
}
