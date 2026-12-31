locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//secrets"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    alarm_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

inputs = {
  uses                    = local.project.uses
  alarm_topic_arn         = dependency.network.outputs.alarm_topic_arn
  recovery_window_in_days = local.env.protect ? 30 : 7
}
