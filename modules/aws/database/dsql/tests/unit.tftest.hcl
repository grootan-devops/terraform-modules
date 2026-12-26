variables {
  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      aws_account_id = "111122223333"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_state      = "Enabled"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_dsql_cluster" {
    defaults = {
      identifier                = "abcde1f234ghijklmnop5qr6st"
      arn                       = "arn:aws:dsql:us-east-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st"
      vpc_endpoint_service_name = "com.amazonaws.us-east-1.dsql-fnh4"
    }
  }

  mock_resource "aws_dsql_stream" {
    defaults = {
      stream_identifier = "zyxwv1u234tsrqponmlk5ji6hg"
      arn               = "arn:aws:dsql:us-east-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st/stream/zyxwv1u234tsrqponmlk5ji6hg"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "other_partition"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_dsql_cluster" {
    defaults = {
      identifier                = "abcde1f234ghijklmnop5qr6st"
      arn                       = "arn:aws-cn:dsql:cn-north-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st"
      vpc_endpoint_service_name = "com.amazonaws.cn-north-1.dsql-fnh4"
    }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_dsql_cluster.this.deletion_protection_enabled && !aws_dsql_cluster.this.force_destroy && aws_dsql_cluster.this.kms_encryption_key == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && length(aws_dsql_cluster.this.multi_region_properties) == 0
    error_message = "One Region, deletion protection and your key by default."
  }

  assert {
    condition     = aws_dsql_cluster.this.tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-orders", ManagedBy = "Terraform" })
    error_message = "The cluster must have the governance tags."
  }

  assert {
    condition     = aws_dsql_cluster_policy.this[0].identifier == "abcde1f234ghijklmnop5qr6st" && !aws_dsql_cluster_policy.this[0].bypass_policy_lockout_safety_check
    error_message = "The cluster must have a policy, and AWS must check that nobody is locked out."
  }

  assert {
    condition = jsondecode(aws_dsql_cluster_policy.this[0].policy) == {
      Version = "2012-10-17"
      Statement = [{
        Sid       = "DenyConnectionsFromOutside"
        Effect    = "Deny"
        Principal = { AWS = "*" }
        Action    = ["dsql:DbConnect", "dsql:DbConnectAdmin"]
        Resource  = "*"
        Condition = { Null = { "aws:SourceVpc" = ["true"] } }
      }]
    }
    error_message = "By default nobody may connect from the internet."
  }

  assert {
    condition     = length(aws_dsql_cluster_peering.this) == 0 && length(aws_dsql_stream.this) == 0 && length(module.role) == 0 && length(aws_backup_selection.this) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(output.alarm_arns) == 0 && output.role_arn == null && length(output.stream_arns) == 0
    error_message = "Everything else must be off."
  }

  assert {
    condition     = output.id == "abcde1f234ghijklmnop5qr6st" && output.arn == "arn:aws:dsql:us-east-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st" && output.port == 5432 && output.vpc_endpoint_service_name == "com.amazonaws.us-east-1.dsql-fnh4"
    error_message = "The outputs must name the cluster."
  }

  assert {
    condition     = output.endpoint == "abcde1f234ghijklmnop5qr6st.dsql.us-east-1.on.aws" && output.private_endpoint == "abcde1f234ghijklmnop5qr6st.dsql-fnh4.us-east-1.on.aws"
    error_message = "Both host names must have the form of the AWS docs."
  }

  assert {
    condition = jsondecode(output.connect_policy_json) == {
      Version   = "2012-10-17"
      Statement = [{ Sid = "Connect", Effect = "Allow", Action = ["dsql:DbConnect"], Resource = "arn:aws:dsql:us-east-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st" }]
    }
    error_message = "The policy for apps must not allow admin."
  }

  assert {
    condition = jsondecode(output.admin_connect_policy_json) == {
      Version   = "2012-10-17"
      Statement = [{ Sid = "ConnectAsAdmin", Effect = "Allow", Action = ["dsql:DbConnectAdmin"], Resource = "arn:aws:dsql:us-east-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st" }]
    }
    error_message = "The policy for admin must be separate."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                     = null
    encryption               = null
    deletion_protection      = null
    witness_region           = null
    peer                     = null
    public_access            = null
    vpc_ids                  = null
    policy_statements        = null
    streams                  = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    backup                   = null
    alarms                   = null
    alerts                   = null
  }

  assert {
    condition     = aws_dsql_cluster.this.deletion_protection_enabled && length(aws_dsql_cluster_policy.this) == 1 && length(module.role) == 0 && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  variables {
    streams           = { search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes", kms_key_arn = null } }
    policy_statements = { DenyAdmin = { effect = "Deny", actions = ["dsql:DbConnectAdmin"], principals = ["arn:aws:iam::111122223333:role/app"], conditions = null } }
    alarms            = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts            = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = null, enabled = null } }
  }

  assert {
    condition     = [for statement in local.role_statements : statement.Sid] == ["WriteToKinesis"] && length(jsondecode(aws_dsql_cluster_policy.this[0].policy).Statement) == 2 && aws_cloudwatch_event_rule.alert["team"].state == "ENABLED" && length(output.alarm_arns) == 0
    error_message = "null fields must use the defaults."
  }
}

run "aws_key" {
  command   = apply
  state_key = "key"

  variables {
    encryption          = "aws_key"
    kms_key_arn         = null
    deletion_protection = false
  }

  assert {
    condition     = aws_dsql_cluster.this.kms_encryption_key == "AWS_OWNED_KMS_KEY" && aws_dsql_cluster.this.deletion_protection_enabled && aws_dsql_cluster.this.force_destroy && length(data.aws_kms_key.this) == 0
    error_message = "aws_key must use the key that AWS owns, and false must let Terraform delete a cluster that stays protected in AWS."
  }
}

run "back_to_customer_key" {
  command   = apply
  state_key = "key"

  assert {
    condition     = aws_dsql_cluster.this.kms_encryption_key == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && output.id == run.aws_key.id && !aws_dsql_cluster.this.force_destroy
    error_message = "The key and the protection must change in place."
  }
}

run "vpcs_and_own_statements" {
  command   = apply
  state_key = "policy"

  variables {
    vpc_ids = ["vpc-0b1b2c3d4e5f60001", "vpc-0a1b2c3d4e5f60001"]
    policy_statements = {
      AppMayConnect = {
        effect     = "Allow"
        actions    = ["dsql:DbConnect"]
        principals = ["arn:aws:iam::111122223333:role/app"]
      }
      OnlyMigrationsAsAdmin = {
        effect     = "Deny"
        actions    = ["dsql:DbConnectAdmin"]
        principals = ["*"]
        conditions = [
          { test = "StringNotEquals", variable = "aws:PrincipalArn", values = ["arn:aws:iam::111122223333:role/migrations"] },
          { test = "StringNotEquals", variable = "aws:PrincipalAccount", values = ["444455556666"] },
          { test = "Bool", variable = "aws:PrincipalIsAWSService", values = ["false"] },
        ]
      }
    }
  }

  assert {
    condition = jsondecode(aws_dsql_cluster_policy.this[0].policy).Statement == [
      {
        Sid       = "DenyConnectionsFromOutside"
        Effect    = "Deny"
        Principal = { AWS = "*" }
        Action    = ["dsql:DbConnect", "dsql:DbConnectAdmin"]
        Resource  = "*"
        Condition = { StringNotEquals = { "aws:SourceVpc" = ["vpc-0a1b2c3d4e5f60001", "vpc-0b1b2c3d4e5f60001"] } }
      },
      {
        Sid       = "AppMayConnect"
        Effect    = "Allow"
        Principal = { AWS = ["arn:aws:iam::111122223333:role/app"] }
        Action    = ["dsql:DbConnect"]
        Resource  = "*"
      },
      {
        Sid       = "OnlyMigrationsAsAdmin"
        Effect    = "Deny"
        Principal = { AWS = ["*"] }
        Action    = ["dsql:DbConnectAdmin"]
        Resource  = "*"
        Condition = {
          StringNotEquals = { "aws:PrincipalArn" = ["arn:aws:iam::111122223333:role/migrations"], "aws:PrincipalAccount" = ["444455556666"] }
          Bool            = { "aws:PrincipalIsAWSService" = ["false"] }
        }
      },
    ]
    error_message = "Only the named VPCs, and your own statements after it."
  }
}

run "public" {
  command   = apply
  state_key = "policy"

  variables {
    public_access = true
  }

  assert {
    condition     = length(aws_dsql_cluster_policy.this) == 0 && output.id == run.vpcs_and_own_statements.id
    error_message = "public_access must remove the policy and keep the cluster."
  }
}

run "public_with_own_statement" {
  command = apply

  variables {
    public_access     = true
    policy_statements = { NoAdmin = { effect = "Deny", actions = ["dsql:DbConnect*"], principals = ["arn:aws:iam::444455556666:user/old"] } }
  }

  assert {
    condition     = one(jsondecode(aws_dsql_cluster_policy.this[0].policy).Statement).Sid == "NoAdmin"
    error_message = "Own statements must work without the network rule."
  }
}

run "two_regions" {
  command   = apply
  state_key = "two_regions"

  variables {
    witness_region = "us-west-2"
    peer           = { arn = "arn:aws:dsql:us-east-2:111122223333:cluster/fghij1f234ghijklmnop5qr6st" }
    streams        = { search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes" } }
  }

  assert {
    condition     = aws_dsql_cluster.this.multi_region_properties[0].witness_region == "us-west-2" && aws_dsql_cluster_peering.this[0].identifier == "abcde1f234ghijklmnop5qr6st" && aws_dsql_cluster_peering.this[0].witness_region == "us-west-2" && aws_dsql_cluster_peering.this[0].clusters == toset(["arn:aws:dsql:us-east-2:111122223333:cluster/fghij1f234ghijklmnop5qr6st"])
    error_message = "The cluster must be connected with the other Region."
  }
}

run "waiting_for_peer" {
  command   = apply
  state_key = "waiting_for_peer"

  variables {
    witness_region = "us-west-2"
  }

  assert {
    condition     = aws_dsql_cluster.this.multi_region_properties[0].witness_region == "us-west-2" && length(aws_dsql_cluster_peering.this) == 0
    error_message = "A cluster may wait for the other Region."
  }
}

run "options_on" {
  command   = apply
  state_key = "options"

  variables {
    tags = { Team = "orders", Name = "wrong" }

    streams = {
      search      = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/search", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" }
      data-lake-1 = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/lake" }
    }

    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/company-baseline"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/company-boundary"
    backup                   = { plan_id = "33333333-3333-4333-8333-333333333333", role_arn = "arn:aws:iam::111122223333:role/aws-backup" }

    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
      disabled      = ["data-lake-1_lag"]
      thresholds    = { conflicts = 5, connections = 500, dpu = 1000, query_timeouts = 2, storage = 100, search_lag = 30 }
    }

    alerts = {
      team   = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" }
      audit  = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-audit", events = ["changed"] }
      paused = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-audit", enabled = false }
    }
  }

  assert {
    condition     = aws_dsql_stream.this["search"].cluster_identifier == "abcde1f234ghijklmnop5qr6st" && aws_dsql_stream.this["search"].format == "JSON" && aws_dsql_stream.this["search"].ordering == "UNORDERED" && aws_dsql_stream.this["search"].target_definition[0].kinesis[0].stream_arn == "arn:aws:kinesis:us-east-1:111122223333:stream/search" && aws_dsql_stream.this["search"].target_definition[0].kinesis[0].role_arn == "arn:aws:iam::111122223333:role/mocked" && aws_dsql_stream.this["search"].tags["Name"] == "shop-prod-orders-search"
    error_message = "The stream must write to Kinesis with the role of the module."
  }

  assert {
    condition     = module.role[0].name == "shop-prod-orders-dsql-streams-us-east-1" && output.role_arn == "arn:aws:iam::111122223333:role/mocked" && join(",", keys(output.stream_arns)) == "data-lake-1,search"
    error_message = "One role must serve all streams."
  }

  assert {
    condition = jsonencode(local.role_statements) == jsonencode([
      {
        Sid      = "WriteToKinesis"
        Effect   = "Allow"
        Action   = ["kinesis:PutRecord", "kinesis:PutRecords"]
        Resource = ["arn:aws:kinesis:us-east-1:111122223333:stream/lake", "arn:aws:kinesis:us-east-1:111122223333:stream/search"]
      },
      {
        Sid       = "EncryptStream2"
        Effect    = "Allow"
        Action    = ["kms:GenerateDataKey"]
        Resource  = ["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"]
        Condition = { StringEquals = { "kms:EncryptionContext:aws:kinesis:arn" = "arn:aws:kinesis:us-east-1:111122223333:stream/search", "kms:ViaService" = "kinesis.us-east-1.amazonaws.com" } }
      },
    ])
    error_message = "The role may write to these streams, and use the key of a stream only for it."
  }

  assert {
    condition     = aws_backup_selection.this[0].name == "shop-prod-orders-dsql" && aws_backup_selection.this[0].plan_id == "33333333-3333-4333-8333-333333333333" && aws_backup_selection.this[0].iam_role_arn == "arn:aws:iam::111122223333:role/aws-backup" && one(aws_backup_selection.this[0].resources) == "arn:aws:dsql:us-east-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st"
    error_message = "Only this cluster must join your backup plan."
  }

  assert {
    condition = {
      for key, alarm in local.alarms : key => [alarm.metric_name, alarm.statistic, alarm.threshold, alarm.period, alarm.evaluation_periods] if key != "conflicts"
      } == {
      connections          = ["ClusterConnectionCount", "Maximum", 500, 300, 3]
      dpu                  = ["TotalDPU", "Sum", 1000, 3600, 1]
      query_timeouts       = ["QueryTimeouts", "Sum", 2, 300, 1]
      storage              = ["ClusterStorageSize", "Maximum", 107374182400, 3600, 1]
      search_impaired      = ["IsImpaired", "Maximum", 0, 60, 1]
      search_lag           = ["BehindSourceLag", "Average", 30000, 60, 5]
      data-lake-1_impaired = ["IsImpaired", "Maximum", 0, 60, 1]
    }
    error_message = "Each alarm must use its metric, with GiB as bytes and seconds as milliseconds."
  }

  assert {
    condition     = local.alarms["conflicts"].threshold == 5 && local.alarms["conflicts"].metric_queries["percent"].expression == "100 * part / total" && local.alarms["conflicts"].metric_queries["part"].metric_name == "OccConflicts" && local.alarms["conflicts"].metric_queries["total"].metric_name == "TotalTransactions" && local.alarms["conflicts"].metric_queries["total"].dimensions["ClusterId"] == "abcde1f234ghijklmnop5qr6st"
    error_message = "Conflicts must be a percent of all transactions."
  }

  assert {
    condition     = jsonencode(local.alarms["dpu"].dimensions) == jsonencode({ ClusterId = "abcde1f234ghijklmnop5qr6st" }) && jsonencode(local.alarms["search_lag"].dimensions) == jsonencode({ ClusterId = "abcde1f234ghijklmnop5qr6st", StreamId = "zyxwv1u234tsrqponmlk5ji6hg" }) && length(output.alarm_arns) == 8
    error_message = "Every alarm must name this cluster or stream."
  }

  assert {
    condition = jsondecode(aws_cloudwatch_event_rule.alert["team"].event_pattern) == {
      source        = ["aws.dsql"]
      "detail-type" = ["AWS API Call via CloudTrail"]
      detail = {
        eventSource = ["dsql.amazonaws.com"]
        eventName   = ["DeleteCluster", "DeleteClusterPolicy", "DeleteStream", "PutClusterPolicy"]
        errorCode   = [{ exists = false }]
        "$or" = [
          { requestParameters = { identifier = ["abcde1f234ghijklmnop5qr6st"] } },
          { requestParameters = { clusterIdentifier = ["abcde1f234ghijklmnop5qr6st"] } },
          { resources = { ARN = ["arn:aws:dsql:us-east-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st"] } },
        ]
      }
    }
    error_message = "The rule must match only events of this cluster."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["audit"].event_pattern).detail.eventName == ["UpdateCluster"] && aws_cloudwatch_event_rule.alert["paused"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["team"].name == "shop-prod-orders-dsql-team" && aws_cloudwatch_event_rule.alert["team"].event_bus_name == "default" && aws_cloudwatch_event_target.alert["audit"].arn == "arn:aws:sns:us-east-1:111122223333:shop-prod-audit" && aws_cloudwatch_event_target.alert["audit"].rule == "shop-prod-orders-dsql-audit"
    error_message = "Each alert must have its events, state and topic."
  }

  assert {
    condition     = aws_dsql_cluster.this.tags["Team"] == "orders" && aws_dsql_cluster.this.tags["Name"] == "shop-prod-orders"
    error_message = "The governance tags must win."
  }
}

run "options_off" {
  command   = apply
  state_key = "options"

  assert {
    condition     = output.id == run.options_on.id && length(aws_dsql_stream.this) == 0 && length(module.role) == 0 && length(aws_backup_selection.this) == 0 && length(output.alarm_arns) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_cloudwatch_event_target.alert) == 0
    error_message = "Turning the options off must keep the cluster and remove the rest."
  }
}

run "default_alarms" {
  command   = apply
  state_key = "default_alarms"

  variables {
    streams = { search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes" } }
    alarms  = { create = true, disabled = ["dpu"], thresholds = { dpu = 10 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["connections", "query_timeouts", "search_impaired", "search_lag", "storage"]) && local.alarms["storage"].threshold == 8796093022208 && local.alarms["search_impaired"].treat_missing_data == "breaching" && local.alarms["search_lag"].treat_missing_data == "notBreaching"
    error_message = "disabled must win, alarms without a default need a threshold, and a lost stream sends no data."
  }
}

run "own_role" {
  command = apply

  variables {
    streams = { search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes" } }
    role    = { arn = "arn:aws:iam::111122223333:role/service-role/changes" }
  }

  assert {
    condition     = length(module.role) == 0 && aws_dsql_stream.this["search"].target_definition[0].kinesis[0].role_arn == "arn:aws:iam::111122223333:role/service-role/changes" && output.role_arn == "arn:aws:iam::111122223333:role/service-role/changes"
    error_message = "An own role must replace the role of the module."
  }
}

run "witness_region_later" {
  command   = plan
  state_key = "default_alarms"

  variables {
    witness_region = "us-west-2"
  }

  expect_failures = [aws_dsql_cluster.this]
}

run "witness_region_changed" {
  command   = plan
  state_key = "waiting_for_peer"

  variables {
    witness_region = "ca-central-1"
  }

  expect_failures = [aws_dsql_cluster.this]
}

run "witness_region_removed" {
  command   = plan
  state_key = "waiting_for_peer"

  expect_failures = [aws_dsql_cluster.this]
}

run "nobody_is_admin" {
  command = apply

  variables {
    policy_statements = { NobodyIsAdmin = { effect = "Deny", actions = ["dsql:DbConnectAdmin"], principals = ["*"] } }
  }

  assert {
    condition     = jsondecode(aws_dsql_cluster_policy.this[0].policy).Statement[1].Sid == "NobodyIsAdmin" && !can(jsondecode(aws_dsql_cluster_policy.this[0].policy).Statement[1].Condition)
    error_message = "A Deny of one action for everybody must work without a condition."
  }
}

run "longest_name" {
  command = apply

  variables {
    name   = "a2345678901234567890123456789012345678901234567890123456789012345678901234567890123456789"
    backup = { plan_id = "33333333-3333-4333-8333-333333333333", role_arn = "arn:aws:iam::111122223333:role/aws-backup" }
  }

  assert {
    condition     = length(aws_backup_selection.this[0].name) == 50 && endswith(aws_backup_selection.this[0].name, "-dsql") && length(aws_dsql_cluster.this.tags["Name"]) == 99
    error_message = "The name for AWS Backup must be cut to 50 characters, with a hash."
  }
}

run "other_partition" {
  command   = apply
  state_key = "other_partition"

  providers = { aws = aws.other_partition }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    streams     = { search = { kinesis_stream_arn = "arn:aws-cn:kinesis:cn-north-1:111122223333:stream/changes", kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
  }

  assert {
    condition     = local.role_statements[1].Condition.StringEquals["kms:ViaService"] == "kinesis.cn-north-1.amazonaws.com.cn"
    error_message = "The policies must use the partition of the provider."
  }
}

run "bad_application" {
  command   = plan
  state_key = "bad"

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "bad_environment" {
  command   = plan
  state_key = "bad"

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "bad_name" {
  command   = plan
  state_key = "bad"

  variables {
    name = "orders-"
  }

  expect_failures = [var.name]
}

run "bad_name_too_long" {
  command   = plan
  state_key = "bad"

  variables {
    name = "a23456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123"
  }

  expect_failures = [var.name]
}

run "bad_tags_count" {
  command   = plan
  state_key = "bad"

  variables {
    tags = { for number in range(47) : "key${number}" => "value" }
  }

  expect_failures = [var.tags]
}

run "bad_tags_reserved" {
  command   = plan
  state_key = "bad"

  variables {
    tags = { "AWS:team" = "orders" }
  }

  expect_failures = [var.tags]
}

run "bad_encryption" {
  command   = plan
  state_key = "bad"

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "bad_kms_key_id" {
  command   = plan
  state_key = "bad"

  variables {
    kms_key_arn = "11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_kms_key_missing" {
  command   = plan
  state_key = "bad"

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_kms_key_with_aws_key" {
  command   = plan
  state_key = "bad"

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_kms_key_of_other_region" {
  command   = plan
  state_key = "bad"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-2:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "bad_witness_region" {
  command   = plan
  state_key = "bad"

  variables {
    witness_region = "Oregon"
  }

  expect_failures = [var.witness_region]
}

run "bad_witness_is_own_region" {
  command   = plan
  state_key = "bad"

  variables {
    witness_region = "us-east-1"
  }

  expect_failures = [aws_dsql_cluster.this]
}

run "bad_peer_format" {
  command   = plan
  state_key = "bad"

  variables {
    witness_region = "us-west-2"
    peer           = { arn = "abcde1f234ghijklmnop5qr6st" }
  }

  expect_failures = [var.peer]
}

run "bad_peer_without_witness" {
  command   = plan
  state_key = "bad"

  variables {
    peer = { arn = "arn:aws:dsql:us-east-2:111122223333:cluster/fghij1f234ghijklmnop5qr6st" }
  }

  expect_failures = [var.peer]
}

run "bad_peer_in_witness_region" {
  command   = plan
  state_key = "bad"

  variables {
    witness_region = "us-west-2"
    peer           = { arn = "arn:aws:dsql:us-west-2:111122223333:cluster/fghij1f234ghijklmnop5qr6st" }
  }

  expect_failures = [var.peer]
}

run "bad_peer_in_own_region" {
  command   = plan
  state_key = "bad"

  variables {
    witness_region = "us-west-2"
    peer           = { arn = "arn:aws:dsql:us-east-1:111122223333:cluster/fghij1f234ghijklmnop5qr6st" }
  }

  expect_failures = [aws_dsql_cluster_peering.this]
}

run "bad_vpc_id" {
  command   = plan
  state_key = "bad"

  variables {
    vpc_ids = ["main"]
  }

  expect_failures = [var.vpc_ids]
}

run "bad_vpc_ids_with_public_access" {
  command   = plan
  state_key = "bad"

  variables {
    vpc_ids       = ["vpc-0a1b2c3d4e5f60001"]
    public_access = true
  }

  expect_failures = [var.vpc_ids]
}

run "bad_statement_label" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { DenyConnectionsFromOutside = { effect = "Deny", actions = ["dsql:DbConnect"], principals = ["arn:aws:iam::111122223333:role/app"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_effect" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { App = { effect = "allow", actions = ["dsql:DbConnect"], principals = ["arn:aws:iam::111122223333:role/app"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_action" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { App = { effect = "Allow", actions = ["dsql:*"], principals = ["arn:aws:iam::111122223333:role/app"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_principal" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { App = { effect = "Allow", actions = ["dsql:DbConnect"], principals = ["lambda.amazonaws.com"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_condition_twice" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { App = { effect = "Deny", actions = ["dsql:DbConnect"], principals = ["*"], conditions = [{ test = "StringEquals", variable = "aws:SourceVpc", values = ["vpc-1"] }, { test = "StringEquals", variable = "AWS:SourceVpc", values = ["vpc-2"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_allow_everybody" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { App = { effect = "Allow", actions = ["dsql:DbConnect"], principals = ["*"], conditions = [{ test = "Bool", variable = "aws:SecureTransport", values = ["true"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_deny_everybody" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { App = { effect = "Deny", actions = ["dsql:*"], principals = ["*"] } }
  }

  expect_failures = [var.policy_statements]
}

run "bad_statement_other_account" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { App = { effect = "Allow", actions = ["dsql:DbConnect"], principals = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [aws_dsql_cluster_policy.this]
}

run "bad_policy_too_long" {
  command   = plan
  state_key = "bad"

  variables {
    policy_statements = { for number in range(100) : "Statement${number}" => { effect = "Deny", actions = ["dsql:DbConnect"], principals = ["arn:aws:iam::111122223333:role/a-long-name-of-a-role-that-may-not-connect-to-this-database-${number}", "arn:aws:iam::111122223333:role/another-long-name-of-a-role-that-may-not-connect-${number}"] } }
  }

  expect_failures = [aws_dsql_cluster_policy.this]
}

run "bad_stream_label" {
  command   = plan
  state_key = "bad"

  variables {
    streams = { Search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes" } }
  }

  expect_failures = [var.streams]
}

run "bad_too_many_streams" {
  command   = plan
  state_key = "bad"

  variables {
    streams = { for number in range(6) : "stream${number}" => { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes" } }
  }

  expect_failures = [var.streams]
}

run "bad_stream_arn" {
  command   = plan
  state_key = "bad"

  variables {
    streams = { search = { kinesis_stream_arn = "changes" } }
  }

  expect_failures = [var.streams]
}

run "bad_stream_key" {
  command   = plan
  state_key = "bad"

  variables {
    streams = { search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes", kms_key_arn = "alias/aws/kinesis" } }
  }

  expect_failures = [var.streams]
}

run "bad_stream_without_peer" {
  command   = plan
  state_key = "bad"

  variables {
    witness_region = "us-west-2"
    streams        = { search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes" } }
  }

  expect_failures = [var.streams]
}

run "bad_stream_in_other_region" {
  command   = plan
  state_key = "bad"

  variables {
    streams = { search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-2:111122223333:stream/changes" } }
  }

  expect_failures = [aws_dsql_stream.this]
}

run "bad_stream_in_other_account" {
  command   = plan
  state_key = "bad"

  variables {
    streams = { search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:444455556666:stream/changes" } }
  }

  expect_failures = [aws_dsql_stream.this]
}

run "bad_role" {
  command   = plan
  state_key = "bad"

  variables {
    streams = { search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes" } }
    role    = { arn = "changes" }
  }

  expect_failures = [var.role]
}

run "bad_role_with_policies" {
  command   = plan
  state_key = "bad"

  variables {
    streams             = { search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes" } }
    role                = { arn = "arn:aws:iam::111122223333:role/changes" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/company-baseline"]
  }

  expect_failures = [var.role]
}

run "bad_role_without_streams" {
  command   = plan
  state_key = "bad"

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/changes" }
  }

  expect_failures = [var.role]
}

run "bad_boundary_without_streams" {
  command   = plan
  state_key = "bad"

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/company-boundary"
  }

  expect_failures = [var.role]
}

run "bad_managed_policy_arns" {
  command   = plan
  state_key = "bad"

  variables {
    streams             = { search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes" } }
    managed_policy_arns = ["company-baseline"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "bad_permissions_boundary_arn" {
  command   = plan
  state_key = "bad"

  variables {
    streams                  = { search = { kinesis_stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/changes" } }
    permissions_boundary_arn = "company-boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "bad_backup_plan" {
  command   = plan
  state_key = "bad"

  variables {
    backup = { plan_id = "", role_arn = "arn:aws:iam::111122223333:role/aws-backup" }
  }

  expect_failures = [var.backup]
}

run "bad_backup_role" {
  command   = plan
  state_key = "bad"

  variables {
    backup = { plan_id = "33333333-3333-4333-8333-333333333333", role_arn = "aws-backup" }
  }

  expect_failures = [var.backup]
}

run "bad_alarm_topic" {
  command   = plan
  state_key = "bad"

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_key" {
  command   = plan
  state_key = "bad"

  variables {
    alarms = { disabled = ["search_lag"] }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_percent" {
  command   = plan
  state_key = "bad"

  variables {
    alarms = { thresholds = { conflicts = 101 } }
  }

  expect_failures = [var.alarms]
}

run "bad_alert_label" {
  command   = plan
  state_key = "bad"

  variables {
    alerts = { Team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_name_too_long" {
  command   = plan
  state_key = "bad"

  variables {
    alerts = { a23456789012345678901234567890123456789012345 = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_fifo_topic" {
  command   = plan
  state_key = "bad"

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_event" {
  command   = plan
  state_key = "bad"

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["created"] } }
  }

  expect_failures = [var.alerts]
}

run "bad_key_key_state" {
  command   = plan
  state_key = "bad"

  override_data {
    target = data.aws_kms_key.this[0]
    values = { enabled = true, key_state = "Disabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "bad_key_key_manager" {
  command   = plan
  state_key = "bad"

  override_data {
    target = data.aws_kms_key.this[0]
    values = { enabled = true, key_state = "Enabled", key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "bad_key_key_spec" {
  command   = plan
  state_key = "bad"

  override_data {
    target = data.aws_kms_key.this[0]
    values = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "bad_key_key_usage" {
  command   = plan
  state_key = "bad"

  override_data {
    target = data.aws_kms_key.this[0]
    values = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "bad_key_aws_account_id" {
  command   = plan
  state_key = "bad"

  override_data {
    target = data.aws_kms_key.this[0]
    values = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}
