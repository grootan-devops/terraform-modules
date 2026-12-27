locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//web"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    alarm_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    login = {
      user_pool_id   = "eu-west-1_AbCdEfGhI"
      user_pool_arn  = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_AbCdEfGhI"
      issuer_url     = "https://cognito-idp.eu-west-1.amazonaws.com/eu-west-1_AbCdEfGhI"
      sign_in_domain = "shop-dev-111122223333"
      client_ids     = { phone = "1a2b3c4d5e6f7g8h9i0j1k2l3m", website = "2a2b3c4d5e6f7g8h9i0j1k2l3m", admin = "3a2b3c4d5e6f7g8h9i0j1k2l3m" }
    }
    releases_bucket = { name = "shop-dev-releases-111122223333-eu-west-1-an", writer_policy_json = "{}" }
  }
}

dependency "api" {
  config_path = "${get_original_terragrunt_dir()}/../api"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    api_url = "https://api.dev-shop.example.com/graphql"
  }
}

inputs = {
  alarm_topic_arn       = dependency.network.outputs.alarm_topic_arn
  login                 = dependency.data.outputs.login
  releases_bucket       = dependency.data.outputs.releases_bucket
  api_url               = dependency.api.outputs.api_url
  domain_name           = local.env.domain_name
  admin                 = local.env.admin
  admin_release         = local.env.admin_release
  pipeline_role_arns    = local.env.pipeline_role_arns
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
