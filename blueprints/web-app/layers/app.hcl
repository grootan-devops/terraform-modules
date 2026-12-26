locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//app"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    vpc_id                          = "vpc-0123456789abcdef0"
    public_subnet_ids               = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    app_subnet_ids                  = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"]
    load_balancer_security_group_id = "sg-0123456789abcdef0"
    app_security_group_id           = "sg-0123456789abcdef1"
    alarm_topic_arn                 = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "secrets" {
  config_path = "${get_original_terragrunt_dir()}/../secrets"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    app_settings_secret_arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:app-settings-AbCdEf"
    key_arn                 = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    database_endpoint            = "main.cluster-abcdefghijkl.eu-west-1.rds.amazonaws.com"
    database_port                = 5432
    database_connect_policy_json = "{}"
    uploads_bucket               = { name = "uploads", writer_policy_json = "{}" }
  }
}

inputs = {
  vpc_id                          = dependency.network.outputs.vpc_id
  public_subnet_ids               = dependency.network.outputs.public_subnet_ids
  app_subnet_ids                  = dependency.network.outputs.app_subnet_ids
  load_balancer_security_group_id = dependency.network.outputs.load_balancer_security_group_id
  app_security_group_id           = dependency.network.outputs.app_security_group_id
  alarm_topic_arn                 = dependency.network.outputs.alarm_topic_arn
  app_settings_secret_arn         = dependency.secrets.outputs.app_settings_secret_arn
  secrets_key_arn                 = dependency.secrets.outputs.key_arn
  uploads_bucket                  = dependency.data.outputs.uploads_bucket

  database = {
    endpoint            = dependency.data.outputs.database_endpoint
    port                = dependency.data.outputs.database_port
    connect_policy_json = dependency.data.outputs.database_connect_policy_json
  }

  app_port     = local.project.app_port
  health_path  = local.project.health_path
  architecture = local.project.architecture
  upload_paths = local.project.upload_paths

  domain_name           = local.env.domain_name
  hosted_zone           = local.env.hosted_zone
  image                 = local.env.image
  service               = local.env.service
  container_insights    = local.env.container_insights
  protect               = local.env.protect
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
}
