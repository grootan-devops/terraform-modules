variables {
  application        = "shop"
  environment        = "prod"
  name               = "reports"
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  master_user        = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:warehouse-AbCdEf" }
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"Only-for-tests1\"}" }
  }

  mock_resource "aws_redshiftserverless_namespace" {
    defaults = { arn = "arn:aws:redshift-serverless:us-east-1:111122223333:namespace/22222222-2222-4222-8222-222222222222", namespace_id = "22222222-2222-4222-8222-222222222222" }
  }

  mock_resource "aws_redshiftserverless_workgroup" {
    defaults = { arn = "arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/33333333-3333-4333-8333-333333333333", endpoint = [{ address = "shop-prod-reports.111122223333.us-east-1.redshift-serverless.amazonaws.com", port = 5439, vpc_endpoint = [] }] }
  }

  mock_resource "aws_redshiftserverless_usage_limit" {
    defaults = { id = "limit-1", arn = "arn:aws:redshift-serverless:us-east-1:111122223333:usagelimit/limit-1" }
  }

  mock_resource "aws_redshiftserverless_endpoint_access" {
    defaults = { address = "offices.example" }
  }

  mock_resource "aws_redshift_cluster" {
    defaults = { arn = "arn:aws:redshift:us-east-1:111122223333:cluster:shop-prod-reports", cluster_namespace_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:22222222-2222-4222-8222-222222222222", dns_name = "shop-prod-reports.abc.us-east-1.redshift.amazonaws.com" }
  }

  mock_resource "aws_redshift_usage_limit" {
    defaults = { id = "limit-1" }
  }

  mock_resource "aws_redshift_endpoint_access" {
    defaults = { address = "offices.example" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  override_data {
    target = data.aws_subnet.this[2]
    values = { availability_zone = "us-east-1c" }
  }
}

mock_provider "aws" {
  alias = "plain"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "Only-for-tests1" }
  }

  mock_resource "aws_redshiftserverless_namespace" {
    defaults = { arn = "arn:aws:redshift-serverless:us-east-1:111122223333:namespace/22222222-2222-4222-8222-222222222222", namespace_id = "22222222-2222-4222-8222-222222222222" }
  }

  mock_resource "aws_redshiftserverless_workgroup" {
    defaults = { arn = "arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/33333333-3333-4333-8333-333333333333", endpoint = [{ address = "shop-prod-reports.111122223333.us-east-1.redshift-serverless.amazonaws.com", port = 5439, vpc_endpoint = [] }] }
  }

  mock_resource "aws_redshiftserverless_usage_limit" {
    defaults = { id = "limit-1", arn = "arn:aws:redshift-serverless:us-east-1:111122223333:usagelimit/limit-1" }
  }

  mock_resource "aws_redshiftserverless_endpoint_access" {
    defaults = { address = "offices.example" }
  }

  mock_resource "aws_redshift_cluster" {
    defaults = { arn = "arn:aws:redshift:us-east-1:111122223333:cluster:shop-prod-reports", cluster_namespace_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:22222222-2222-4222-8222-222222222222", dns_name = "shop-prod-reports.abc.us-east-1.redshift.amazonaws.com" }
  }

  mock_resource "aws_redshift_usage_limit" {
    defaults = { id = "limit-1" }
  }

  mock_resource "aws_redshift_endpoint_access" {
    defaults = { address = "offices.example" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  override_data {
    target = data.aws_subnet.this[2]
    values = { availability_zone = "us-east-1c" }
  }
}

mock_provider "aws" {
  alias = "bad_secret"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"nocapitals1\"}" }
  }

  mock_resource "aws_redshiftserverless_namespace" {
    defaults = { arn = "arn:aws:redshift-serverless:us-east-1:111122223333:namespace/22222222-2222-4222-8222-222222222222", namespace_id = "22222222-2222-4222-8222-222222222222" }
  }

  mock_resource "aws_redshiftserverless_workgroup" {
    defaults = { arn = "arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/33333333-3333-4333-8333-333333333333", endpoint = [{ address = "shop-prod-reports.111122223333.us-east-1.redshift-serverless.amazonaws.com", port = 5439, vpc_endpoint = [] }] }
  }

  mock_resource "aws_redshiftserverless_usage_limit" {
    defaults = { id = "limit-1", arn = "arn:aws:redshift-serverless:us-east-1:111122223333:usagelimit/limit-1" }
  }

  mock_resource "aws_redshiftserverless_endpoint_access" {
    defaults = { address = "offices.example" }
  }

  mock_resource "aws_redshift_cluster" {
    defaults = { arn = "arn:aws:redshift:us-east-1:111122223333:cluster:shop-prod-reports", cluster_namespace_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:22222222-2222-4222-8222-222222222222", dns_name = "shop-prod-reports.abc.us-east-1.redshift.amazonaws.com" }
  }

  mock_resource "aws_redshift_usage_limit" {
    defaults = { id = "limit-1" }
  }

  mock_resource "aws_redshift_endpoint_access" {
    defaults = { address = "offices.example" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  override_data {
    target = data.aws_subnet.this[2]
    values = { availability_zone = "us-east-1c" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_redshiftserverless_namespace.this[0].namespace_name == "shop-prod-reports" && aws_redshiftserverless_namespace.this[0].db_name == "analytics" && nonsensitive(aws_redshiftserverless_namespace.this[0].admin_username) == "root1" && aws_redshiftserverless_namespace.this[0].admin_user_password_wo_version == 1 && aws_redshiftserverless_namespace.this[0].kms_key_id == var.kms_key_arn && length(aws_redshiftserverless_namespace.this[0].iam_roles) == 0 && aws_redshiftserverless_namespace.this[0].default_iam_role_arn == null && length(aws_redshiftserverless_namespace.this[0].log_exports) == 0 && jsonencode(aws_redshiftserverless_namespace.this[0].tags) == jsonencode({ Application = "shop", Environment = "prod", ManagedBy = "Terraform", Name = "shop-prod-reports" })
    error_message = "The namespace must be encrypted with your key and have the password of the secret."
  }

  assert {
    condition     = aws_redshiftserverless_workgroup.this[0].workgroup_name == "shop-prod-reports" && aws_redshiftserverless_workgroup.this[0].namespace_name == "shop-prod-reports" && aws_redshiftserverless_workgroup.this[0].base_capacity == 4 && aws_redshiftserverless_workgroup.this[0].max_capacity == 32 && !aws_redshiftserverless_workgroup.this[0].price_performance_target[0].enabled && !aws_redshiftserverless_workgroup.this[0].publicly_accessible && aws_redshiftserverless_workgroup.this[0].enhanced_vpc_routing && aws_redshiftserverless_workgroup.this[0].port == 5439 && aws_redshiftserverless_workgroup.this[0].track_name == "current" && length(aws_redshiftserverless_workgroup.this[0].subnet_ids) == 3 && jsonencode(aws_redshiftserverless_workgroup.this[0].security_group_ids) == jsonencode(["sg-0a1b2c3d4e5f60001"])
    error_message = "The workgroup must be small and private."
  }

  assert {
    condition     = jsonencode({ for parameter in aws_redshiftserverless_workgroup.this[0].config_parameter : parameter.parameter_key => parameter.parameter_value }) == jsonencode({ auto_mv = "true", datestyle = "ISO, MDY", enable_case_sensitive_identifier = "false", enable_user_activity_logging = "true", max_query_execution_time = "14400", query_group = "default", require_ssl = "true", search_path = "$user, public", use_fips_ssl = "false" })
    error_message = "TLS must be required."
  }

  assert {
    condition     = length(aws_redshiftserverless_usage_limit.this) + length(aws_redshiftserverless_endpoint_access.this) + length(aws_redshiftserverless_snapshot.this) + length(aws_redshift_resource_policy.this) + length(aws_redshift_integration.this) + length(aws_redshift_data_share_authorization.this) + length(aws_redshift_data_share_consumer_association.this) + length(aws_backup_selection.this) + length(module.log_group) + length(module.data_role) + length(output.alarm_arns) == 0
    error_message = "Everything else is off, and no other account gets in."
  }

  assert {
    condition     = output.id == "shop-prod-reports" && output.arn == "arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/33333333-3333-4333-8333-333333333333" && output.namespace_arn == "arn:aws:redshift-serverless:us-east-1:111122223333:namespace/22222222-2222-4222-8222-222222222222" && output.endpoint == "shop-prod-reports.111122223333.us-east-1.redshift-serverless.amazonaws.com" && output.port == 5439 && output.database_name == "analytics" && output.jdbc_url == "jdbc:redshift://shop-prod-reports.111122223333.us-east-1.redshift-serverless.amazonaws.com:5439/analytics" && output.data_role_arn == null && length(output.endpoint_addresses) == 0
    error_message = "The outputs must be there."
  }
}

run "client_policy" {
  command   = apply
  state_key = "all"

  assert {
    condition     = jsonencode(jsondecode(output.client_policy_json).Statement[0]) == jsonencode({ Action = ["redshift-serverless:GetCredentials", "redshift-serverless:GetWorkgroup"], Effect = "Allow", Resource = ["arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/33333333-3333-4333-8333-333333333333"], Sid = "Login" }) && jsonencode(jsondecode(output.client_policy_json).Statement[1]) == jsonencode({ Action = ["redshift-data:BatchExecuteStatement", "redshift-data:ExecuteStatement"], Effect = "Allow", Resource = ["arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/33333333-3333-4333-8333-333333333333"], Sid = "RunSql" }) && jsondecode(output.client_policy_json).Statement[2].Condition.StringEquals["redshift-data:statement-owner-iam-userid"] == "$${aws:userid}"
    error_message = "A client logs in to this warehouse and sees only its own results."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    tags              = { Team = "data", Name = "x" }
    max_query_seconds = 60
    vpc_routing       = false
    public_access     = true
    case_sensitive    = true
    fips              = true
    track             = "trailing"
    port              = 8200
    role_arns         = ["arn:aws:iam::111122223333:role/mine"]
    endpoints         = { offices = { subnet_ids = ["subnet-0a1b2c3d4e5f60009"], security_group_ids = ["sg-0a1b2c3d4e5f60009"] }, a-very-long-label-of-an-entrance = { subnet_ids = ["subnet-0a1b2c3d4e5f60009"], security_group_ids = ["sg-0a1b2c3d4e5f60009"] } }
    integrations      = { carts = { source_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/carts" }, files = { source_arn = "arn:aws:s3:::drop-files" } }
    allowed_sources   = { arns = ["arn:aws:rds:us-east-1:111122223333:cluster:orders"], creator_arns = ["arn:aws:iam::444455556666:root"] }
    shares            = { sales = { share = "sales", account_id = "444455556666", writes = true } }
    received_shares   = { stock = { arn = "arn:aws:redshift:us-east-1:444455556666:datashare:55555555-5555-4555-8555-555555555555/stock" } }
    snapshots         = { before-upgrade = 30, for-ever = -1 }
    backup            = { plan_id = "plan-1", role_arn = "arn:aws:iam::111122223333:role/backup" }
    logs              = { create = true, types = ["connectionlog"], retention_days = 7 }
    data_access = {
      buckets         = { load = { arn = "arn:aws:s3:::load", prefix = "in/" }, unload = { arn = "arn:aws:s3:::unload", write = true } }
      read_databases  = ["bronze"]
      write_databases = ["exports"]
      table_buckets   = { my_lake = { arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/lake", read = ["gold"] } }
      stream_arns     = ["arn:aws:kinesis:us-east-1:111122223333:stream/clicks"]
      function_arns   = ["arn:aws:lambda:us-east-1:111122223333:function:convert"]
      secret_arns     = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-AbCdEf"]
      model_arns      = ["arn:aws:bedrock:us-east-1::foundation-model/x"]
      kms_key_arns    = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"]
      lake_formation  = true
      statements      = { More = { actions = ["sqs:GetQueueUrl"], resources = ["arn:aws:sqs:us-east-1:111122223333:x"] } }
    }
    parameters   = { auto_mv = "false", max_scan_row_count = "10" }
    usage_limits = { month = { type = "compute", amount = 100 }, day = { type = "compute", amount = 10, period = "daily", action = "stop" }, share = { type = "cross_region_sharing", amount = 1, period = "weekly", action = "metric" } }
    alarms       = { create = true, disabled = ["connections"], thresholds = { queries_failed = 5, compute_seconds = 9, usage_day = 3 } }
    serverless = {
      max_capacity      = 128
      price_performance = 25
      custom_domain     = { name = "warehouse.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/x" }
    }
  }

  assert {
    condition     = aws_redshiftserverless_workgroup.this[0].max_capacity == 128 && aws_redshiftserverless_workgroup.this[0].price_performance_target[0].enabled && aws_redshiftserverless_workgroup.this[0].price_performance_target[0].level == 25 && aws_redshiftserverless_workgroup.this[0].publicly_accessible && !aws_redshiftserverless_workgroup.this[0].enhanced_vpc_routing && aws_redshiftserverless_workgroup.this[0].port == 8200 && aws_redshiftserverless_workgroup.this[0].track_name == "trailing"
    error_message = "The settings must reach the workgroup."
  }

  assert {
    condition     = { for parameter in aws_redshiftserverless_workgroup.this[0].config_parameter : parameter.parameter_key => parameter.parameter_value }["enable_case_sensitive_identifier"] == "true" && { for parameter in aws_redshiftserverless_workgroup.this[0].config_parameter : parameter.parameter_key => parameter.parameter_value }["use_fips_ssl"] == "true" && { for parameter in aws_redshiftserverless_workgroup.this[0].config_parameter : parameter.parameter_key => parameter.parameter_value }["max_query_execution_time"] == "60" && { for parameter in aws_redshiftserverless_workgroup.this[0].config_parameter : parameter.parameter_key => parameter.parameter_value }["auto_mv"] == "false" && { for parameter in aws_redshiftserverless_workgroup.this[0].config_parameter : parameter.parameter_key => parameter.parameter_value }["max_scan_row_count"] == "10"
    error_message = "The parameters must reach the workgroup."
  }

  assert {
    condition     = jsonencode({ for label, limit in aws_redshiftserverless_usage_limit.this : label => [limit.usage_type, limit.amount, limit.period, limit.breach_action] }) == jsonencode({ day = ["serverless-compute", 10, "daily", "deactivate"], month = ["serverless-compute", 100, "monthly", "log"], share = ["cross-region-datasharing", 1, "weekly", "emit-metric"] })
    error_message = "Each limit must have its type and action."
  }

  assert {
    condition     = jsonencode(aws_redshiftserverless_namespace.this[0].log_exports) == jsonencode(["connectionlog"]) && module.log_group["connectionlog"].name == "/aws/redshift/shop-prod-reports/connectionlog"
    error_message = "The log group must exist before AWS makes it."
  }

  assert {
    condition     = aws_redshiftserverless_custom_domain_association.this[0].custom_domain_name == "warehouse.example.com" && aws_redshiftserverless_custom_domain_association.this[0].custom_domain_certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/x"
    error_message = "The own host name must be set."
  }

  assert {
    condition     = aws_redshiftserverless_snapshot.this["before-upgrade"].snapshot_name == "shop-prod-reports-before-upgrade" && aws_redshiftserverless_snapshot.this["before-upgrade"].retention_period == 30 && aws_redshiftserverless_snapshot.this["for-ever"].retention_period == -1 && jsonencode(aws_backup_selection.this[0].resources) == jsonencode(["arn:aws:redshift-serverless:us-east-1:111122223333:namespace/22222222-2222-4222-8222-222222222222"])
    error_message = "Snapshots and the backup plan must fit."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["capacity", "compute_seconds", "queries_failed", "usage_day", "usage_month", "usage_share"]) && local.alarms["capacity"].threshold == 128 && local.alarms["capacity"].evaluation_periods == 1 && local.alarms["usage_day"].threshold == 3 && local.alarms["usage_month"].threshold == 80 && local.alarms["usage_month"].dimensions["UsageType"] == "SERVERLESS_COMPUTE" && local.alarms["usage_month"].dimensions["UsageLimitId"] == "limit-1" && strcontains(local.alarms["queries_failed"].metric_queries["query"].expression, "SUM(QueriesFailed)") && local.alarms["capacity"].namespace == "AWS/Redshift-Serverless" && length(local.alarms["capacity"].metric_queries) == 0
    error_message = "The alarms must fit the limits."
  }

  assert {
    condition     = jsonencode(sort(aws_redshiftserverless_namespace.this[0].iam_roles)) == jsonencode(["arn:aws:iam::111122223333:role/mine", "arn:aws:iam::111122223333:role/mocked"]) && aws_redshiftserverless_namespace.this[0].default_iam_role_arn == "arn:aws:iam::111122223333:role/mocked" && output.data_role_arn == "arn:aws:iam::111122223333:role/mocked" && aws_redshiftserverless_namespace.this[0].tags["Team"] == "data" && aws_redshiftserverless_namespace.this[0].tags["Name"] == "shop-prod-reports"
    error_message = "The role of the module is the default role."
  }

  assert {
    condition     = jsonencode(sort(keys(local.data_statements))) == jsonencode(["CallFunctions", "CallModels", "FindStreams", "ListBuckets", "LookAtTableBuckets", "More", "ReadCatalog", "ReadFiles", "ReadSecrets", "ReadStreams", "ReadTableCatalogs", "ReadTablesMyLake", "UseKeys", "UseLakeFormation", "WriteCatalog", "WriteFiles"])
    error_message = "Each kind of data gives its own rights."
  }

  assert {
    condition     = jsonencode(sort(local.data_statements.ReadFiles.resources)) == jsonencode(["arn:aws:s3:::load/in/*", "arn:aws:s3:::unload/*"]) && jsonencode(local.data_statements.WriteFiles.resources) == jsonencode(["arn:aws:s3:::unload/*"]) && jsonencode(local.data_statements.ReadTablesMyLake.conditions) == jsonencode([{ test = "StringEquals", values = ["gold"], variable = "s3tables:namespace" }]) && !contains(local.data_statements.WriteCatalog.resources, "arn:aws:glue:us-east-1:111122223333:database/bronze") && contains(local.data_statements.WriteCatalog.resources, "arn:aws:glue:us-east-1:111122223333:table/exports/*") && contains(local.data_statements.ReadTableCatalogs.resources, "arn:aws:glue:us-east-1:111122223333:table/s3tablescatalog/lake/gold/*")
    error_message = "Only the named data, and writing only where it is asked for."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_redshift_resource_policy.this[0].policy).Statement[0].Condition.StringEquals["aws:SourceArn"]) == jsonencode(["arn:aws:rds:us-east-1:111122223333:cluster:orders", "arn:aws:dynamodb:us-east-1:111122223333:table/carts", "arn:aws:s3:::drop-files"]) && jsondecode(aws_redshift_resource_policy.this[0].policy).Statement[0].Principal.Service == "redshift.amazonaws.com" && jsonencode(jsondecode(aws_redshift_resource_policy.this[0].policy).Statement[1].Principal.AWS) == jsonencode(["arn:aws:iam::111122223333:root", "arn:aws:iam::444455556666:root"]) && jsondecode(aws_redshift_resource_policy.this[0].policy).Statement[1].Resource == "arn:aws:redshift-serverless:us-east-1:111122223333:namespace/22222222-2222-4222-8222-222222222222" && aws_redshift_resource_policy.this[0].resource_arn == "arn:aws:redshift-serverless:us-east-1:111122223333:namespace/22222222-2222-4222-8222-222222222222"
    error_message = "Only the named sources may send data."
  }

  assert {
    condition     = aws_redshift_integration.this["carts"].source_arn == "arn:aws:dynamodb:us-east-1:111122223333:table/carts" && aws_redshift_integration.this["carts"].target_arn == "arn:aws:redshift-serverless:us-east-1:111122223333:namespace/22222222-2222-4222-8222-222222222222" && aws_redshift_integration.this["carts"].kms_key_id == var.kms_key_arn && aws_redshift_integration.this["carts"].integration_name == "shop-prod-reports-carts"
    error_message = "Zero-ETL must go into this warehouse with its key."
  }

  assert {
    condition     = aws_redshift_data_share_authorization.this["sales"].data_share_arn == "arn:aws:redshift:us-east-1:111122223333:datashare:22222222-2222-4222-8222-222222222222/sales" && aws_redshift_data_share_authorization.this["sales"].consumer_identifier == "444455556666" && aws_redshift_data_share_authorization.this["sales"].allow_writes && aws_redshift_data_share_consumer_association.this["stock"].consumer_arn == "arn:aws:redshift-serverless:us-east-1:111122223333:namespace/22222222-2222-4222-8222-222222222222" && !aws_redshift_data_share_consumer_association.this["stock"].allow_writes
    error_message = "Shares must name the account and the warehouse."
  }

  assert {
    condition     = aws_redshiftserverless_endpoint_access.this["offices"].endpoint_name == "shop-prod-reports-offices" && length(aws_redshiftserverless_endpoint_access.this["a-very-long-label-of-an-entrance"].endpoint_name) <= 30 && output.endpoint_addresses["offices"] == "offices.example"
    error_message = "Names of entrances have at most 30 characters."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_redshiftserverless_namespace.this[0].namespace_name == "shop-prod-reports" && aws_redshiftserverless_namespace.this[0].db_name == "analytics" && nonsensitive(aws_redshiftserverless_namespace.this[0].admin_username) == "root1" && aws_redshiftserverless_namespace.this[0].admin_user_password_wo_version == 1 && aws_redshiftserverless_namespace.this[0].kms_key_id == var.kms_key_arn && length(aws_redshiftserverless_namespace.this[0].iam_roles) == 0 && aws_redshiftserverless_namespace.this[0].default_iam_role_arn == null && length(aws_redshiftserverless_namespace.this[0].log_exports) == 0 && jsonencode(aws_redshiftserverless_namespace.this[0].tags) == jsonencode({ Application = "shop", Environment = "prod", ManagedBy = "Terraform", Name = "shop-prod-reports" })
    error_message = "The namespace must be encrypted with your key and have the password of the secret."
  }

  assert {
    condition     = aws_redshiftserverless_workgroup.this[0].workgroup_name == "shop-prod-reports" && aws_redshiftserverless_workgroup.this[0].namespace_name == "shop-prod-reports" && aws_redshiftserverless_workgroup.this[0].base_capacity == 4 && aws_redshiftserverless_workgroup.this[0].max_capacity == 32 && !aws_redshiftserverless_workgroup.this[0].price_performance_target[0].enabled && !aws_redshiftserverless_workgroup.this[0].publicly_accessible && aws_redshiftserverless_workgroup.this[0].enhanced_vpc_routing && aws_redshiftserverless_workgroup.this[0].port == 5439 && aws_redshiftserverless_workgroup.this[0].track_name == "current" && length(aws_redshiftserverless_workgroup.this[0].subnet_ids) == 3 && jsonencode(aws_redshiftserverless_workgroup.this[0].security_group_ids) == jsonencode(["sg-0a1b2c3d4e5f60001"])
    error_message = "The workgroup must be small and private."
  }

  assert {
    condition     = jsonencode({ for parameter in aws_redshiftserverless_workgroup.this[0].config_parameter : parameter.parameter_key => parameter.parameter_value }) == jsonencode({ auto_mv = "true", datestyle = "ISO, MDY", enable_case_sensitive_identifier = "false", enable_user_activity_logging = "true", max_query_execution_time = "14400", query_group = "default", require_ssl = "true", search_path = "$user, public", use_fips_ssl = "false" })
    error_message = "TLS must be required."
  }

  assert {
    condition     = length(aws_redshiftserverless_usage_limit.this) + length(aws_redshiftserverless_endpoint_access.this) + length(aws_redshiftserverless_snapshot.this) + length(aws_redshift_resource_policy.this) + length(aws_redshift_integration.this) + length(aws_redshift_data_share_authorization.this) + length(aws_redshift_data_share_consumer_association.this) + length(aws_backup_selection.this) + length(module.log_group) + length(module.data_role) + length(output.alarm_arns) == 0
    error_message = "Everything else is off, and no other account gets in."
  }

  assert {
    condition     = output.id == "shop-prod-reports" && output.arn == "arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/33333333-3333-4333-8333-333333333333" && output.namespace_arn == "arn:aws:redshift-serverless:us-east-1:111122223333:namespace/22222222-2222-4222-8222-222222222222" && output.endpoint == "shop-prod-reports.111122223333.us-east-1.redshift-serverless.amazonaws.com" && output.port == 5439 && output.database_name == "analytics" && output.jdbc_url == "jdbc:redshift://shop-prod-reports.111122223333.us-east-1.redshift-serverless.amazonaws.com:5439/analytics" && output.data_role_arn == null && length(output.endpoint_addresses) == 0
    error_message = "The outputs must be there."
  }
}

run "rename_fails" {
  command   = plan
  state_key = "all"

  variables {
    name = "other"
  }

  expect_failures = [aws_redshiftserverless_namespace.this]
}

run "new_database_name_fails" {
  command   = plan
  state_key = "all"

  variables {
    database_name = "other"
  }

  expect_failures = [aws_redshiftserverless_namespace.this]
}

run "new_main_user_fails" {
  command   = plan
  state_key = "all"

  variables {
    master_user = { name = "other", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:warehouse-AbCdEf" }
  }

  expect_failures = [aws_redshiftserverless_namespace.this]
}

run "new_encryption_fails" {
  command   = plan
  state_key = "all"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  expect_failures = [terraform_data.fixed]
}

run "new_password" {
  command   = plan
  state_key = "all"

  variables {
    master_user = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:warehouse-AbCdEf", password_version = 2 }
  }

  assert {
    condition     = aws_redshiftserverless_namespace.this[0].admin_user_password_wo_version == 2
    error_message = "A higher number sends the password again."
  }
}

run "aws_key" {
  command   = apply
  state_key = "aws_key"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    role_arns   = ["arn:aws:iam::111122223333:role/mine"]
  }

  assert {
    condition     = length(data.aws_kms_key.this) == 0 && aws_redshiftserverless_namespace.this[0].default_iam_role_arn == "arn:aws:iam::111122223333:role/mine"
    error_message = "The key of AWS needs no key of yours, and your first role is the default."
  }
}

run "plain_password" {
  command = plan

  providers = {
    aws = aws.plain
  }

  assert {
    condition     = aws_redshiftserverless_namespace.this[0].namespace_name == "shop-prod-reports"
    error_message = "A secret with only the password must work."
  }
}

run "empty_data_access" {
  command = plan

  variables {
    data_access = {}
  }

  assert {
    condition     = length(local.data_statements) == 0 && length(module.data_role) == 1
    error_message = "A role without rights is allowed, for a grant of Lake Formation."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    warehouse_name  = null
    parameters      = null
    usage_limits    = null
    data_access     = { buckets = null, read_databases = null, write_databases = null, table_buckets = null, stream_arns = null, function_arns = null, secret_arns = null, model_arns = null, kms_key_arns = null, lake_formation = null, statements = null, managed_policy_arns = null, permissions_boundary_arn = null }
    allowed_sources = { arns = null, creator_arns = null }
    logs            = { create = null, types = null, retention_days = null }
    alarms          = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    serverless = {
      base_capacity     = null
      max_capacity      = null
      price_performance = null
    }
  }

  assert {
    condition     = length(module.log_group) == 0 && length(output.alarm_arns) == 0 && length(aws_redshift_resource_policy.this) == 0
    error_message = "Null must be the same as not set."
  }
}

run "two_zones_without_routing" {
  command = plan

  variables {
    vpc_routing = false
    subnet_ids  = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  }

  assert {
    condition     = length(aws_redshiftserverless_workgroup.this[0].subnet_ids) == 2
    error_message = "Two zones are enough without routing."
  }
}

run "capacity_limits" {
  command = plan

  variables {
    serverless = {
      base_capacity = 1024
      max_capacity  = 5632
    }
  }

  assert {
    condition     = aws_redshiftserverless_workgroup.this[0].base_capacity == 1024 && aws_redshiftserverless_workgroup.this[0].max_capacity == 5632
    error_message = "The largest size must work."
  }
}

run "smallest_capacity" {
  command = plan

  variables {
    serverless = {
      base_capacity = 4
      max_capacity  = 8
    }
  }

  assert {
    condition     = aws_redshiftserverless_workgroup.this[0].base_capacity == 4
    error_message = "The smallest size must work."
  }
}

run "region_without_the_smallest_capacity" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  override_data {
    target = data.aws_region.current
    values = { region = "eu-central-1" }
  }

  assert {
    condition     = aws_redshiftserverless_workgroup.this[0].base_capacity == 8
    error_message = "Where AWS has no 4, the warehouse starts with 8 and the apply works."
  }
}

run "more_capacity_in_a_region_without_the_smallest" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    serverless  = { base_capacity = 16 }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "eu-central-1" }
  }

  assert {
    condition     = aws_redshiftserverless_workgroup.this[0].base_capacity == 16
    error_message = "A set capacity wins in every Region."
  }
}

run "one_zone_fails" {
  command = plan

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[2]
    values = { availability_zone = "us-east-1a" }
  }

  expect_failures = [aws_redshiftserverless_workgroup.this]
}

run "bad_secret_fails" {
  command = plan

  providers = {
    aws = aws.bad_secret
  }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master]
}

run "disabled_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "signing_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "foreign_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "444455556666", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_fails" {
  command = plan

  variables {
    name = "a_b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name           = join("", [for index in range(200) : "a"])
    warehouse_name = "x"
  }

  expect_failures = [var.name]
}

run "warehouse_name_fails" {
  command = plan

  variables {
    warehouse_name = "a--b"
  }

  expect_failures = [var.warehouse_name]
}

run "warehouse_name_long_fails" {
  command = plan

  variables {
    name = join("", [for index in range(60) : "a"])
  }

  expect_failures = [var.warehouse_name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "database_name_fails" {
  command = plan

  variables {
    database_name = "Analytics"
  }

  expect_failures = [var.database_name]
}

run "database_reserved_fails" {
  command = plan

  variables {
    database_name = "sys"
  }

  expect_failures = [var.database_name]
}

run "master_name_fails" {
  command = plan

  variables {
    master_user = { name = "Root", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:x-AbCdEf" }
  }

  expect_failures = [var.master_user]
}

run "master_secret_fails" {
  command = plan

  variables {
    master_user = { name = "root1", secret_arn = "x" }
  }

  expect_failures = [var.master_user]
}

run "master_version_fails" {
  command = plan

  variables {
    master_user = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:x-AbCdEf", password_version = 0 }
  }

  expect_failures = [var.master_user]
}

run "subnets_fails" {
  command = plan

  variables {
    subnet_ids = ["a", "b", "c"]
  }

  expect_failures = [var.subnet_ids]
}

run "subnets_few_fails" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001"]
  }

  expect_failures = [var.subnet_ids]
}

run "groups_fails" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "port_fails" {
  command = plan

  variables {
    port = 5500
  }

  expect_failures = [var.port]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "key_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "case_sensitive_fails" {
  command = plan

  variables {
    integrations = { a = { source_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/x" } }
  }

  expect_failures = [var.case_sensitive]
}

run "query_seconds_fails" {
  command = plan

  variables {
    max_query_seconds = 0
  }

  expect_failures = [var.max_query_seconds]
}

run "parameters_fails" {
  command = plan

  variables {
    parameters = { require_ssl = "false" }
  }

  expect_failures = [var.parameters]
}

run "usage_type_fails" {
  command = plan

  variables {
    usage_limits = { a = { type = "x", amount = 1 } }
  }

  expect_failures = [var.usage_limits]
}

run "usage_amount_fails" {
  command = plan

  variables {
    usage_limits = { a = { type = "cross_region_sharing", amount = 0 } }
  }

  expect_failures = [var.usage_limits]
}

run "usage_action_fails" {
  command = plan

  variables {
    usage_limits = { a = { type = "cross_region_sharing", amount = 1, action = "x" } }
  }

  expect_failures = [var.usage_limits]
}

run "data_bucket_fails" {
  command = plan

  variables {
    data_access = { buckets = { a = { arn = "x" } } }
  }

  expect_failures = [var.data_access]
}

run "data_table_bucket_fails" {
  command = plan

  variables {
    data_access = { table_buckets = { a = { arn = "x", read = ["a"] } } }
  }

  expect_failures = [var.data_access]
}

run "data_arns_fails" {
  command = plan

  variables {
    data_access = { stream_arns = ["x"] }
  }

  expect_failures = [var.data_access]
}

run "data_policy_fails" {
  command = plan

  variables {
    data_access = { managed_policy_arns = ["x"] }
  }

  expect_failures = [var.data_access]
}

run "role_arns_fails" {
  command = plan

  variables {
    role_arns = ["x"]
  }

  expect_failures = [var.role_arns]
}

run "integration_fails" {
  command = plan

  variables {
    integrations = { a = { source_arn = "arn:aws:rds:us-east-1:111122223333:cluster:x" } }
  }

  expect_failures = [var.integrations]
}

run "sources_fails" {
  command = plan

  variables {
    allowed_sources = { arns = ["x"] }
  }

  expect_failures = [var.allowed_sources]
}

run "creators_fails" {
  command = plan

  variables {
    allowed_sources = { creator_arns = ["x"] }
  }

  expect_failures = [var.allowed_sources]
}

run "shares_fails" {
  command = plan

  variables {
    shares = { a = { share = "a", account_id = "1" } }
  }

  expect_failures = [var.shares]
}

run "received_fails" {
  command = plan

  variables {
    received_shares = { a = { arn = "x" } }
  }

  expect_failures = [var.received_shares]
}

run "endpoints_fails" {
  command = plan

  variables {
    endpoints = { a = { subnet_ids = [], security_group_ids = [] } }
  }

  expect_failures = [var.endpoints]
}

run "snapshots_fails" {
  command = plan

  variables {
    snapshots = { final = 1 }
  }

  expect_failures = [var.snapshots]
}

run "snapshot_days_fails" {
  command = plan

  variables {
    snapshots = { a = 0 }
  }

  expect_failures = [var.snapshots]
}

run "backup_fails" {
  command = plan

  variables {
    backup = { plan_id = "x", role_arn = "x" }
  }

  expect_failures = [var.backup]
}

run "logs_fails" {
  command = plan

  variables {
    logs = { types = ["x"] }
  }

  expect_failures = [var.logs]
}

run "logs_days_fails" {
  command = plan

  variables {
    logs = { retention_days = 2 }
  }

  expect_failures = [var.logs]
}

run "track_fails" {
  command = plan

  variables {
    track = "x"
  }

  expect_failures = [var.track]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { connections = 0 } }
  }

  expect_failures = [var.alarms]
}

run "base_fails" {
  command = plan

  variables {
    serverless = {
      base_capacity = 12
      max_capacity  = 64
    }
  }

  expect_failures = [var.serverless]
}

run "max_fails" {
  command = plan

  variables {
    serverless = {
      base_capacity = 64
      max_capacity  = 32
    }
  }

  expect_failures = [var.serverless]
}

run "price_fails" {
  command = plan

  variables {
    serverless = {
      price_performance = 2
    }
  }

  expect_failures = [var.serverless]
}

run "domain_fails" {
  command = plan

  variables {
    serverless = {
      custom_domain = { name = "x", certificate_arn = "x" }
    }
  }

  expect_failures = [var.serverless]
}

run "two_subnets_with_routing_fails" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  }

  expect_failures = [var.subnet_ids]
}

run "cluster_defaults" {
  command   = apply
  state_key = "cluster_all"

  variables {
    type = "cluster"
  }

  assert {
    condition     = aws_redshift_cluster.this[0].cluster_identifier == "shop-prod-reports" && aws_redshift_cluster.this[0].database_name == "analytics" && aws_redshift_cluster.this[0].master_username == "root1" && aws_redshift_cluster.this[0].master_password_wo_version == 1 && aws_redshift_cluster.this[0].encrypted && aws_redshift_cluster.this[0].kms_key_id == var.kms_key_arn && length(aws_redshift_cluster.this[0].iam_roles) == 0 && !aws_redshift_cluster.this[0].publicly_accessible && aws_redshift_cluster.this[0].enhanced_vpc_routing && aws_redshift_cluster.this[0].port == 5439 && jsonencode(aws_redshift_cluster.this[0].vpc_security_group_ids) == jsonencode(["sg-0a1b2c3d4e5f60001"]) && jsonencode(aws_redshift_cluster.this[0].tags) == jsonencode({ Application = "shop", Environment = "prod", ManagedBy = "Terraform", Name = "shop-prod-reports" })
    error_message = "The cluster must be encrypted with your key, private, and have the password of the secret."
  }

  assert {
    condition     = aws_redshift_cluster.this[0].node_type == "rg.large" && aws_redshift_cluster.this[0].number_of_nodes == 1 && !aws_redshift_cluster.this[0].multi_az && aws_redshift_cluster.this[0].availability_zone_relocation_enabled && aws_redshift_cluster.this[0].automated_snapshot_retention_period == 7 && !aws_redshift_cluster.this[0].skip_final_snapshot && aws_redshift_cluster.this[0].final_snapshot_identifier == "shop-prod-reports-final" && aws_redshift_cluster.this[0].maintenance_track_name == "current" && aws_redshift_cluster.this[0].cluster_subnet_group_name == "shop-prod-reports" && aws_redshift_cluster.this[0].cluster_parameter_group_name == "shop-prod-reports"
    error_message = "The smallest cluster, with a last snapshot."
  }

  assert {
    condition     = jsonencode({ for parameter in aws_redshift_parameter_group.this[0].parameter : parameter.name => parameter.value }) == jsonencode({ enable_case_sensitive_identifier = "false", enable_user_activity_logging = "true", require_ssl = "true", statement_timeout = "14400000", use_fips_ssl = "false" }) && aws_redshift_parameter_group.this[0].family == "redshift-2.0"
    error_message = "TLS must be required."
  }

  assert {
    condition     = length(aws_redshift_logging.this) + length(aws_redshift_scheduled_action.this) + length(aws_redshift_snapshot_copy.this) + length(aws_redshift_snapshot_copy_grant.this) + length(aws_redshift_snapshot_schedule.this) + length(aws_redshift_endpoint_authorization.this) + length(aws_redshift_event_subscription.alert) + length(module.schedule_role) == 0
    error_message = "Nothing else of the cluster by default."
  }

  assert {
    condition     = length(aws_redshift_usage_limit.this) + length(aws_redshift_endpoint_access.this) + length(aws_redshift_cluster_snapshot.this) + length(aws_redshift_resource_policy.this) + length(aws_redshift_integration.this) + length(aws_redshift_data_share_authorization.this) + length(aws_redshift_data_share_consumer_association.this) + length(aws_backup_selection.this) + length(module.log_group) + length(module.data_role) + length(output.alarm_arns) == 0
    error_message = "Everything else is off, and no other account gets in."
  }

  assert {
    condition     = output.id == "shop-prod-reports" && output.arn == "arn:aws:redshift:us-east-1:111122223333:cluster:shop-prod-reports" && output.namespace_arn == "arn:aws:redshift:us-east-1:111122223333:namespace:22222222-2222-4222-8222-222222222222" && output.endpoint == "shop-prod-reports.abc.us-east-1.redshift.amazonaws.com" && output.port == 5439 && output.database_name == "analytics" && output.jdbc_url == "jdbc:redshift://shop-prod-reports.abc.us-east-1.redshift.amazonaws.com:5439/analytics" && output.data_role_arn == null && length(output.endpoint_addresses) == 0
    error_message = "The outputs must be there."
  }
}

run "cluster_client_policy" {
  command   = apply
  state_key = "cluster_all"

  variables {
    type = "cluster"
  }

  assert {
    condition     = jsonencode(jsondecode(output.client_policy_json).Statement[0]) == jsonencode({ Action = ["redshift:GetClusterCredentialsWithIAM"], Effect = "Allow", Resource = ["arn:aws:redshift:us-east-1:111122223333:dbname:shop-prod-reports/*"], Sid = "Login" }) && jsonencode(jsondecode(output.client_policy_json).Statement[1]) == jsonencode({ Action = ["redshift-data:BatchExecuteStatement", "redshift-data:ExecuteStatement"], Effect = "Allow", Resource = ["arn:aws:redshift:us-east-1:111122223333:cluster:shop-prod-reports"], Sid = "RunSql" }) && jsondecode(output.client_policy_json).Statement[2].Condition.StringEquals["redshift-data:statement-owner-iam-userid"] == "$${aws:userid}"
    error_message = "A client logs in to this warehouse and sees only its own results."
  }
}

run "cluster_every_feature" {
  command   = apply
  state_key = "cluster_all"

  variables {
    type              = "cluster"
    tags              = { Team = "data", Name = "x" }
    max_query_seconds = 60
    vpc_routing       = false
    public_access     = true
    case_sensitive    = true
    fips              = true
    track             = "trailing"
    port              = 8200
    role_arns         = ["arn:aws:iam::111122223333:role/mine"]
    endpoints         = { offices = { subnet_ids = ["subnet-0a1b2c3d4e5f60009"], security_group_ids = ["sg-0a1b2c3d4e5f60009"] }, a-very-long-label-of-an-entrance = { subnet_ids = ["subnet-0a1b2c3d4e5f60009"], security_group_ids = ["sg-0a1b2c3d4e5f60009"] } }
    integrations      = { carts = { source_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/carts" }, files = { source_arn = "arn:aws:s3:::drop-files" } }
    allowed_sources   = { arns = ["arn:aws:rds:us-east-1:111122223333:cluster:orders"], creator_arns = ["arn:aws:iam::444455556666:root"] }
    shares            = { sales = { share = "sales", account_id = "444455556666", writes = true } }
    received_shares   = { stock = { arn = "arn:aws:redshift:us-east-1:444455556666:datashare:55555555-5555-4555-8555-555555555555/stock" } }
    snapshots         = { before-upgrade = 30, for-ever = -1 }
    backup            = { plan_id = "plan-1", role_arn = "arn:aws:iam::111122223333:role/backup" }
    logs              = { create = true, types = ["connectionlog"], retention_days = 7 }
    data_access = {
      buckets         = { load = { arn = "arn:aws:s3:::load", prefix = "in/" }, unload = { arn = "arn:aws:s3:::unload", write = true } }
      read_databases  = ["bronze"]
      write_databases = ["exports"]
      table_buckets   = { my_lake = { arn = "arn:aws:s3tables:us-east-1:111122223333:bucket/lake", read = ["gold"] } }
      stream_arns     = ["arn:aws:kinesis:us-east-1:111122223333:stream/clicks"]
      function_arns   = ["arn:aws:lambda:us-east-1:111122223333:function:convert"]
      secret_arns     = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-AbCdEf"]
      model_arns      = ["arn:aws:bedrock:us-east-1::foundation-model/x"]
      kms_key_arns    = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"]
      lake_formation  = true
      statements      = { More = { actions = ["sqs:GetQueueUrl"], resources = ["arn:aws:sqs:us-east-1:111122223333:x"] } }
    }
    parameters   = { auto_mv = "false", enable_large_strings_opt_in = "Yes" }
    usage_limits = { month = { type = "concurrency_scaling", amount = 100 }, day = { type = "spectrum", amount = 10, period = "daily", action = "stop" }, share = { type = "cross_region_sharing", amount = 1, period = "weekly", action = "metric" } }
    alarms       = { create = true, disabled = ["connections"], thresholds = { commit_queue = 5, usage_day = 3 } }
    alerts       = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:team", events = ["monitoring"], severity = "INFO", enabled = false } }
    cluster = {
      node_type             = "ra3.xlplus"
      nodes                 = 4
      multi_az              = true
      endpoint_accounts     = { partner = { account_id = "444455556666", vpc_ids = ["vpc-0a1b2c3d4e5f60001"] }, all = { account_id = "777788889999" } }
      maintenance_window    = "sun:03:00-sun:04:00"
      backup_retention_days = 35
      manual_snapshot_days  = 90
      backup_schedule       = ["rate(12 hours)"]
      backup_copy           = { region = "eu-central-1", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111", manual_snapshot_days = 60 }
      final_snapshot        = false
    }
  }

  assert {
    condition     = aws_redshift_cluster.this[0].node_type == "ra3.xlplus" && aws_redshift_cluster.this[0].number_of_nodes == 4 && aws_redshift_cluster.this[0].multi_az && !aws_redshift_cluster.this[0].availability_zone_relocation_enabled && aws_redshift_cluster.this[0].publicly_accessible && !aws_redshift_cluster.this[0].enhanced_vpc_routing && aws_redshift_cluster.this[0].port == 8200 && aws_redshift_cluster.this[0].maintenance_track_name == "trailing" && aws_redshift_cluster.this[0].preferred_maintenance_window == "sun:03:00-sun:04:00" && aws_redshift_cluster.this[0].automated_snapshot_retention_period == 35 && aws_redshift_cluster.this[0].skip_final_snapshot && aws_redshift_cluster.this[0].final_snapshot_identifier == null
    error_message = "The settings must reach the cluster."
  }

  assert {
    condition     = jsonencode({ for parameter in aws_redshift_parameter_group.this[0].parameter : parameter.name => parameter.value }) == jsonencode({ auto_mv = "false", enable_case_sensitive_identifier = "true", enable_large_strings_opt_in = "Yes", enable_user_activity_logging = "true", require_ssl = "true", statement_timeout = "60000", use_fips_ssl = "true" })
    error_message = "The parameters must reach the cluster."
  }

  assert {
    condition     = jsonencode({ for label, limit in aws_redshift_usage_limit.this : label => [limit.feature_type, limit.limit_type, limit.amount, limit.period, limit.breach_action] }) == jsonencode({ day = ["spectrum", "data-scanned", 10, "daily", "disable"], month = ["concurrency-scaling", "time", 100, "monthly", "log"], share = ["cross-region-datasharing", "data-scanned", 1, "weekly", "emit-metric"] })
    error_message = "Each limit must have its type and action."
  }

  assert {
    condition     = jsonencode(aws_redshift_logging.this[0].log_exports) == jsonencode(["connectionlog"]) && aws_redshift_logging.this[0].log_destination_type == "cloudwatch" && module.log_group["connectionlog"].name == "/aws/redshift/cluster/shop-prod-reports/connectionlog"
    error_message = "The log group must exist before AWS makes it."
  }

  assert {
    condition     = aws_redshift_endpoint_authorization.this["partner"].account == "444455556666" && jsonencode(aws_redshift_endpoint_authorization.this["partner"].vpc_ids) == jsonencode(["vpc-0a1b2c3d4e5f60001"]) && aws_redshift_endpoint_authorization.this["all"].vpc_ids == null && aws_redshift_subnet_group.endpoint["offices"].name == "shop-prod-reports-offices"
    error_message = "Other accounts may make an entrance."
  }

  assert {
    condition     = aws_redshift_snapshot_schedule_association.this[0].schedule_identifier == "shop-prod-reports" && jsonencode(aws_redshift_snapshot_schedule.this[0].definitions) == jsonencode(["rate(12 hours)"]) && aws_redshift_snapshot_copy.this[0].destination_region == "eu-central-1" && aws_redshift_snapshot_copy.this[0].retention_period == 7 && aws_redshift_snapshot_copy_grant.this[0].region == "eu-central-1" && aws_redshift_snapshot_copy_grant.this[0].kms_key_id == var.cluster.backup_copy.kms_key_arn && aws_redshift_snapshot_copy.this[0].snapshot_copy_grant_name == "shop-prod-reports"
    error_message = "Snapshots must follow the schedule and go to the other Region with its key."
  }

  assert {
    condition     = aws_redshift_cluster.this[0].manual_snapshot_retention_period == 90 && aws_redshift_snapshot_copy.this[0].manual_snapshot_retention_period == 60
    error_message = "Snapshots made by hand must end after their days, here and in the other Region."
  }

  assert {
    condition     = aws_redshift_cluster_snapshot.this["before-upgrade"].snapshot_identifier == "shop-prod-reports-before-upgrade" && aws_redshift_cluster_snapshot.this["before-upgrade"].manual_snapshot_retention_period == 30 && aws_redshift_cluster_snapshot.this["for-ever"].manual_snapshot_retention_period == -1 && jsonencode(aws_backup_selection.this[0].resources) == jsonencode(["arn:aws:redshift:us-east-1:111122223333:cluster:shop-prod-reports"])
    error_message = "Snapshots and the backup plan must fit."
  }

  assert {
    condition     = aws_redshift_event_subscription.alert["team"].severity == "INFO" && !aws_redshift_event_subscription.alert["team"].enabled && jsonencode(aws_redshift_event_subscription.alert["team"].event_categories) == jsonencode(["monitoring"]) && jsonencode(aws_redshift_event_subscription.alert["team"].source_ids) == jsonencode(["shop-prod-reports"]) && aws_redshift_event_subscription.alert["team"].source_type == "cluster"
    error_message = "An alert is only for this cluster."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["commit_queue", "cpu", "disk", "unhealthy", "usage_day", "usage_month", "usage_share"]) && local.alarms["usage_day"].threshold == 3 && local.alarms["usage_month"].threshold == 80 && local.alarms["usage_month"].dimensions["FeatureType"] == "CONCURRENCY_SCALING" && local.alarms["usage_month"].dimensions["UsageLimitId"] == "limit-1" && local.alarms["unhealthy"].comparison_operator == "LessThanThreshold" && local.alarms["cpu"].comparison_operator == "GreaterThanOrEqualToThreshold"
    error_message = "The alarms must fit the limits."
  }

  assert {
    condition     = jsonencode(sort(aws_redshift_cluster.this[0].iam_roles)) == jsonencode(["arn:aws:iam::111122223333:role/mine", "arn:aws:iam::111122223333:role/mocked"]) && aws_redshift_cluster.this[0].default_iam_role_arn == "arn:aws:iam::111122223333:role/mocked" && output.data_role_arn == "arn:aws:iam::111122223333:role/mocked" && aws_redshift_cluster.this[0].tags["Team"] == "data" && aws_redshift_cluster.this[0].tags["Name"] == "shop-prod-reports"
    error_message = "The role of the module is the default role."
  }

  assert {
    condition     = jsonencode(sort(keys(local.data_statements))) == jsonencode(["CallFunctions", "CallModels", "FindStreams", "ListBuckets", "LookAtTableBuckets", "More", "ReadCatalog", "ReadFiles", "ReadSecrets", "ReadStreams", "ReadTableCatalogs", "ReadTablesMyLake", "UseKeys", "UseLakeFormation", "WriteCatalog", "WriteFiles"])
    error_message = "Each kind of data gives its own rights."
  }

  assert {
    condition     = jsonencode(sort(local.data_statements.ReadFiles.resources)) == jsonencode(["arn:aws:s3:::load/in/*", "arn:aws:s3:::unload/*"]) && jsonencode(local.data_statements.WriteFiles.resources) == jsonencode(["arn:aws:s3:::unload/*"]) && jsonencode(local.data_statements.ReadTablesMyLake.conditions) == jsonencode([{ test = "StringEquals", values = ["gold"], variable = "s3tables:namespace" }]) && !contains(local.data_statements.WriteCatalog.resources, "arn:aws:glue:us-east-1:111122223333:database/bronze") && contains(local.data_statements.WriteCatalog.resources, "arn:aws:glue:us-east-1:111122223333:table/exports/*") && contains(local.data_statements.ReadTableCatalogs.resources, "arn:aws:glue:us-east-1:111122223333:table/s3tablescatalog/lake/gold/*")
    error_message = "Only the named data, and writing only where it is asked for."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_redshift_resource_policy.this[0].policy).Statement[0].Condition.StringEquals["aws:SourceArn"]) == jsonencode(["arn:aws:rds:us-east-1:111122223333:cluster:orders", "arn:aws:dynamodb:us-east-1:111122223333:table/carts", "arn:aws:s3:::drop-files"]) && jsondecode(aws_redshift_resource_policy.this[0].policy).Statement[0].Principal.Service == "redshift.amazonaws.com" && jsonencode(jsondecode(aws_redshift_resource_policy.this[0].policy).Statement[1].Principal.AWS) == jsonencode(["arn:aws:iam::111122223333:root", "arn:aws:iam::444455556666:root"]) && jsondecode(aws_redshift_resource_policy.this[0].policy).Statement[1].Resource == "arn:aws:redshift:us-east-1:111122223333:namespace:22222222-2222-4222-8222-222222222222" && aws_redshift_resource_policy.this[0].resource_arn == "arn:aws:redshift:us-east-1:111122223333:namespace:22222222-2222-4222-8222-222222222222"
    error_message = "Only the named sources may send data."
  }

  assert {
    condition     = aws_redshift_integration.this["carts"].source_arn == "arn:aws:dynamodb:us-east-1:111122223333:table/carts" && aws_redshift_integration.this["carts"].target_arn == "arn:aws:redshift:us-east-1:111122223333:namespace:22222222-2222-4222-8222-222222222222" && aws_redshift_integration.this["carts"].kms_key_id == var.kms_key_arn && aws_redshift_integration.this["carts"].integration_name == "shop-prod-reports-carts"
    error_message = "Zero-ETL must go into this warehouse with its key."
  }

  assert {
    condition     = aws_redshift_data_share_authorization.this["sales"].data_share_arn == "arn:aws:redshift:us-east-1:111122223333:datashare:22222222-2222-4222-8222-222222222222/sales" && aws_redshift_data_share_authorization.this["sales"].consumer_identifier == "444455556666" && aws_redshift_data_share_authorization.this["sales"].allow_writes && aws_redshift_data_share_consumer_association.this["stock"].consumer_arn == "arn:aws:redshift:us-east-1:111122223333:namespace:22222222-2222-4222-8222-222222222222" && !aws_redshift_data_share_consumer_association.this["stock"].allow_writes
    error_message = "Shares must name the account and the warehouse."
  }

  assert {
    condition     = aws_redshift_endpoint_access.this["offices"].endpoint_name == "shop-prod-reports-offices" && length(aws_redshift_endpoint_access.this["a-very-long-label-of-an-entrance"].endpoint_name) <= 30 && output.endpoint_addresses["offices"] == "offices.example"
    error_message = "Names of entrances have at most 30 characters."
  }
}

run "cluster_schedules" {
  command   = apply
  state_key = "cluster_schedules"

  variables {
    type = "cluster"
    cluster = {
      schedules = { evening = { action = "pause", schedule = "cron(0 20 ? * MON-FRI *)" }, morning = { action = "resume", schedule = "cron(0 5 ? * MON-FRI *)", enabled = false, start_time = "2027-01-01T00:00:00Z", end_time = "2027-12-31T00:00:00Z" } }
    }
  }

  assert {
    condition     = aws_redshift_scheduled_action.this["morning"].start_time == "2027-01-01T00:00:00Z" && aws_redshift_scheduled_action.this["morning"].end_time == "2027-12-31T00:00:00Z" && aws_redshift_scheduled_action.this["evening"].start_time == null && aws_redshift_scheduled_action.this["evening"].end_time == null
    error_message = "A schedule must count only between its two times."
  }

  assert {
    condition     = aws_redshift_cluster.this[0].manual_snapshot_retention_period == -1
    error_message = "Without a number, snapshots made by hand stay for ever, as in AWS."
  }

  assert {
    condition     = aws_redshift_scheduled_action.this["evening"].target_action[0].pause_cluster[0].cluster_identifier == "shop-prod-reports" && length(aws_redshift_scheduled_action.this["evening"].target_action[0].resume_cluster) == 0 && aws_redshift_scheduled_action.this["evening"].enable && aws_redshift_scheduled_action.this["morning"].target_action[0].resume_cluster[0].cluster_identifier == "shop-prod-reports" && !aws_redshift_scheduled_action.this["morning"].enable && aws_redshift_scheduled_action.this["morning"].name == "shop-prod-reports-redshift-morning"
    error_message = "The cluster must pause and resume."
  }
}

run "cluster_back_to_defaults" {
  command   = apply
  state_key = "cluster_all"

  variables {
    type = "cluster"
  }

  assert {
    condition     = aws_redshift_cluster.this[0].cluster_identifier == "shop-prod-reports" && aws_redshift_cluster.this[0].database_name == "analytics" && aws_redshift_cluster.this[0].master_username == "root1" && aws_redshift_cluster.this[0].master_password_wo_version == 1 && aws_redshift_cluster.this[0].encrypted && aws_redshift_cluster.this[0].kms_key_id == var.kms_key_arn && length(aws_redshift_cluster.this[0].iam_roles) == 0 && !aws_redshift_cluster.this[0].publicly_accessible && aws_redshift_cluster.this[0].enhanced_vpc_routing && aws_redshift_cluster.this[0].port == 5439 && jsonencode(aws_redshift_cluster.this[0].vpc_security_group_ids) == jsonencode(["sg-0a1b2c3d4e5f60001"]) && jsonencode(aws_redshift_cluster.this[0].tags) == jsonencode({ Application = "shop", Environment = "prod", ManagedBy = "Terraform", Name = "shop-prod-reports" })
    error_message = "The cluster must be encrypted with your key, private, and have the password of the secret."
  }

  assert {
    condition     = aws_redshift_cluster.this[0].node_type == "rg.large" && aws_redshift_cluster.this[0].number_of_nodes == 1 && !aws_redshift_cluster.this[0].multi_az && aws_redshift_cluster.this[0].availability_zone_relocation_enabled && aws_redshift_cluster.this[0].automated_snapshot_retention_period == 7 && !aws_redshift_cluster.this[0].skip_final_snapshot && aws_redshift_cluster.this[0].final_snapshot_identifier == "shop-prod-reports-final" && aws_redshift_cluster.this[0].maintenance_track_name == "current" && aws_redshift_cluster.this[0].cluster_subnet_group_name == "shop-prod-reports" && aws_redshift_cluster.this[0].cluster_parameter_group_name == "shop-prod-reports"
    error_message = "The smallest cluster, with a last snapshot."
  }

  assert {
    condition     = jsonencode({ for parameter in aws_redshift_parameter_group.this[0].parameter : parameter.name => parameter.value }) == jsonencode({ enable_case_sensitive_identifier = "false", enable_user_activity_logging = "true", require_ssl = "true", statement_timeout = "14400000", use_fips_ssl = "false" }) && aws_redshift_parameter_group.this[0].family == "redshift-2.0"
    error_message = "TLS must be required."
  }

  assert {
    condition     = length(aws_redshift_logging.this) + length(aws_redshift_scheduled_action.this) + length(aws_redshift_snapshot_copy.this) + length(aws_redshift_snapshot_copy_grant.this) + length(aws_redshift_snapshot_schedule.this) + length(aws_redshift_endpoint_authorization.this) + length(aws_redshift_event_subscription.alert) + length(module.schedule_role) == 0
    error_message = "Nothing else of the cluster by default."
  }

  assert {
    condition     = length(aws_redshift_usage_limit.this) + length(aws_redshift_endpoint_access.this) + length(aws_redshift_cluster_snapshot.this) + length(aws_redshift_resource_policy.this) + length(aws_redshift_integration.this) + length(aws_redshift_data_share_authorization.this) + length(aws_redshift_data_share_consumer_association.this) + length(aws_backup_selection.this) + length(module.log_group) + length(module.data_role) + length(output.alarm_arns) == 0
    error_message = "Everything else is off, and no other account gets in."
  }

  assert {
    condition     = output.id == "shop-prod-reports" && output.arn == "arn:aws:redshift:us-east-1:111122223333:cluster:shop-prod-reports" && output.namespace_arn == "arn:aws:redshift:us-east-1:111122223333:namespace:22222222-2222-4222-8222-222222222222" && output.endpoint == "shop-prod-reports.abc.us-east-1.redshift.amazonaws.com" && output.port == 5439 && output.database_name == "analytics" && output.jdbc_url == "jdbc:redshift://shop-prod-reports.abc.us-east-1.redshift.amazonaws.com:5439/analytics" && output.data_role_arn == null && length(output.endpoint_addresses) == 0
    error_message = "The outputs must be there."
  }
}

run "cluster_rename_fails" {
  command   = plan
  state_key = "cluster_all"

  variables {
    type = "cluster"
    name = "other"
  }

  expect_failures = [aws_redshift_cluster.this]
}

run "cluster_new_database_name_fails" {
  command   = plan
  state_key = "cluster_all"

  variables {
    type          = "cluster"
    database_name = "other"
  }

  expect_failures = [aws_redshift_cluster.this]
}

run "cluster_new_main_user_fails" {
  command   = plan
  state_key = "cluster_all"

  variables {
    type        = "cluster"
    master_user = { name = "other", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:warehouse-AbCdEf" }
  }

  expect_failures = [aws_redshift_cluster.this]
}

run "cluster_new_encryption_fails" {
  command   = plan
  state_key = "cluster_all"

  variables {
    type        = "cluster"
    encryption  = "aws_key"
    kms_key_arn = null
  }

  expect_failures = [terraform_data.fixed]
}

run "cluster_new_password" {
  command   = plan
  state_key = "cluster_all"

  variables {
    type        = "cluster"
    master_user = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:warehouse-AbCdEf", password_version = 2 }
  }

  assert {
    condition     = aws_redshift_cluster.this[0].master_password_wo_version == 2
    error_message = "A higher number sends the password again."
  }
}

run "cluster_aws_key" {
  command   = apply
  state_key = "cluster_aws_key"

  variables {
    type        = "cluster"
    encryption  = "aws_key"
    kms_key_arn = null
    role_arns   = ["arn:aws:iam::111122223333:role/mine"]
    cluster = {
      backup_copy = { region = "eu-central-1" }
    }
  }

  assert {
    condition     = length(data.aws_kms_key.this) == 0 && aws_redshift_cluster.this[0].default_iam_role_arn == "arn:aws:iam::111122223333:role/mine" && length(aws_redshift_snapshot_copy_grant.this) == 0 && length(aws_redshift_snapshot_copy.this) == 1 && aws_redshift_cluster.this[0].encrypted
    error_message = "The key of AWS needs no key of yours, and your first role is the default."
  }
}

run "cluster_plain_password" {
  command = plan

  providers = {
    aws = aws.plain
  }

  variables {
    type = "cluster"
  }

  assert {
    condition     = aws_redshift_cluster.this[0].cluster_identifier == "shop-prod-reports"
    error_message = "A secret with only the password must work."
  }
}

run "cluster_empty_data_access" {
  command = plan

  variables {
    type        = "cluster"
    data_access = {}
  }

  assert {
    condition     = length(local.data_statements) == 0 && length(module.data_role) == 1
    error_message = "A role without rights is allowed, for a grant of Lake Formation."
  }
}

run "cluster_nulls_are_defaults" {
  command   = apply
  state_key = "cluster_nulls"

  variables {
    type            = "cluster"
    warehouse_name  = null
    parameters      = null
    usage_limits    = null
    data_access     = { buckets = null, read_databases = null, write_databases = null, table_buckets = null, stream_arns = null, function_arns = null, secret_arns = null, model_arns = null, kms_key_arns = null, lake_formation = null, statements = null, managed_policy_arns = null, permissions_boundary_arn = null }
    allowed_sources = { arns = null, creator_arns = null }
    logs            = { create = null, types = null, retention_days = null }
    alarms          = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    cluster = {
      schedule_role = { managed_policy_arns = null, permissions_boundary_arn = null }
    }
  }

  assert {
    condition     = length(module.log_group) == 0 && length(output.alarm_arns) == 0 && length(aws_redshift_resource_policy.this) == 0
    error_message = "Null must be the same as not set."
  }
}

run "cluster_restore" {
  command   = apply
  state_key = "cluster_restore"

  variables {
    type        = "cluster"
    master_user = null
    cluster = {
      restore = { snapshot_id = "old-final", cluster = "old", owner_account = "444455556666" }
    }
  }

  assert {
    condition     = aws_redshift_cluster.this[0].snapshot_identifier == "old-final" && aws_redshift_cluster.this[0].snapshot_cluster_identifier == "old" && aws_redshift_cluster.this[0].owner_account == "444455556666" && aws_redshift_cluster.this[0].master_username == null
    error_message = "A cluster from a snapshot keeps its users."
  }
}

run "cluster_spectrum_with_rg_fails" {
  command = plan

  variables {
    type         = "cluster"
    usage_limits = { a = { type = "spectrum", amount = 1 } }
  }

  expect_failures = [aws_redshift_usage_limit.this]
}

run "cluster_copy_to_same_region_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      backup_copy = { region = "us-east-1", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
  }

  expect_failures = [aws_redshift_snapshot_copy.this]
}

run "cluster_one_zone_fails" {
  command = plan

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[2]
    values = { availability_zone = "us-east-1a" }
  }

  variables {
    type = "cluster"
  }

  expect_failures = [aws_redshift_subnet_group.this]
}

run "cluster_parameters_fails" {
  command = plan

  variables {
    type       = "cluster"
    parameters = { require_ssl = "false" }
  }

  expect_failures = [var.parameters]
}

run "cluster_master_missing_fails" {
  command = plan

  variables {
    type        = "cluster"
    master_user = null
  }

  expect_failures = [var.master_user]
}

run "cluster_node_type_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      node_type = "dc2.large"
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_nodes_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      node_type = "rg.xlarge"
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_nodes_many_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      nodes = 17
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_multi_az_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      multi_az = true
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_endpoints_without_zones_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      change_zone       = false
      endpoint_accounts = { a = { account_id = "444455556666" } }
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_endpoint_accounts_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      endpoint_accounts = { a = { account_id = "1" } }
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_retention_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      backup_retention_days = 0
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_schedule_backup_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      backup_schedule = ["daily"]
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_copy_region_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      backup_copy = { region = "x", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_copy_key_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      backup_copy = { region = "eu-central-1" }
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_restore_two_fails" {
  command = plan

  variables {
    type        = "cluster"
    master_user = null
    cluster = {
      restore = { snapshot_id = "a", snapshot_arn = "b" }
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_restore_account_fails" {
  command = plan

  variables {
    type        = "cluster"
    master_user = null
    cluster = {
      restore = { snapshot_id = "a", owner_account = "1" }
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_window_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      maintenance_window = "sunday"
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_schedules_multi_az_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      nodes     = 2
      multi_az  = true
      schedules = { evening = { action = "pause", schedule = "cron(0 20 ? * MON-FRI *)" } }
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_schedules_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      schedules = { a = { action = "resize", schedule = "cron(0 1 * * ? *)" } }
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_schedule_role_fails" {
  command = plan

  variables {
    type = "cluster"
    cluster = {
      schedule_role = { managed_policy_arns = ["x"] }
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_alerts_fails" {
  command = plan

  variables {
    type   = "cluster"
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "cluster_alerts_event_fails" {
  command = plan

  variables {
    type   = "cluster"
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:a", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "cluster_two_subnets_multi_az_fails" {
  command = plan

  variables {
    type       = "cluster"
    subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
    cluster = {
      multi_az = true
      nodes    = 2
    }
  }

  expect_failures = [var.subnet_ids]
}

run "cluster_entrance_without_zones_fails" {
  command = plan

  variables {
    type      = "cluster"
    cluster   = { change_zone = false }
    endpoints = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60009"], security_group_ids = ["sg-0a1b2c3d4e5f60009"] } }
  }

  expect_failures = [var.endpoints]
}

run "type_cannot_change_to_cluster_fails" {
  command   = plan
  state_key = "all"

  variables {
    type = "cluster"
  }

  expect_failures = [terraform_data.fixed]
}

run "type_cannot_change_to_serverless_fails" {
  command   = plan
  state_key = "cluster_all"

  expect_failures = [terraform_data.fixed]
}

run "type_fails" {
  command = plan

  variables {
    type = "big"
  }

  expect_failures = [var.type]
}

run "cluster_input_with_serverless_fails" {
  command = plan

  variables {
    cluster = { nodes = 2 }
  }

  expect_failures = [var.cluster]
}

run "serverless_input_with_cluster_fails" {
  command = plan

  variables {
    type       = "cluster"
    serverless = { max_capacity = 64 }
  }

  expect_failures = [var.serverless]
}

run "alerts_with_serverless_fails" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:team" } }
  }

  expect_failures = [var.alerts]
}

run "usage_type_of_a_cluster_with_serverless_fails" {
  command = plan

  variables {
    usage_limits = { a = { type = "spectrum", amount = 1 } }
  }

  expect_failures = [var.usage_limits]
}

run "alarm_of_a_cluster_with_serverless_fails" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 90 } }
  }

  expect_failures = [var.alarms]
}

run "empty_serverless_is_the_default" {
  command = plan

  variables {
    serverless = {}
  }

  assert {
    condition     = jsonencode(local.serverless) == jsonencode({ base_capacity = null, custom_domain = null, max_capacity = 32, price_performance = null })
    error_message = "The defaults of the input and of the module must be the same."
  }
}

run "empty_cluster_is_the_default" {
  command = plan

  variables {
    type    = "cluster"
    cluster = {}
  }

  assert {
    condition     = jsonencode(local.cluster) == jsonencode({ backup_copy = null, backup_retention_days = 7, backup_schedule = [], change_zone = true, endpoint_accounts = {}, final_snapshot = true, maintenance_window = null, manual_snapshot_days = -1, multi_az = false, node_type = "rg.large", nodes = 1, restore = null, schedule_role = { managed_policy_arns = [], permissions_boundary_arn = null }, schedules = {} })
    error_message = "The defaults of the input and of the module must be the same."
  }
}

run "no_cluster_by_default" {
  command = plan

  assert {
    condition     = length(aws_redshift_cluster.this) + length(aws_redshift_subnet_group.this) + length(aws_redshift_parameter_group.this) == 0 && length(aws_redshiftserverless_namespace.this) == 1
    error_message = "serverless must not make a cluster."
  }
}

run "no_serverless_with_cluster" {
  command = plan

  variables {
    type = "cluster"
  }

  assert {
    condition     = length(aws_redshiftserverless_namespace.this) + length(aws_redshiftserverless_workgroup.this) == 0 && length(aws_redshift_cluster.this) == 1
    error_message = "cluster must not make a serverless warehouse."
  }
}

run "cluster_manual_snapshot_days_fails" {
  command = plan

  variables {
    type    = "cluster"
    cluster = { manual_snapshot_days = 0 }
  }

  expect_failures = [var.cluster]
}

run "cluster_copy_manual_snapshot_days_fails" {
  command = plan

  variables {
    type    = "cluster"
    cluster = { backup_copy = { region = "eu-central-1", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111", manual_snapshot_days = 4000 } }
  }

  expect_failures = [var.cluster]
}

run "cluster_schedule_time_fails" {
  command = plan

  variables {
    type    = "cluster"
    cluster = { schedules = { evening = { action = "pause", schedule = "cron(0 20 ? * MON-FRI *)", start_time = "tomorrow" } } }
  }

  expect_failures = [var.cluster]
}

run "cluster_schedule_order_fails" {
  command = plan

  variables {
    type    = "cluster"
    cluster = { schedules = { evening = { action = "pause", schedule = "cron(0 20 ? * MON-FRI *)", start_time = "2027-02-01T00:00:00Z", end_time = "2027-01-01T00:00:00Z" } } }
  }

  expect_failures = [var.cluster]
}
