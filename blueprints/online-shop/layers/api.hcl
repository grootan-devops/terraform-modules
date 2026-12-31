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
    alarm_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    customers = { id = "eu-west-1_EXAMPLE", arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_EXAMPLE", issuer_url = "https://cognito-idp.eu-west-1.amazonaws.com/eu-west-1_EXAMPLE", client_id = "1example23456789", sign_in_domain = "shop.auth.eu-west-1.amazoncognito.com", supplier_scope = "https://suppliers.shop.example.com/write" }
  }
}

dependency "functions" {
  config_path = "${get_original_terragrunt_dir()}/../functions"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    order_status_arn = "arn:aws:lambda:eu-west-1:111122223333:function:order-status:live"
    payment_arn      = "arn:aws:lambda:eu-west-1:111122223333:function:payment:live"
    prices_queue_arn = "arn:aws:sqs:eu-west-1:111122223333:prices"
    key_arn          = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    live             = { arn = "arn:aws:appsync:eu-west-1:111122223333:apis/abcdefghijklmnopqrstuvwxyz", http_host = "abcdefghij.appsync-api.eu-west-1.amazonaws.com", realtime_host = "abcdefghij.appsync-realtime-api.eu-west-1.amazonaws.com", publish_policy_json = "{}" }
  }
}

inputs = {
  alarm_topic_arn       = dependency.network.outputs.alarm_topic_arn
  customers             = dependency.data.outputs.customers
  order_status_arn      = dependency.functions.outputs.order_status_arn
  payment_arn           = dependency.functions.outputs.payment_arn
  prices_queue_arn      = dependency.functions.outputs.prices_queue_arn
  prices_key_arn        = dependency.functions.outputs.key_arn
  live_arn              = dependency.functions.outputs.live.arn
  domain_name           = local.env.domain_name
  hosted_zone           = local.env.hosted_zone
  supplier_api_key_ids  = local.env.supplier_api_key_ids
  api_limits            = local.env.api_limits
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
