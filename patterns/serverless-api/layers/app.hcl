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
    table           = { name = "main", writer_policy_json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
    login           = { issuer_url = "https://cognito-idp.eu-west-1.amazonaws.com/eu-west-1_AbCdEfGhI", client_id = "1a2b3c4d5e6f7g8h9i0j1k2l3m", user_pool_id = "eu-west-1_AbCdEfGhI" }
    alarm_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

inputs = {
  table                 = dependency.data.outputs.table
  login                 = dependency.data.outputs.login
  alarm_topic_arn       = dependency.data.outputs.alarm_topic_arn
  hosted_zone           = local.env.hosted_zone
  domain_name           = local.env.domain_name
  function              = local.env.function
  throttling            = local.env.throttling
  website_origins       = local.env.website_origins
  pipeline_role_arns    = local.env.pipeline_role_arns
  tracing               = local.env.tracing
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
