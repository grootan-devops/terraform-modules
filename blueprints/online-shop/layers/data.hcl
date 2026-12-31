locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//data"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    subnet_ids             = { public = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], app = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"], database = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"] }
    app_subnet_ids_by_zone = { eu-west-1a = "subnet-0123456789abcdef2", eu-west-1b = "subnet-0123456789abcdef3" }
    security_group_ids     = { database = "sg-0123456789abcdef6", database_proxy = "sg-0123456789abcdef5", cache = "sg-0123456789abcdef7", files = "sg-0123456789abcdef8" }
    alarm_topic_arn        = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "access" {
  config_path = "${get_original_terragrunt_dir()}/../access"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    secret_arns = { database = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:database-AbCdEf" }
  }
}

inputs = {
  subnet_ids                   = dependency.network.outputs.subnet_ids
  app_subnet_ids_by_zone       = dependency.network.outputs.app_subnet_ids_by_zone
  security_group_ids           = dependency.network.outputs.security_group_ids
  alarm_topic_arn              = dependency.network.outputs.alarm_topic_arn
  database_password_secret_arn = dependency.access.outputs.secret_arns["database"]
  timezone                     = local.project.timezone
  tables                       = local.project.tables
  self_sign_up                 = local.project.self_sign_up
  suppliers                    = local.project.suppliers
  database_engine_version      = local.project.database_engine_version
  function_timeout             = local.project.function_timeout
  domain_name                  = local.env.domain_name
  hosted_zone                  = local.env.hosted_zone
  mail_ready                   = local.env.mail_ready
  database                     = local.env.database
  cache                        = local.env.cache
  table_limits                 = local.env.table_limits
  go_back_hours                = local.env.go_back_hours
  landing_days                 = local.env.landing_days
  old_file_versions_days       = local.env.old_file_versions_days
  backup_days                  = local.env.backup_days
  test_restores                = local.env.test_restores
  alarms                       = local.env.alarms
  log_retention_in_days        = local.env.log_retention_in_days
  protect                      = local.env.protect
}
