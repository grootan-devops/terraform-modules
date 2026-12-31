locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//app"
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    knowledge       = { id = "ABCDEFGHIJ", arn = "arn:aws:bedrock:eu-central-1:111122223333:knowledge-base/ABCDEFGHIJ" }
    alarm_topic_arn = "arn:aws:sns:eu-central-1:111122223333:alarms"
  }
}

inputs = {
  knowledge             = dependency.data.outputs.knowledge
  alarm_topic_arn       = dependency.data.outputs.alarm_topic_arn
  system_prompt         = local.project.system_prompt
  tools                 = local.project.tools
  model                 = local.env.model
  memory_days           = local.env.memory_days
  limits                = local.env.limits
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
