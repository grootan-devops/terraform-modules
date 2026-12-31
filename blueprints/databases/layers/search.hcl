locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//search"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    database_subnet_ids_by_zone = { eu-west-1a = "subnet-0123456789abcdef4", eu-west-1b = "subnet-0123456789abcdef5", eu-west-1c = "subnet-0123456789abcdef6" }
    database_security_group_ids = { search = "sg-0123456789abcdef7" }
    alarm_topic_arn             = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

inputs = {
  uses                  = local.project.uses
  subnet_ids_by_zone    = dependency.network.outputs.database_subnet_ids_by_zone
  security_group_ids    = dependency.network.outputs.database_security_group_ids
  alarm_topic_arn       = dependency.network.outputs.alarm_topic_arn
  admin_arns            = local.env.search_admin_arns
  search                = local.env.search
  log_retention_in_days = local.env.log_retention_in_days
  protect_data          = local.env.protect
  alarms                = local.env.alarms
}
