mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_resource "aws_oam_sink" {
    defaults = { arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_resource "aws_cloudwatch_log_destination" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:destination:mocked" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_observabilityadmin_centralization_rule_for_organization" {
    defaults = { rule_arn = "arn:aws:observabilityadmin:eu-west-1:111122223333:organization-centralization-rule/mocked" }
  }

  mock_resource "aws_oam_link" {
    defaults = { arn = "arn:aws:oam:eu-west-1:111122223333:link/mocked" }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "obs"
}

run "defaults" {
  command = plan

  assert {
    condition     = length(aws_oam_sink.this) + length(aws_oam_sink_policy.this) + length(aws_oam_link.this) + length(aws_cloudwatch_log_destination.this) + length(aws_cloudwatch_log_destination_policy.this) + length(module.receiver_role) + length(aws_observabilityadmin_centralization_rule_for_organization.this) == 0
    error_message = "Nothing may be shared by default."
  }

  assert {
    condition     = output.sink_arn == null && length(output.link_arns) + length(output.log_receiver_arns) + length(output.central_log_rule_arns) == 0
    error_message = "Outputs must be empty."
  }
}

run "null_inputs" {
  command = plan

  variables {
    sink  = null
    tags  = null
    links = null

    log_receivers = null
    receiver_role = null
    central_logs  = null
  }

  assert {
    condition     = length(aws_oam_sink.this) + length(aws_oam_sink_policy.this) + length(aws_oam_link.this) == 0
    error_message = "null must behave as not set."
  }
}

run "sink_accounts" {
  command = apply

  variables {
    tags = { Team = "ops", Name = "x" }
    sink = { allowed_sources = ["444455556666", "222233334444"] }
  }

  assert {
    condition     = aws_oam_sink.this[0].name == "shop-dev-obs" && aws_oam_sink.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-obs", ManagedBy = "Terraform", Team = "ops" })
    error_message = "The sink must have its name and tags."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_oam_sink_policy.this[0].policy).Statement) == jsonencode([{ Sid = "AllowAccounts", Effect = "Allow", Principal = { AWS = ["222233334444", "444455556666"] }, Action = ["oam:CreateLink", "oam:UpdateLink"], Resource = "*", Condition = { "ForAllValues:StringEquals" = { "oam:ResourceTypes" = ["AWS::CloudWatch::Metric", "AWS::Logs::LogGroup"] } } }])
    error_message = "Only the listed accounts may share, and only metrics and logs."
  }

  assert {
    condition     = aws_oam_sink_policy.this[0].sink_identifier == "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567" && output.sink_arn == "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567" && length(aws_oam_link.this) == 0
    error_message = "The policy must be on the sink, and its ARN given out."
  }
}

run "sink_organization" {
  command = plan

  variables {
    sink = { allowed_sources = ["o-a1b2c3d4e5"] }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_oam_sink_policy.this[0].policy).Statement) == jsonencode([{ Sid = "AllowOrganization", Effect = "Allow", Principal = { AWS = ["*"] }, Action = ["oam:CreateLink", "oam:UpdateLink"], Resource = "*", Condition = { "ForAllValues:StringEquals" = { "oam:ResourceTypes" = ["AWS::CloudWatch::Metric", "AWS::Logs::LogGroup"] }, StringEquals = { "aws:PrincipalOrgID" = ["o-a1b2c3d4e5"] } } }])
    error_message = "Everybody is allowed only together with the organization ID."
  }
}

run "sink_ou" {
  command = plan

  variables {
    sink = { allowed_sources = ["o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/ou-ab12-22222222/"] }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_oam_sink_policy.this[0].policy).Statement) == jsonencode([{ Sid = "AllowOrganizationalUnits", Effect = "Allow", Principal = { AWS = ["*"] }, Action = ["oam:CreateLink", "oam:UpdateLink"], Resource = "*", Condition = { "ForAllValues:StringEquals" = { "oam:ResourceTypes" = ["AWS::CloudWatch::Metric", "AWS::Logs::LogGroup"] }, "ForAnyValue:StringLike" = { "aws:PrincipalOrgPaths" = ["o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/ou-ab12-22222222/*"] } } }])
    error_message = "Everybody is allowed only together with the path of the OU and the OUs below."
  }
}

run "sink_every_kind" {
  command = plan

  variables {
    sink = { allowed_sources = ["444455556666", "o-a1b2c3d4e5", "o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/ou-ab12-22222222/"], share = ["metrics", "logs", "traces", "application_signals", "application_insights", "internet_monitors"] }
  }

  assert {
    condition     = jsondecode(aws_oam_sink_policy.this[0].policy).Statement[*].Sid == ["AllowAccounts", "AllowOrganization", "AllowOrganizationalUnits"]
    error_message = "Each kind of source needs its own statement."
  }

  assert {
    condition     = alltrue([for statement in jsondecode(aws_oam_sink_policy.this[0].policy).Statement : jsonencode(statement.Condition["ForAllValues:StringEquals"]["oam:ResourceTypes"]) == jsonencode(["AWS::ApplicationInsights::Application", "AWS::ApplicationSignals::Service", "AWS::ApplicationSignals::ServiceLevelObjective", "AWS::CloudWatch::Metric", "AWS::InternetMonitor::Monitor", "AWS::Logs::LogGroup", "AWS::XRay::Trace"])])
    error_message = "Every kind of data must be allowed, with both types of Application Signals."
  }
}

run "sink_on" {
  state_key = "onoff"
  command   = apply

  variables {
    sink  = { allowed_sources = ["444455556666"] }
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/1123abcd-1234-5678-90ab-cdef01234567" } }
  }

  assert {
    condition     = length(aws_oam_sink.this) == 1 && length(aws_oam_link.this) == 1
    error_message = "An account can be both."
  }
}

run "sink_off" {
  state_key = "onoff"
  command   = apply

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/1123abcd-1234-5678-90ab-cdef01234567" } }
  }

  assert {
    condition     = length(aws_oam_sink.this) + length(aws_oam_sink_policy.this) == 0 && length(aws_oam_link.this) == 1 && output.sink_arn == null
    error_message = "The sink must go and the link stay."
  }
}

run "link_defaults" {
  command = apply

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567" } }
  }

  assert {
    condition     = aws_oam_link.this["m"].sink_identifier == "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567" && aws_oam_link.this["m"].label_template == "$AccountName" && toset(aws_oam_link.this["m"].resource_types) == toset(["AWS::CloudWatch::Metric", "AWS::Logs::LogGroup"]) && length(aws_oam_link.this["m"].link_configuration) == 0
    error_message = "Metrics and logs must be shared with the name of the account."
  }

  assert {
    condition     = aws_oam_link.this["m"].tags["Name"] == "shop-dev-obs-m" && aws_oam_link.this["m"].tags["ManagedBy"] == "Terraform"
    error_message = "The link must have its tags."
  }

  assert {
    condition     = output.link_arns == tomap({ m = "arn:aws:oam:eu-west-1:111122223333:link/mocked" }) && output.sink_arn == null
    error_message = "The ARN must be given out."
  }
}

run "link_every_field" {
  command = plan

  variables {
    links = {
      m = {
        sink_arn         = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567"
        share            = ["metrics", "logs", "traces", "application_signals", "application_insights", "internet_monitors"]
        account_label    = "orders"
        log_group_filter = "LogGroupName LIKE '/orders/%'"
        metric_filter    = "Namespace = 'Orders'"
      }
      logs = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/1123abcd-1234-5678-90ab-cdef01234567", share = ["logs"], log_group_filter = "LogGroupName = 'a'" }
    }
  }

  assert {
    condition     = length(aws_oam_link.this["m"].resource_types) == 7 && toset(aws_oam_link.this["m"].resource_types) == toset(["AWS::ApplicationInsights::Application", "AWS::ApplicationSignals::Service", "AWS::ApplicationSignals::ServiceLevelObjective", "AWS::CloudWatch::Metric", "AWS::InternetMonitor::Monitor", "AWS::Logs::LogGroup", "AWS::XRay::Trace"]) && aws_oam_link.this["m"].label_template == "orders"
    error_message = "Every kind and the label must be passed."
  }

  assert {
    condition     = aws_oam_link.this["m"].link_configuration[0].log_group_configuration[0].filter == "LogGroupName LIKE '/orders/%'" && aws_oam_link.this["m"].link_configuration[0].metric_configuration[0].filter == "Namespace = 'Orders'"
    error_message = "Both filters must be passed."
  }

  assert {
    condition     = toset(aws_oam_link.this["logs"].resource_types) == toset(["AWS::Logs::LogGroup"]) && length(aws_oam_link.this["logs"].link_configuration[0].metric_configuration) == 0 && aws_oam_link.this["logs"].link_configuration[0].log_group_configuration[0].filter == "LogGroupName = 'a'"
    error_message = "One filter must work alone."
  }
}

run "link_filters_for_all" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567", log_group_filter = "*", metric_filter = "*" } }
  }

  assert {
    condition     = aws_oam_link.this["m"].link_configuration[0].log_group_configuration[0].filter == "*" && aws_oam_link.this["m"].link_configuration[0].metric_configuration[0].filter == "*"
    error_message = "AWS removes a filter only with *, so * must reach the link."
  }
}

run "link_only_metric_filter" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567", metric_filter = "Namespace = 'Orders'" } }
  }

  assert {
    condition     = length(aws_oam_link.this["m"].link_configuration[0].log_group_configuration) == 0 && aws_oam_link.this["m"].link_configuration[0].metric_configuration[0].filter == "Namespace = 'Orders'"
    error_message = "One filter must work alone."
  }
}

run "null_fields" {
  command = plan

  variables {
    sink  = { allowed_sources = ["444455556666"], share = null }
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/1123abcd-1234-5678-90ab-cdef01234567", share = null, account_label = null, log_group_filter = null, metric_filter = null } }
  }

  assert {
    condition     = aws_oam_link.this["m"].label_template == "$AccountName" && length(aws_oam_link.this["m"].resource_types) == 2 && length(jsondecode(aws_oam_sink_policy.this[0].policy).Statement[0].Condition["ForAllValues:StringEquals"]["oam:ResourceTypes"]) == 2
    error_message = "null must behave as not set."
  }
}

run "limits" {
  command = plan

  variables {
    name = join("", [for n in range(182) : "a"])
    links = {
      for n in range(5) : (n == 0 ? join("", [for n in range(64) : "a"]) : "l${n}") => {
        sink_arn         = "arn:aws:oam:eu-west-1:999988887777:sink/${n}"
        account_label    = join("", [for n in range(64) : "a"])
        log_group_filter = "LogGroupName='${format("%01985d", 0)}'"
        metric_filter    = "Namespace='${format("%01988d", 0)}'"
      }
    }
  }

  assert {
    condition     = length(aws_oam_link.this) == 5 && alltrue([for link in values(aws_oam_link.this) : length(link.link_configuration[0].log_group_configuration[0].filter) == 2000 && length(link.link_configuration[0].metric_configuration[0].filter) == 2000 && length(link.tags["Name"]) <= 256])
    error_message = "The highest accepted values must work."
  }
}

run "china" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws-cn:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567" } }
  }

  assert {
    condition     = startswith(aws_oam_link.this["m"].sink_identifier, "arn:aws-cn:")
    error_message = "Other partitions must work."
  }
}

run "rejects_application" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "rejects_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "rejects_name" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "rejects_long_name" {
  command = plan

  variables {
    name = join("", [for n in range(183) : "a"])
  }

  expect_failures = [var.name]
}

run "rejects_many_tags" {
  command = plan

  variables {
    tags = { for n in range(47) : "k${n}" => "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_tag_key" {
  command = plan

  variables {
    tags = { "a*b" = "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_aws_tag" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_sink_no_source" {
  command = plan

  variables {
    sink = { allowed_sources = [] }
  }

  expect_failures = [var.sink]
}

run "rejects_sink_null_source" {
  command = plan

  variables {
    sink = { allowed_sources = null }
  }

  expect_failures = [var.sink]
}

run "rejects_sink_short_account" {
  command = plan

  variables {
    sink = { allowed_sources = ["123"] }
  }

  expect_failures = [var.sink]
}

run "rejects_sink_everybody" {
  command = plan

  variables {
    sink = { allowed_sources = ["*"] }
  }

  expect_failures = [var.sink]
}

run "rejects_sink_ou_without_slash" {
  command = plan

  variables {
    sink = { allowed_sources = ["o-a1b2c3d4e5/r-ab12/ou-ab12-11111111"] }
  }

  expect_failures = [var.sink]
}

run "rejects_sink_ou_arn" {
  command = plan

  variables {
    sink = { allowed_sources = ["arn:aws:organizations::123456789012:ou/o-a1b2c3d4e5/ou-ab12-11111111"] }
  }

  expect_failures = [var.sink]
}

run "rejects_sink_nothing_shared" {
  command = plan

  variables {
    sink = { allowed_sources = ["444455556666"], share = [] }
  }

  expect_failures = [var.sink]
}

run "rejects_sink_unknown_kind" {
  command = plan

  variables {
    sink = { allowed_sources = ["444455556666"], share = ["AWS::Logs::LogGroup"] }
  }

  expect_failures = [var.sink]
}

run "rejects_link_null" {
  command = plan

  variables {
    links = { m = null }
  }

  expect_failures = [var.links]
}

run "rejects_link_key" {
  command = plan

  variables {
    links = { M = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567" } }
  }

  expect_failures = [var.links]
}

run "rejects_link_long_key" {
  command = plan

  variables {
    links = { (join("", [for n in range(65) : "a"])) = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567" } }
  }

  expect_failures = [var.links]
}

run "rejects_link_six" {
  command = plan

  variables {
    links = { for n in range(6) : "l${n}" => { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/${n}" } }
  }

  expect_failures = [var.links]
}

run "rejects_link_same_sink" {
  command = plan

  variables {
    links = { a = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567" }, b = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567" } }
  }

  expect_failures = [var.links]
}

run "rejects_link_arn" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:link/x" } }
  }

  expect_failures = [var.links]
}

run "rejects_link_null_arn" {
  command = plan

  variables {
    links = { m = { sink_arn = null } }
  }

  expect_failures = [var.links]
}

run "rejects_link_nothing_shared" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567", share = [] } }
  }

  expect_failures = [var.links]
}

run "rejects_link_unknown_kind" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567", share = ["alarms"] } }
  }

  expect_failures = [var.links]
}

run "rejects_link_empty_label" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567", account_label = " " } }
  }

  expect_failures = [var.links]
}

run "rejects_link_long_label" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567", account_label = join("", [for n in range(65) : "a"]) } }
  }

  expect_failures = [var.links]
}

run "rejects_link_log_filter_without_logs" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567", share = ["metrics"], log_group_filter = "LogGroupName = 'a'" } }
  }

  expect_failures = [var.links]
}

run "rejects_link_log_filter_word" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567", log_group_filter = "/orders/" } }
  }

  expect_failures = [var.links]
}

run "rejects_link_long_log_filter" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567", log_group_filter = "LogGroupName='${format("%01986d", 0)}'" } }
  }

  expect_failures = [var.links]
}

run "rejects_link_metric_filter_without_metrics" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567", share = ["logs"], metric_filter = "Namespace = 'a'" } }
  }

  expect_failures = [var.links]
}

run "rejects_link_metric_filter_word" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567", metric_filter = "AWS/SQS" } }
  }

  expect_failures = [var.links]
}

run "rejects_link_long_metric_filter" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567", metric_filter = "Namespace='${format("%01989d", 0)}'" } }
  }

  expect_failures = [var.links]
}

run "rejects_link_other_region" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:us-east-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567" } }
  }

  expect_failures = [aws_oam_link.this["m"]]
}

run "rejects_link_own_account" {
  command = plan

  variables {
    links = { m = { sink_arn = "arn:aws:oam:eu-west-1:111122223333:sink/0123abcd-1234-5678-90ab-cdef01234567" } }
  }

  expect_failures = [aws_oam_link.this["m"]]
}

run "receivers_on" {
  command   = apply
  state_key = "receivers"

  variables {
    tags = { Team = "ops" }
    log_receivers = {
      apps     = { target_arn = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/logs", account_ids = ["777788889999", "444455556666"] }
      partners = { target_arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/logs", organization_ids = ["o-f6g7h8i9j0", "o-a1b2c3d4e5"], kms_key = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
    }
    receiver_role = { managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
  }

  assert {
    condition     = aws_cloudwatch_log_destination.this["apps"].name == "shop-dev-obs-apps" && aws_cloudwatch_log_destination.this["apps"].target_arn == "arn:aws:firehose:eu-west-1:111122223333:deliverystream/logs" && aws_cloudwatch_log_destination.this["apps"].role_arn == "arn:aws:iam::111122223333:role/mocked" && aws_cloudwatch_log_destination.this["apps"].tags == tomap({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-obs-apps", Team = "ops" })
    error_message = "A receiver is a destination with its name, stream, role and tags."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_log_destination_policy.this["apps"].access_policy).Statement == [{ Sid = "AllowAccounts", Effect = "Allow", Principal = { AWS = ["444455556666", "777788889999"] }, Action = "logs:PutSubscriptionFilter", Resource = "arn:aws:logs:eu-west-1:111122223333:destination:mocked" }] && !aws_cloudwatch_log_destination_policy.this["apps"].force_update
    error_message = "Only the named accounts may send."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_log_destination_policy.this["partners"].access_policy).Statement == [{ Sid = "AllowOrganizations", Effect = "Allow", Principal = "*", Action = "logs:PutSubscriptionFilter", Resource = "arn:aws:logs:eu-west-1:111122223333:destination:mocked", Condition = { StringEquals = { "aws:PrincipalOrgID" = ["o-a1b2c3d4e5", "o-f6g7h8i9j0"] } } }] && aws_cloudwatch_log_destination_policy.this["partners"].force_update
    error_message = "Several organizations may send, and nobody else."
  }

  assert {
    condition     = module.receiver_role[0].name == "shop-dev-obs-log-receivers-eu-west-1" && jsonencode(local.receiver_trust) == jsonencode({ "logs.amazonaws.com" = { source_arns = ["arn:aws:logs:*:111122223333:*", "arn:aws:logs:*:444455556666:*", "arn:aws:logs:*:777788889999:*"] }, "logs.eu-west-1.amazonaws.com" = { source_organization_ids = ["o-a1b2c3d4e5", "o-f6g7h8i9j0"] } })
    error_message = "The role has the Region in its name, and trusts only the named accounts and organizations."
  }

  assert {
    condition     = local.receiver_statements["WriteToFirehose"].resources == ["arn:aws:firehose:eu-west-1:111122223333:deliverystream/logs"] && local.receiver_statements["WriteToKinesis"].resources == ["arn:aws:kinesis:eu-west-1:111122223333:stream/logs"] && local.receiver_statements["UseKey"].actions == ["kms:GenerateDataKey"] && length(local.receiver_statements) == 3
    error_message = "The role may only write into the named streams."
  }

  assert {
    condition     = output.log_receiver_arns["apps"] == "arn:aws:logs:eu-west-1:111122223333:destination:mocked"
    error_message = "The other accounts need the ARN."
  }
}

run "receivers_off" {
  command   = apply
  state_key = "receivers"

  assert {
    condition     = length(aws_cloudwatch_log_destination.this) + length(aws_cloudwatch_log_destination_policy.this) + length(module.receiver_role) == 0
    error_message = "Without log_receivers nothing of them stays."
  }
}

run "receivers_own_role" {
  command = plan

  variables {
    log_receivers = { apps = { target_arn = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/logs", account_ids = ["444455556666"] } }
    receiver_role = { role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  assert {
    condition     = length(module.receiver_role) == 0 && aws_cloudwatch_log_destination.this["apps"].role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "Your own role takes the place of the role of the module."
  }
}

run "receivers_of_another_account" {
  command = plan

  variables {
    log_receivers = { apps = { target_arn = "arn:aws:firehose:eu-west-1:444455556666:deliverystream/logs", account_ids = ["444455556666"] } }
  }

  expect_failures = [aws_cloudwatch_log_destination.this]
}

run "central_logs_defaults" {
  command   = apply
  state_key = "central"

  variables {
    central_logs = { all = { from = ["o-a1b2c3d4e5"], from_regions = ["eu-west-1", "us-east-1"], kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
  }

  assert {
    condition     = aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule_name == "shop-dev-obs-all" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].source[0].scope == "OrganizationId IN ('o-a1b2c3d4e5')" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].source[0].regions == toset(["eu-west-1", "us-east-1"])
    error_message = "The rule reads the named Regions of the organization."
  }

  assert {
    condition     = aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].source[0].source_logs_configuration[0].log_group_selection_criteria == "*" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].source[0].source_logs_configuration[0].encrypted_log_group_strategy == "ALLOW" && length(aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].source[0].source_metrics_configuration) == 0
    error_message = "All log groups and no metrics by default."
  }

  assert {
    condition     = aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].destination[0].account == "111122223333" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].destination[0].region == "eu-west-1" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].destination[0].destination_logs_configuration[0].logs_encryption_configuration[0].encryption_strategy == "CUSTOMER_MANAGED" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].destination[0].destination_logs_configuration[0].logs_encryption_configuration[0].kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].destination[0].destination_logs_configuration[0].logs_encryption_configuration[0].encryption_scope == "NEW_DESTINATION_LOG_GROUPS"
    error_message = "The copy goes to this account and Region, with your key."
  }

  assert {
    condition     = output.central_log_rule_arns["all"] == "arn:aws:observabilityadmin:eu-west-1:111122223333:organization-centralization-rule/mocked"
    error_message = "The ARN of the rule is an output."
  }
}

run "central_logs_every_field" {
  command   = apply
  state_key = "central"

  variables {
    central_logs = {
      all = {
        from              = ["777788889999", "444455556666", "ou-ab12-11111111"]
        from_regions      = ["us-east-1"]
        to_account_id     = "222233334444"
        to_region         = "eu-central-1"
        log_groups        = "LogGroupName LIKE '/aws/lambda%'"
        include_encrypted = false
        log_group_name    = "/central/$${source.accountId}/$${source.logGroup}"
        encryption        = "aws_key"
        backup            = { region = "eu-west-1" }
        metrics           = true
      }
    }
  }

  assert {
    condition     = aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].source[0].scope == "AccountId IN ('444455556666', '777788889999') OR OrganizationalUnitId IN ('ou-ab12-11111111')" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].source[0].source_logs_configuration[0].log_group_selection_criteria == "LogGroupName LIKE '/aws/lambda%'" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].source[0].source_logs_configuration[0].encrypted_log_group_strategy == "SKIP" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].source[0].source_metrics_configuration[0].metrics_selection_criteria == "*"
    error_message = "Accounts and units, a filter, no encrypted groups, and metrics."
  }

  assert {
    condition     = aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].destination[0].account == "222233334444" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].destination[0].region == "eu-central-1" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].destination[0].destination_logs_configuration[0].backup_configuration[0].region == "eu-west-1" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].destination[0].destination_logs_configuration[0].log_group_name_configuration[0].log_group_name_pattern == "/central/$${source.accountId}/$${source.logGroup}" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].destination[0].destination_logs_configuration[0].logs_encryption_configuration[0].encryption_strategy == "AWS_OWNED" && aws_observabilityadmin_centralization_rule_for_organization.this["all"].rule[0].destination[0].destination_metrics_configuration[0].backup_configuration[0].region == "eu-west-1"
    error_message = "Another account and Region, a second copy, own names, and the key of AWS."
  }
}

run "central_logs_off" {
  command   = apply
  state_key = "central"

  assert {
    condition     = length(aws_observabilityadmin_centralization_rule_for_organization.this) == 0
    error_message = "Without central_logs there is no rule."
  }
}

run "rejects_receivers_no_sender" {
  command = plan

  variables {
    log_receivers = { apps = { target_arn = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/logs" } }
  }

  expect_failures = [var.log_receivers]
}

run "rejects_receivers_bad_target" {
  command = plan

  variables {
    log_receivers = { apps = { target_arn = "arn:aws:s3:::logs", account_ids = ["444455556666"] } }
  }

  expect_failures = [var.log_receivers]
}

run "rejects_receivers_bad_organization" {
  command = plan

  variables {
    log_receivers = { apps = { target_arn = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/logs", organization_ids = ["*"] } }
  }

  expect_failures = [var.log_receivers]
}

run "rejects_receivers_bad_key" {
  command = plan

  variables {
    log_receivers = { apps = { target_arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/logs", account_ids = ["444455556666"], kms_key = { arn = "alias/x" } } }
  }

  expect_failures = [var.log_receivers]
}

run "rejects_receivers_bad_label" {
  command = plan

  variables {
    log_receivers = { Apps = { target_arn = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/logs", account_ids = ["444455556666"] } }
  }

  expect_failures = [var.log_receivers]
}

run "rejects_receiver_role_both" {
  command = plan

  variables {
    receiver_role = { role = { arn = "arn:aws:iam::111122223333:role/own" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"] }
  }

  expect_failures = [var.receiver_role]
}

run "rejects_central_logs_bad_label" {
  command = plan

  variables {
    central_logs = { All = { from = ["o-a1b2c3d4e5"], from_regions = ["eu-west-1"], kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
  }

  expect_failures = [var.central_logs]
}

run "rejects_central_logs_nobody" {
  command = plan

  variables {
    central_logs = { all = { from = ["*"], from_regions = ["eu-west-1"], kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
  }

  expect_failures = [var.central_logs]
}

run "rejects_central_logs_no_region" {
  command = plan

  variables {
    central_logs = { all = { from = ["o-a1b2c3d4e5"], from_regions = [], kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
  }

  expect_failures = [var.central_logs]
}

run "rejects_central_logs_bad_account" {
  command = plan

  variables {
    central_logs = { all = { from = ["o-a1b2c3d4e5"], from_regions = ["eu-west-1"], to_account_id = "1", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } }
  }

  expect_failures = [var.central_logs]
}

run "rejects_central_logs_no_key" {
  command = plan

  variables {
    central_logs = { all = { from = ["o-a1b2c3d4e5"], from_regions = ["eu-west-1"] } }
  }

  expect_failures = [var.central_logs]
}

run "rejects_central_logs_backup_no_key" {
  command = plan

  variables {
    central_logs = { all = { from = ["o-a1b2c3d4e5"], from_regions = ["eu-west-1"], kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", backup = { region = "eu-central-1" } } }
  }

  expect_failures = [var.central_logs]
}

run "rejects_central_logs_bad_filter" {
  command = plan

  variables {
    central_logs = { all = { from = ["o-a1b2c3d4e5"], from_regions = ["eu-west-1"], kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", log_groups = "/aws/lambda" } }
  }

  expect_failures = [var.central_logs]
}

run "receiver_with_a_stream_in_another_region" {
  command   = apply
  state_key = "receiver-region"

  variables {
    log_receivers = { apps = { target_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/logs", account_ids = ["444455556666"] } }
  }

  assert {
    condition     = aws_cloudwatch_log_destination.this["apps"].target_arn == "arn:aws:firehose:us-east-1:111122223333:deliverystream/logs"
    error_message = "The receiver is in the Region of the logs, and the stream may be in another one."
  }
}
