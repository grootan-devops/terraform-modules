locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//functions"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    subnet_ids         = { public = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], app = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"], database = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"] }
    security_group_ids = { functions = "sg-0123456789abcdef2" }
    alarm_topic_arn    = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "access" {
  config_path = "${get_original_terragrunt_dir()}/../access"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    secret_arns     = { payment = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:payment-AbCdEf", stock = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:stock-AbCdEf" }
    secrets_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    key_arn  = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    database = { id = "shop", arn = "arn:aws:rds:eu-west-1:111122223333:cluster:shop", host = "shop.proxy-0123456789ab.eu-west-1.rds.amazonaws.com", port = 5432, connect_policy_json = "{}" }
    tables = {
      products     = { name = "products", arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/products", stream_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/products/stream/2026-01-01T00:00:00.000", reader_policy_json = "{}", writer_policy_json = "{}" }
      stock        = { name = "stock", arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/stock", stream_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/stock/stream/2026-01-01T00:00:00.000", reader_policy_json = "{}", writer_policy_json = "{}" }
      best-sellers = { name = "best-sellers", arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/best-sellers", stream_arn = null, reader_policy_json = "{}", writer_policy_json = "{}" }
    }
    invoices_bucket = { name = "invoices", arn = "arn:aws:s3:::invoices", reader_policy_json = "{}", writer_policy_json = "{}" }
    invoice_queue   = { arn = "arn:aws:sqs:eu-west-1:111122223333:invoices", dead_letter_arn = "arn:aws:sqs:eu-west-1:111122223333:invoices-dlq" }
    events          = { arn = "arn:aws:events:eu-west-1:111122223333:event-busv2/shop/0123456789abcdef", publisher_policy_json = "{}" }
    mail            = { from = "Shop <orders@shop.example.com>", configuration_set = "shop", invoice_template = "shop-invoice", sender_policy_json = "{}" }
    customers       = { id = "eu-west-1_EXAMPLE", arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_EXAMPLE", issuer_url = "https://cognito-idp.eu-west-1.amazonaws.com/eu-west-1_EXAMPLE", client_id = "1example23456789", sign_in_domain = "shop.auth.eu-west-1.amazoncognito.com" }
    order_rights    = { id = "PSEXAMPLEabcdefg111111", ask_policy_json = "{}" }
  }
}

inputs = {
  subnet_ids            = dependency.network.outputs.subnet_ids
  security_group_ids    = dependency.network.outputs.security_group_ids
  alarm_topic_arn       = dependency.network.outputs.alarm_topic_arn
  secret_arns           = dependency.access.outputs.secret_arns
  secrets_key_arn       = dependency.access.outputs.secrets_key_arn
  data_key_arn          = dependency.data.outputs.key_arn
  database              = dependency.data.outputs.database
  tables                = dependency.data.outputs.tables
  invoices_bucket       = dependency.data.outputs.invoices_bucket
  invoice_queue         = dependency.data.outputs.invoice_queue
  events                = dependency.data.outputs.events
  mail                  = dependency.data.outputs.mail
  customers             = dependency.data.outputs.customers
  order_rights          = dependency.data.outputs.order_rights
  timezone              = local.project.timezone
  warehouse             = local.project.warehouse
  function_timeout      = local.project.function_timeout
  stock_schedule        = local.project.stock_schedule
  low_stock_below       = local.project.low_stock_below
  return_days           = local.project.return_days
  tax_schedule          = local.project.tax_schedule
  domain_name           = local.env.domain_name
  connect_warehouse     = local.env.connect_warehouse
  code_released         = local.env.code_released
  pipeline_role_arns    = local.env.pipeline_role_arns
  functions             = local.env.functions
  purchasing_email      = local.env.purchasing_email
  sample_stock          = local.env.sample_stock
  tax_export_image      = local.env.tax_export_image
  spot                  = local.env.spot
  tracing               = local.env.tracing
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
