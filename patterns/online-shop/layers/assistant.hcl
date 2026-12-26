locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//assistant"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    alarm_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "functions" {
  config_path = "${get_original_terragrunt_dir()}/../functions"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    order_status_arn = "arn:aws:lambda:eu-west-1:111122223333:function:order-status:live"
  }
}

inputs = {
  alarm_topic_arn        = dependency.network.outputs.alarm_topic_arn
  order_status_arn       = dependency.functions.outputs.order_status_arn
  system_prompt          = local.project.system_prompt
  model                  = local.env.model
  assistant_limits       = local.env.assistant_limits
  old_file_versions_days = local.env.old_file_versions_days
  tracing                = local.env.tracing
  alarms                 = local.env.alarms
  log_retention_in_days  = local.env.log_retention_in_days
  protect                = local.env.protect
}
