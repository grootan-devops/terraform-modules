variables {
  application = "shop"
  environment = "dev"
  name        = "main"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

mock_provider "aws" {
  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_resource "aws_athena_workgroup" {
    defaults = { arn = "arn:aws:athena:eu-west-1:111122223333:workgroup/shop-dev-main" }
  }

  mock_resource "aws_athena_data_catalog" {
    defaults = { arn = "arn:aws:athena:eu-west-1:111122223333:datacatalog/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_athena_workgroup.this.name == "shop-dev-main" && aws_athena_workgroup.this.state == "ENABLED" && !aws_athena_workgroup.this.force_destroy && jsonencode(aws_athena_workgroup.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-main" })
    error_message = "Name, tags, and a workgroup with queries must stay."
  }

  assert {
    condition     = aws_athena_workgroup.this.configuration[0].enforce_workgroup_configuration && aws_athena_workgroup.this.configuration[0].publish_cloudwatch_metrics_enabled && aws_athena_workgroup.this.configuration[0].bytes_scanned_cutoff_per_query == 107374182400 && !aws_athena_workgroup.this.configuration[0].requester_pays_enabled && aws_athena_workgroup.this.configuration[0].engine_version[0].selected_engine_version == "AUTO"
    error_message = "Nobody may change the settings, and 100 GB is the limit."
  }

  assert {
    condition     = aws_athena_workgroup.this.configuration[0].managed_query_results_configuration[0].enabled && aws_athena_workgroup.this.configuration[0].managed_query_results_configuration[0].encryption_configuration[0].kms_key == var.kms_key_arn && length(aws_athena_workgroup.this.configuration[0].result_configuration) == 0
    error_message = "AWS keeps the results, with your key."
  }

  assert {
    condition     = length(aws_athena_workgroup.this.configuration[0].identity_center_configuration) + length(aws_athena_workgroup.this.configuration[0].query_results_s3_access_grants_configuration) + length(aws_athena_named_query.this) + length(aws_athena_prepared_statement.this) + length(aws_athena_data_catalog.this) + length(aws_cloudcontrolapi_resource.capacity) + length(aws_cloudwatch_event_rule.alert) + length(output.alarm_arns) + length(output.alert_rule_arns) == 0
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.name == "shop-dev-main" && output.arn == "arn:aws:athena:eu-west-1:111122223333:workgroup/shop-dev-main" && output.id != null && length(output.saved_query_ids) + length(output.data_catalog_arns) == 0
    error_message = "The outputs must be there."
  }

  assert {
    condition     = jsonencode([for statement in jsondecode(output.user_policy_json).Statement : statement.Sid]) == jsonencode(["RunQueries", "SeeCatalogs", "FillTheConsole", "UseTables", "UseKeyOfResults"]) && one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "RunQueries"])[0] == "arn:aws:athena:eu-west-1:111122223333:workgroup/shop-dev-main" && one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "UseKeyOfResults"])[0] == var.kms_key_arn
    error_message = "Without access a user reads no table."
  }

  assert {
    condition     = jsonencode(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "UseTables"])) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:database/default"])
    error_message = "Only the catalog itself."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    tags                = { Team = "data", Name = "x" }
    enabled             = false
    force_destroy       = true
    max_scan_gb         = 0.01
    engine_version      = "Athena engine version 3"
    requester_pays      = true
    saved_queries       = { "daily sales" = { database = "sales", query = "SELECT 1", description = "One." }, other = { database = "sales", query = "SELECT 2" } }
    prepared_statements = { by_id = { query = "SELECT ?", description = "By ID." } }
    data_catalogs       = { other = { glue_catalog_id = "444455556666" }, crm = { function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:crm", description = "CRM" }, lake = { glue_catalog_id = "111122223333:s3tablescatalog/lake" } }
    capacity            = { dpus = 4, other_workgroups = ["reports"] }
    alarms              = { create = true, disabled = ["queue_seconds"], thresholds = { scanned_gb = 2 } }
    alerts              = { ended = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t", events = ["succeeded"], enabled = false }, bad = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t" } }
  }

  assert {
    condition     = aws_athena_workgroup.this.state == "DISABLED" && aws_athena_workgroup.this.force_destroy && aws_athena_workgroup.this.tags["Name"] == "shop-dev-main" && aws_athena_workgroup.this.tags["Team"] == "data" && aws_athena_workgroup.this.configuration[0].bytes_scanned_cutoff_per_query == 10737419 && aws_athena_workgroup.this.configuration[0].requester_pays_enabled && aws_athena_workgroup.this.configuration[0].engine_version[0].selected_engine_version == "Athena engine version 3"
    error_message = "The settings must reach AWS."
  }

  assert {
    condition     = aws_athena_named_query.this["daily sales"].database == "sales" && aws_athena_named_query.this["daily sales"].query == "SELECT 1" && aws_athena_named_query.this["daily sales"].description == "One." && aws_athena_named_query.this["other"].description == null && aws_athena_named_query.this["other"].workgroup == "shop-dev-main" && jsonencode(keys(output.saved_query_ids)) == jsonencode(["daily sales", "other"])
    error_message = "Saved queries belong to the workgroup."
  }

  assert {
    condition     = aws_athena_prepared_statement.this["by_id"].query_statement == "SELECT ?" && aws_athena_prepared_statement.this["by_id"].workgroup == "shop-dev-main" && aws_athena_prepared_statement.this["by_id"].description == "By ID."
    error_message = "Prepared statements too."
  }

  assert {
    condition     = jsonencode({ for name, catalog in aws_athena_data_catalog.this : name => [catalog.type, catalog.parameters] }) == jsonencode({ crm = ["LAMBDA", { function = "arn:aws:lambda:eu-west-1:111122223333:function:crm" }], lake = ["GLUE", { "catalog-id" = "111122223333:s3tablescatalog/lake" }], other = ["GLUE", { "catalog-id" = "444455556666" }] }) && aws_athena_data_catalog.this["crm"].description == "CRM" && aws_athena_data_catalog.this["other"].description == "Made by shop-dev-main." && length(output.data_catalog_arns) == 3
    error_message = "Each catalog has its type."
  }

  assert {
    condition     = aws_cloudcontrolapi_resource.capacity[0].type_name == "AWS::Athena::CapacityReservation" && jsondecode(aws_cloudcontrolapi_resource.capacity[0].desired_state).TargetDpus == 4 && jsondecode(aws_cloudcontrolapi_resource.capacity[0].desired_state).Name == "shop-dev-main" && jsonencode(jsondecode(aws_cloudcontrolapi_resource.capacity[0].desired_state).CapacityAssignmentConfiguration) == jsonencode({ CapacityAssignments = [{ WorkgroupNames = ["shop-dev-main", "reports"] }] }) && length(jsondecode(aws_cloudcontrolapi_resource.capacity[0].desired_state).Tags) == 5
    error_message = "The computers must belong to the workgroups."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["failed_queries", "scanned_gb"]) && local.alarms["scanned_gb"].threshold == 2147483648 && local.alarms["scanned_gb"].metric_queries.q1.period == 3600 && local.alarms["scanned_gb"].metric_queries.q1.expression == "SELECT SUM(ProcessedBytes) FROM \"AWS/Athena\" WHERE WorkGroup = 'shop-dev-main'" && local.alarms["failed_queries"].threshold == 10 && local.alarms["failed_queries"].metric_queries.q1.expression == "SELECT COUNT(TotalExecutionTime) FROM \"AWS/Athena\" WHERE WorkGroup = 'shop-dev-main' AND QueryState = 'FAILED'"
    error_message = "Alarms count only this workgroup."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["ended"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["bad"].state == "ENABLED" && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["ended"].event_pattern)) == jsonencode({ detail = { currentState = ["SUCCEEDED"], workgroupName = ["shop-dev-main"] }, "detail-type" = ["Athena Query State Change"], source = ["aws.athena"] }) && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["bad"].event_pattern).detail.currentState) == jsonencode(["CANCELLED", "CANCELED", "FAILED"]) && aws_cloudwatch_event_target.alert["bad"].arn == "arn:aws:sns:eu-west-1:111122223333:t" && length(output.alert_rule_arns) == 2
    error_message = "One event is enough for an alert."
  }

  assert {
    condition     = jsonencode(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "CallConnectors"])) == jsonencode(["arn:aws:lambda:eu-west-1:111122223333:function:crm"])
    error_message = "A connector is a function that the user calls."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_athena_workgroup.this.name == "shop-dev-main" && aws_athena_workgroup.this.state == "ENABLED" && !aws_athena_workgroup.this.force_destroy && jsonencode(aws_athena_workgroup.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-main" })
    error_message = "Name, tags, and a workgroup with queries must stay."
  }

  assert {
    condition     = aws_athena_workgroup.this.configuration[0].enforce_workgroup_configuration && aws_athena_workgroup.this.configuration[0].publish_cloudwatch_metrics_enabled && aws_athena_workgroup.this.configuration[0].bytes_scanned_cutoff_per_query == 107374182400 && !aws_athena_workgroup.this.configuration[0].requester_pays_enabled && aws_athena_workgroup.this.configuration[0].engine_version[0].selected_engine_version == "AUTO"
    error_message = "Nobody may change the settings, and 100 GB is the limit."
  }

  assert {
    condition     = aws_athena_workgroup.this.configuration[0].managed_query_results_configuration[0].enabled && aws_athena_workgroup.this.configuration[0].managed_query_results_configuration[0].encryption_configuration[0].kms_key == var.kms_key_arn && length(aws_athena_workgroup.this.configuration[0].result_configuration) == 0
    error_message = "AWS keeps the results, with your key."
  }

  assert {
    condition     = length(aws_athena_workgroup.this.configuration[0].identity_center_configuration) + length(aws_athena_workgroup.this.configuration[0].query_results_s3_access_grants_configuration) + length(aws_athena_named_query.this) + length(aws_athena_prepared_statement.this) + length(aws_athena_data_catalog.this) + length(aws_cloudcontrolapi_resource.capacity) + length(aws_cloudwatch_event_rule.alert) + length(output.alarm_arns) + length(output.alert_rule_arns) == 0
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.name == "shop-dev-main" && output.arn == "arn:aws:athena:eu-west-1:111122223333:workgroup/shop-dev-main" && output.id != null && length(output.saved_query_ids) + length(output.data_catalog_arns) == 0
    error_message = "The outputs must be there."
  }

  assert {
    condition     = jsonencode([for statement in jsondecode(output.user_policy_json).Statement : statement.Sid]) == jsonencode(["RunQueries", "SeeCatalogs", "FillTheConsole", "UseTables", "UseKeyOfResults"]) && one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "RunQueries"])[0] == "arn:aws:athena:eu-west-1:111122223333:workgroup/shop-dev-main" && one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "UseKeyOfResults"])[0] == var.kms_key_arn
    error_message = "Without access a user reads no table."
  }

  assert {
    condition     = jsonencode(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "UseTables"])) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:database/default"])
    error_message = "Only the catalog itself."
  }
}

run "own_bucket" {
  command   = apply
  state_key = "own"

  variables {
    results = { bucket_arn = "arn:aws:s3:::results" }
  }

  assert {
    condition     = !aws_athena_workgroup.this.configuration[0].managed_query_results_configuration[0].enabled && length(aws_athena_workgroup.this.configuration[0].managed_query_results_configuration[0].encryption_configuration) == 0 && aws_athena_workgroup.this.configuration[0].result_configuration[0].output_location == "s3://results/shop-dev-main/" && aws_athena_workgroup.this.configuration[0].result_configuration[0].expected_bucket_owner == "111122223333" && aws_athena_workgroup.this.configuration[0].result_configuration[0].encryption_configuration[0].encryption_option == "SSE_KMS" && aws_athena_workgroup.this.configuration[0].result_configuration[0].encryption_configuration[0].kms_key_arn == var.kms_key_arn
    error_message = "Results go to the bucket, with your key."
  }

  assert {
    condition     = jsonencode(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "KeepResults"])) == jsonencode(["arn:aws:s3:::results/shop-dev-main/*"]) && jsonencode(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "FindResults"])) == jsonencode(["arn:aws:s3:::results"])
    error_message = "A user may use only the folder of the workgroup."
  }

  assert {
    condition     = length(aws_athena_workgroup.this.configuration[0].identity_center_configuration) == 0 && aws_athena_workgroup.this.configuration[0].execution_role == null
    error_message = "No Identity Center."
  }
}

run "identity_center" {
  command   = apply
  state_key = "own"

  variables {
    encryption      = "aws_key"
    kms_key_arn     = null
    results         = { bucket_arn = "arn:aws:s3:::results", prefix = "q/", account_id = "444455556666" }
    identity_center = { instance_arn = "arn:aws:sso:::instance/ssoins-1234567890abcdef", role = { arn = "arn:aws:iam::111122223333:role/athena" }, access_grants = true }
  }

  assert {
    condition     = aws_athena_workgroup.this.configuration[0].identity_center_configuration[0].enable_identity_center && aws_athena_workgroup.this.configuration[0].identity_center_configuration[0].identity_center_instance_arn == "arn:aws:sso:::instance/ssoins-1234567890abcdef" && aws_athena_workgroup.this.configuration[0].execution_role == "arn:aws:iam::111122223333:role/athena" && aws_athena_workgroup.this.configuration[0].query_results_s3_access_grants_configuration[0].enable_s3_access_grants && aws_athena_workgroup.this.configuration[0].query_results_s3_access_grants_configuration[0].create_user_level_prefix && terraform_data.identity_center.output == "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    error_message = "People work with their own identity."
  }

  assert {
    condition     = aws_athena_workgroup.this.configuration[0].result_configuration[0].output_location == "s3://results/q/" && aws_athena_workgroup.this.configuration[0].result_configuration[0].expected_bucket_owner == "444455556666" && aws_athena_workgroup.this.configuration[0].result_configuration[0].encryption_configuration[0].encryption_option == "SSE_S3" && aws_athena_workgroup.this.configuration[0].result_configuration[0].encryption_configuration[0].kms_key_arn == null && length(data.aws_kms_key.this) == 0 && length([for statement in jsondecode(output.user_policy_json).Statement : statement if statement.Sid == "UseKeyOfResults"]) == 0
    error_message = "The key of AWS needs no rights."
  }
}

run "no_limit_and_aws_key" {
  command   = apply
  state_key = "none"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    max_scan_gb = null
  }

  assert {
    condition     = aws_athena_workgroup.this.configuration[0].bytes_scanned_cutoff_per_query == null && aws_athena_workgroup.this.configuration[0].managed_query_results_configuration[0].enabled && length(aws_athena_workgroup.this.configuration[0].managed_query_results_configuration[0].encryption_configuration) == 0
    error_message = "Null switches the limit off."
  }
}

run "access" {
  command   = apply
  state_key = "access"

  variables {
    access = {
      databases     = { sales = { name = "sales", tables = ["orders", "stg_*"] }, other = { name = "prices", account_id = "444455556666" } }
      table_buckets = { lake = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake", namespaces = ["gold"], kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }
      buckets       = { raw = { arn = "arn:aws:s3:::raw", prefix = "sales/", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" }, open = { arn = "arn:aws:s3:::open" } }
    }
  }

  assert {
    condition     = jsonencode(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "UseTables"])) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:catalog", "arn:aws:glue:eu-west-1:111122223333:database/default", "arn:aws:glue:eu-west-1:444455556666:catalog", "arn:aws:glue:eu-west-1:444455556666:database/prices", "arn:aws:glue:eu-west-1:444455556666:table/prices/*", "arn:aws:glue:eu-west-1:111122223333:database/sales", "arn:aws:glue:eu-west-1:111122223333:table/sales/orders", "arn:aws:glue:eu-west-1:111122223333:table/sales/stg_*", "arn:aws:glue:eu-west-1:111122223333:catalog/s3tablescatalog", "arn:aws:glue:eu-west-1:111122223333:catalog/s3tablescatalog/lake", "arn:aws:glue:eu-west-1:111122223333:database/s3tablescatalog/lake/gold", "arn:aws:glue:eu-west-1:111122223333:table/s3tablescatalog/lake/gold/*"])
    error_message = "Only the named tables."
  }

  assert {
    condition     = jsonencode(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "UseTableBuckets"])) == jsonencode(["arn:aws:s3tables:eu-west-1:111122223333:bucket/lake", "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake/table/*"]) && jsonencode(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "UseFiles"])) == jsonencode(["arn:aws:s3:::open/*", "arn:aws:s3:::raw/sales/*"]) && jsonencode(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "FindFiles"])) == jsonencode(["arn:aws:s3:::open", "arn:aws:s3:::raw"])
    error_message = "Only the named buckets."
  }

  assert {
    condition     = jsonencode(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Action if statement.Sid == "UseFiles"])) == jsonencode(["s3:GetObject"]) && length([for action in one([for statement in jsondecode(output.user_policy_json).Statement : statement.Action if statement.Sid == "UseTables"]) : action if can(regex("Create|Update|Delete|Put", action))]) == 0 && !contains(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Action if statement.Sid == "UseTableBuckets"]), "s3tables:PutTableData") && jsonencode(one([for statement in jsondecode(output.user_policy_json).Statement : statement if statement.Sid == "UseKeysOfData"])) == jsonencode({ Action = ["kms:Decrypt"], Condition = { StringEquals = { "kms:ViaService" = "s3.eu-west-1.amazonaws.com" } }, Effect = "Allow", Resource = ["arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"], Sid = "UseKeysOfData" })
    error_message = "A user only reads."
  }

  assert {
    condition     = contains(one([for statement in jsondecode(output.writer_policy_json).Statement : statement.Action if statement.Sid == "UseFiles"]), "s3:PutObject") && contains(one([for statement in jsondecode(output.writer_policy_json).Statement : statement.Action if statement.Sid == "UseTables"]), "glue:CreateTable") && contains(one([for statement in jsondecode(output.writer_policy_json).Statement : statement.Action if statement.Sid == "UseTableBuckets"]), "s3tables:PutTableData") && jsonencode(one([for statement in jsondecode(output.writer_policy_json).Statement : statement.Action if statement.Sid == "UseKeysOfData"])) == jsonencode(["kms:Decrypt", "kms:GenerateDataKey"]) && !contains(one([for statement in jsondecode(output.writer_policy_json).Statement : statement.Action if statement.Sid == "UseTables"]), "glue:DeleteTable")
    error_message = "A writer also writes, but deletes no table."
  }

  assert {
    condition     = length([for statement in jsondecode(output.user_policy_json).Statement : statement if statement.Sid == "AskLakeFormation"]) == 0
    error_message = "Lake Formation is off."
  }
}

run "lake_formation" {
  command   = apply
  state_key = "access"

  variables {
    access = { table_buckets = { lake = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } }, lake_formation = true }
  }

  assert {
    condition     = jsonencode([for statement in jsondecode(output.writer_policy_json).Statement : statement.Sid]) == jsonencode(["RunQueries", "SeeCatalogs", "FillTheConsole", "UseTables", "UseKeyOfResults", "AskLakeFormation"]) && jsonencode(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Action if statement.Sid == "AskLakeFormation"])) == jsonencode(["lakeformation:GetDataAccess"]) && contains(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "UseTables"]), "arn:aws:glue:eu-west-1:111122223333:database/s3tablescatalog/lake/*")
    error_message = "Lake Formation gives the access, not IAM."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    results             = null
    identity_center     = null
    capacity            = null
    enabled             = null
    force_destroy       = null
    engine_version      = null
    requester_pays      = null
    saved_queries       = null
    prepared_statements = null
    data_catalogs       = null
    access              = { databases = { a = { name = "a", tables = null, account_id = null } }, table_buckets = null, buckets = { b = { arn = "arn:aws:s3:::bbb", prefix = null, kms_key_arn = null } }, lake_formation = null }
    alarms              = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts              = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t", events = null, enabled = null } }
  }

  assert {
    condition     = contains(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "UseTables"]), "arn:aws:glue:eu-west-1:111122223333:table/a/*") && one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "UseFiles"])[0] == "arn:aws:s3:::bbb/*" && length(output.alarm_arns) == 0 && aws_cloudwatch_event_rule.alert["a"].state == "ENABLED" && aws_athena_workgroup.this.state == "ENABLED"
    error_message = "Null must be the same as not set."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    access      = { databases = { a = { name = "a" } }, buckets = { b = { arn = "arn:aws-cn:s3:::bbb", kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } } }
  }

  assert {
    condition     = contains(one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "UseTables"]), "arn:aws-cn:glue:cn-north-1:111122223333:table/a/*") && one([for statement in jsondecode(output.user_policy_json).Statement : statement if statement.Sid == "UseKeysOfData"]).Condition.StringEquals["kms:ViaService"] == "s3.cn-north-1.amazonaws.com.cn" && one([for statement in jsondecode(output.user_policy_json).Statement : statement.Resource if statement.Sid == "SeeCatalogs"])[0] == "arn:aws-cn:athena:cn-north-1:111122223333:datacatalog/*"
    error_message = "ARNs must have the right partition."
  }
}

run "disabled_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "PendingDeletion", enabled = false, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "signing_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "SIGN_VERIFY", key_spec = "RSA_2048", key_manager = "CUSTOMER" }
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

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(128) : "a"])
  }

  expect_failures = [var.name]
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

run "encryption_fails" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "kms_key_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "max_scan_low_fails" {
  command = plan

  variables {
    max_scan_gb = 0.009
  }

  expect_failures = [var.max_scan_gb]
}

run "max_scan_high_fails" {
  command = plan

  variables {
    max_scan_gb = 1000001
  }

  expect_failures = [var.max_scan_gb]
}

run "engine_old_fails" {
  command = plan

  variables {
    engine_version = "Athena engine version 2"
  }

  expect_failures = [var.engine_version]
}

run "engine_preview_fails" {
  command = plan

  variables {
    engine_version = "DuckDB"
  }

  expect_failures = [var.engine_version]
}

run "results_bucket_fails" {
  command = plan

  variables {
    results = { bucket_arn = "x" }
  }

  expect_failures = [var.results]
}

run "results_prefix_fails" {
  command = plan

  variables {
    results = { bucket_arn = "arn:aws:s3:::results", prefix = "a" }
  }

  expect_failures = [var.results]
}

run "results_prefix_start_fails" {
  command = plan

  variables {
    results = { bucket_arn = "arn:aws:s3:::results", prefix = "/a/" }
  }

  expect_failures = [var.results]
}

run "results_account_fails" {
  command = plan

  variables {
    results = { bucket_arn = "arn:aws:s3:::results", account_id = "1" }
  }

  expect_failures = [var.results]
}

run "identity_center_arn_fails" {
  command = plan

  variables {
    results         = { bucket_arn = "arn:aws:s3:::results" }
    identity_center = { instance_arn = "x", role = { arn = "arn:aws:iam::111122223333:role/a" } }
  }

  expect_failures = [var.identity_center]
}

run "identity_center_role_fails" {
  command = plan

  variables {
    results         = { bucket_arn = "arn:aws:s3:::results" }
    identity_center = { instance_arn = "arn:aws:sso:::instance/ssoins-1234567890abcdef", role = { arn = "x" } }
  }

  expect_failures = [var.identity_center]
}

run "identity_center_results_fails" {
  command = plan

  variables {
    identity_center = { instance_arn = "arn:aws:sso:::instance/ssoins-1234567890abcdef", role = { arn = "arn:aws:iam::111122223333:role/a" } }
  }

  expect_failures = [var.identity_center]
}

run "saved_query_name_fails" {
  command = plan

  variables {
    saved_queries = { "a/b" = { database = "a", query = "SELECT 1" } }
  }

  expect_failures = [var.saved_queries]
}

run "saved_query_empty_fails" {
  command = plan

  variables {
    saved_queries = { a = { database = "a", query = "" } }
  }

  expect_failures = [var.saved_queries]
}

run "statement_name_fails" {
  command = plan

  variables {
    prepared_statements = { "1a" = { query = "SELECT 1" } }
  }

  expect_failures = [var.prepared_statements]
}

run "statement_empty_fails" {
  command = plan

  variables {
    prepared_statements = { ab = { query = "" } }
  }

  expect_failures = [var.prepared_statements]
}

run "catalog_none_fails" {
  command = plan

  variables {
    data_catalogs = { a = {} }
  }

  expect_failures = [var.data_catalogs]
}

run "catalog_two_fails" {
  command = plan

  variables {
    data_catalogs = { a = { glue_catalog_id = "444455556666", function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:crm" } }
  }

  expect_failures = [var.data_catalogs]
}

run "catalog_name_fails" {
  command = plan

  variables {
    data_catalogs = { AwsDataCatalog = { glue_catalog_id = "444455556666" } }
  }

  expect_failures = [var.data_catalogs]
}

run "catalog_id_fails" {
  command = plan

  variables {
    data_catalogs = { a = { glue_catalog_id = "x" } }
  }

  expect_failures = [var.data_catalogs]
}

run "catalog_function_fails" {
  command = plan

  variables {
    data_catalogs = { a = { function_arn = "x" } }
  }

  expect_failures = [var.data_catalogs]
}

run "access_database_fails" {
  command = plan

  variables {
    access = { databases = { a = { name = "A" } } }
  }

  expect_failures = [var.access]
}

run "access_tables_fails" {
  command = plan

  variables {
    access = { databases = { a = { name = "a", tables = [] } } }
  }

  expect_failures = [var.access]
}

run "access_account_fails" {
  command = plan

  variables {
    access = { databases = { a = { name = "a", account_id = "1" } } }
  }

  expect_failures = [var.access]
}

run "access_table_bucket_fails" {
  command = plan

  variables {
    access = { table_buckets = { a = { arn = "arn:aws:s3:::x" } } }
  }

  expect_failures = [var.access]
}

run "access_namespace_fails" {
  command = plan

  variables {
    access = { table_buckets = { a = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake", namespaces = ["A"] } } }
  }

  expect_failures = [var.access]
}

run "access_bucket_fails" {
  command = plan

  variables {
    access = { buckets = { a = { arn = "x" } } }
  }

  expect_failures = [var.access]
}

run "access_prefix_fails" {
  command = plan

  variables {
    access = { buckets = { a = { arn = "arn:aws:s3:::raw", prefix = "/a" } } }
  }

  expect_failures = [var.access]
}

run "access_key_fails" {
  command = plan

  variables {
    access = { buckets = { a = { arn = "arn:aws:s3:::raw", kms_key_arn = "alias/x" } } }
  }

  expect_failures = [var.access]
}

run "capacity_low_fails" {
  command = plan

  variables {
    capacity = { dpus = 3 }
  }

  expect_failures = [var.capacity]
}

run "capacity_high_fails" {
  command = plan

  variables {
    capacity = { dpus = 1001 }
  }

  expect_failures = [var.capacity]
}

run "capacity_names_fails" {
  command = plan

  variables {
    capacity = { dpus = 4, other_workgroups = ["a b"] }
  }

  expect_failures = [var.capacity]
}

run "capacity_count_fails" {
  command = plan

  variables {
    capacity = { dpus = 4, other_workgroups = [for index in range(20) : "w${index}"] }
  }

  expect_failures = [var.capacity]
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
    alarms = { thresholds = { scanned_gb = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alerts_label_fails" {
  command = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_topic_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_none_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "alerts_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:t", events = ["running"] } }
  }

  expect_failures = [var.alerts]
}
