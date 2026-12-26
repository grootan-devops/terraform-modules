locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  root    = dirname(find_in_parent_folders("root.hcl"))
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//database"
}

dependency "base" {
  config_path = "${get_original_terragrunt_dir()}/../base"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    subnet_ids         = { public = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], app = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"], database = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"] }
    security_group_ids = { database = "sg-0123456789abcdef3" }
    alarm_topic_arn    = "arn:aws:sns:${local.env.region}:${local.env.account_id}:alarms"
  }
}

dependency "data" {
  config_path = "${local.root}/envs/${local.env.environment}/data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    database_password_arn = "arn:aws:secretsmanager:${local.env.region}:${local.env.account_id}:secret:database-AbCdEf"
  }
}

dependency "first" {
  # Same account, two Regions: the second database joins the one of the first Region.
  enabled     = local.env.global_database == "second"
  config_path = "${local.root}/envs/${local.env.environment}/database"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    global_database = {
      global_id           = "shop-global"
      region              = local.project.home_region
      writer_host         = "shop-global.global-0123456789ab.global.rds.amazonaws.com"
      connect_policy_json = "{}"
    }
  }
}

inputs = {
  subnet_ids            = dependency.base.outputs.subnet_ids
  security_group_ids    = dependency.base.outputs.security_group_ids
  alarm_topic_arn       = dependency.base.outputs.alarm_topic_arn
  engine_version        = local.project.database_engine_version
  global_database       = local.env.global_database
  first_database        = local.env.global_database == "second" ? dependency.first.outputs.global_database : null
  password_secret_arn   = local.env.global_database == "second" ? null : dependency.data.outputs.database_password_arn
  database              = local.env.database
  backup_days           = local.env.backup_days
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
