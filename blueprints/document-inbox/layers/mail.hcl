locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//mail"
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
    mails_bucket    = { arn = "arn:aws:s3:::mails", reader_policy_json = "{}" }
    logs_bucket_arn = "arn:aws:s3:::logs"
    key_arn         = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
}

inputs = {
  domain_name           = local.env.domain_name
  hosted_zone           = local.env.hosted_zone
  mailboxes             = local.project.mailboxes
  receive_mail          = local.env.receive_mail
  mails_bucket_arn      = dependency.data.outputs.mails_bucket.arn
  logs_bucket_arn       = dependency.data.outputs.logs_bucket_arn
  data_key_arn          = dependency.data.outputs.key_arn
  alarm_topic_arn       = dependency.network.outputs.alarm_topic_arn
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
