locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//search"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    vpc_id             = "vpc-0123456789abcdef0"
    subnet_ids         = { public = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], app = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"], database = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"] }
    security_group_ids = { app = "sg-0123456789abcdef1" }
    alarm_topic_arn    = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    tables = {
      products     = { name = "products", arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/products", stream_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/products/stream/2026-01-01T00:00:00.000", reader_policy_json = "{}", writer_policy_json = "{}" }
      stock        = { name = "stock", arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/stock", stream_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/stock/stream/2026-01-01T00:00:00.000", reader_policy_json = "{}", writer_policy_json = "{}" }
      best-sellers = { name = "best-sellers", arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/best-sellers", stream_arn = null, reader_policy_json = "{}", writer_policy_json = "{}" }
    }
    files_bucket = { name = "files", arn = "arn:aws:s3:::files" }
  }
}

inputs = {
  vpc_id                = dependency.network.outputs.vpc_id
  subnet_ids            = dependency.network.outputs.subnet_ids
  security_group_ids    = dependency.network.outputs.security_group_ids
  alarm_topic_arn       = dependency.network.outputs.alarm_topic_arn
  data_key_arn          = dependency.data.outputs.key_arn
  tables                = dependency.data.outputs.tables
  files_bucket          = dependency.data.outputs.files_bucket
  embedding_model       = local.project.embedding_model
  endpoint_zones        = local.env.network.endpoint_zones
  search                = local.env.search
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
