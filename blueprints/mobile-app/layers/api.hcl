locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//api"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    subnet_ids                  = ["subnet-0123456789abcdef1", "subnet-0123456789abcdef2"]
    functions_security_group_id = "sg-0123456789abcdef2"
    alarm_topic_arn             = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    database = { host = "abcdefghijklmnopqrstuvwxyz.dsql-fnh4.eu-west-1.on.aws", connect_policy_json = "{}", admin_connect_policy_json = "{}" }
    login = {
      user_pool_id   = "eu-west-1_AbCdEfGhI"
      user_pool_arn  = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_AbCdEfGhI"
      issuer_url     = "https://cognito-idp.eu-west-1.amazonaws.com/eu-west-1_AbCdEfGhI"
      sign_in_domain = "shop-dev-111122223333"
      client_ids     = { phone = "1a2b3c4d5e6f7g8h9i0j1k2l3m", website = "2a2b3c4d5e6f7g8h9i0j1k2l3m", admin = "3a2b3c4d5e6f7g8h9i0j1k2l3m" }
    }
  }
}

inputs = {
  subnet_ids                  = dependency.network.outputs.subnet_ids
  functions_security_group_id = dependency.network.outputs.functions_security_group_id
  alarm_topic_arn             = dependency.network.outputs.alarm_topic_arn
  database                    = dependency.data.outputs.database
  login                       = dependency.data.outputs.login
  domain_name                 = local.env.domain_name
  hosted_zone                 = local.env.hosted_zone
  function                    = local.env.function
  pipeline_role_arns          = local.env.pipeline_role_arns
  tracing                     = local.env.tracing
  alarms                      = local.env.alarms
  log_retention_in_days       = local.env.log_retention_in_days
  protect                     = local.env.protect
}
