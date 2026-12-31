locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//platform"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    vpc_id             = "vpc-0123456789abcdef0"
    subnet_ids         = { public = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], app = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"], database = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"] }
    security_group_ids = { load_balancer = "sg-0123456789abcdef0", app = "sg-0123456789abcdef1", team = "sg-0123456789abcdef4" }
    alarm_topic_arn    = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "dns" {
  config_path = "${get_original_terragrunt_dir()}/../dns"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    internal_zone = { id = "Z0123456789ABCDEFGHI2", name = "internal.${local.env.domain_name}" }
  }
}

dependency "access" {
  config_path = "${get_original_terragrunt_dir()}/../access"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    secret_arns     = { app = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:app-AbCdEf" }
    secrets_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    database = { id = "shop", arn = "arn:aws:rds:eu-west-1:111122223333:cluster:shop", host = "shop.proxy-0123456789ab.eu-west-1.rds.amazonaws.com", port = 5432, connect_policy_json = "{}" }
    cache    = { name = "shop", host = "shop-0123ab.serverless.euw1.cache.amazonaws.com", port = 6379, user = "shop-shop", connect_policy_json = "{}" }
    tables = {
      products     = { name = "products", arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/products", stream_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/products/stream/2026-01-01T00:00:00.000", reader_policy_json = "{}", writer_policy_json = "{}" }
      stock        = { name = "stock", arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/stock", stream_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/stock/stream/2026-01-01T00:00:00.000", reader_policy_json = "{}", writer_policy_json = "{}" }
      best-sellers = { name = "best-sellers", arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/best-sellers", stream_arn = null, reader_policy_json = "{}", writer_policy_json = "{}" }
    }
    invoices_bucket = { name = "invoices", arn = "arn:aws:s3:::invoices", reader_policy_json = "{}", writer_policy_json = "{}" }
    labels          = { id = "fs-0123456789abcdef0", arn = "arn:aws:elasticfilesystem:eu-west-1:111122223333:file-system/fs-0123456789abcdef0", access_point_id = "fsap-0123456789abcdef0" }
    clicks          = { name = "clicks", arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/clicks", producer_policy_json = "{}" }
    events          = { arn = "arn:aws:events:eu-west-1:111122223333:event-busv2/shop/0123456789abcdef", publisher_policy_json = "{}" }
    customers       = { id = "eu-west-1_EXAMPLE", arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_EXAMPLE", issuer_url = "https://cognito-idp.eu-west-1.amazonaws.com/eu-west-1_EXAMPLE", client_id = "1example23456789", sign_in_domain = "shop.auth.eu-west-1.amazoncognito.com", supplier_scope = "https://suppliers.shop.example.com/write" }
    order_rights    = { id = "PSEXAMPLEabcdefg111111", ask_policy_json = "{}" }
  }
}

dependency "functions" {
  config_path = "${get_original_terragrunt_dir()}/../functions"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    live    = { arn = "arn:aws:appsync:eu-west-1:111122223333:apis/abcdefghijklmnopqrstuvwxyz", http_host = "abcdefghij.appsync-api.eu-west-1.amazonaws.com", realtime_host = "abcdefghij.appsync-realtime-api.eu-west-1.amazonaws.com", publish_policy_json = "{}" }
    returns = { arn = "arn:aws:states:eu-west-1:111122223333:stateMachine:returns", queue_url = "https://sqs.eu-west-1.amazonaws.com/111122223333/returns", start_policy_json = "{}", consumer_policy_json = "{}" }
  }
}

dependency "search" {
  config_path = "${get_original_terragrunt_dir()}/../search"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    search = { role_arn = "arn:aws:iam::111122223333:role/search-app", endpoint = "https://abcdefghij0123456789.aoss.eu-west-1.on.aws", collection_name = "products", vectors_bucket = "similar-products", embedding_model = "amazon.titan-embed-text-v2:0" }
  }
}

dependency "assistant" {
  config_path = "${get_original_terragrunt_dir()}/../assistant"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    assistant = { arn = "arn:aws:bedrock-agentcore:eu-west-1:111122223333:harness/assistant-AbCdEfGhIj", invoke_policy_json = "{}" }
  }
}

inputs = {
  vpc_id                = dependency.network.outputs.vpc_id
  subnet_ids            = dependency.network.outputs.subnet_ids
  security_group_ids    = dependency.network.outputs.security_group_ids
  alarm_topic_arn       = dependency.network.outputs.alarm_topic_arn
  internal_zone         = dependency.dns.outputs.internal_zone
  secret_arns           = dependency.access.outputs.secret_arns
  secrets_key_arn       = dependency.access.outputs.secrets_key_arn
  database              = dependency.data.outputs.database
  cache                 = dependency.data.outputs.cache
  tables                = dependency.data.outputs.tables
  invoices_bucket       = dependency.data.outputs.invoices_bucket
  labels                = dependency.data.outputs.labels
  clicks                = dependency.data.outputs.clicks
  events                = dependency.data.outputs.events
  customers             = dependency.data.outputs.customers
  order_rights          = dependency.data.outputs.order_rights
  live                  = dependency.functions.outputs.live
  returns               = dependency.functions.outputs.returns
  search                = dependency.search.outputs.search
  assistant             = dependency.assistant.outputs.assistant
  app_port              = local.project.app_port
  health_path           = local.project.health_path
  label_port            = local.project.label_port
  upload_paths          = local.project.upload_paths
  switches              = local.project.switches
  zone_test_windows     = local.project.zone_test_windows
  warehouse             = local.project.warehouse
  domain_name           = local.env.domain_name
  hosted_zone           = local.env.hosted_zone
  connect_warehouse     = local.env.connect_warehouse
  alarm_email           = local.env.alarm_email
  edge_locations        = local.env.edge_locations
  kubernetes_version    = local.env.kubernetes_version
  nodes                 = local.env.nodes
  spot                  = local.env.spot
  cluster_admin_arns    = local.env.cluster_admin_arns
  shop_team_arns        = local.env.shop_team_arns
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
