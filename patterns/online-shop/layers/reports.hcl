locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//reports"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    subnet_ids         = { public = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], app = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3", "subnet-0123456789abcdef6"], database = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"] }
    security_group_ids = { reports = "sg-0123456789abcdef9" }
    alarm_topic_arn    = "arn:aws:sns:eu-west-1:111122223333:alarms"
    alarm_key_arn      = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
}

dependency "access" {
  config_path = "${get_original_terragrunt_dir()}/../access"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    secret_arns = { finance = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:finance-AbCdEf" }
  }
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    key_arn      = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    files_bucket = { name = "files", arn = "arn:aws:s3:::files" }
    lake         = { name = "lake", arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" }
    tables = {
      products     = { name = "products", arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/products", stream_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/products/stream/2026-01-01T00:00:00.000", reader_policy_json = "{}", writer_policy_json = "{}" }
      stock        = { name = "stock", arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/stock", stream_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/stock/stream/2026-01-01T00:00:00.000", reader_policy_json = "{}", writer_policy_json = "{}" }
      best-sellers = { name = "best-sellers", arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/best-sellers", stream_arn = null, reader_policy_json = "{}", writer_policy_json = "{}" }
    }
    backup = { plan_id = "11111111-1111-4111-8111-111111111111", role_arn = "arn:aws:iam::111122223333:role/backup" }
  }
}

inputs = {
  subnet_ids            = dependency.network.outputs.subnet_ids
  security_group_ids    = dependency.network.outputs.security_group_ids
  alarm_topic_arn       = dependency.network.outputs.alarm_topic_arn
  alarm_key_arn         = dependency.network.outputs.alarm_key_arn
  secret_arns           = dependency.access.outputs.secret_arns
  data_key_arn          = dependency.data.outputs.key_arn
  files_bucket          = dependency.data.outputs.files_bucket
  lake                  = dependency.data.outputs.lake
  tables                = dependency.data.outputs.tables
  backup                = dependency.data.outputs.backup
  timezone              = local.project.timezone
  report_schedule       = local.project.report_schedule
  gold_queries          = local.project.gold_queries
  personal_columns      = local.project.personal_columns
  code_released         = local.env.code_released
  pipeline_role_arns    = local.env.pipeline_role_arns
  analyst_role_arns     = local.env.analyst_role_arns
  functions             = local.env.functions
  jobs                  = local.env.jobs
  max_scan_gb           = local.env.max_scan_gb
  finance               = local.env.finance
  tracing               = local.env.tracing
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
