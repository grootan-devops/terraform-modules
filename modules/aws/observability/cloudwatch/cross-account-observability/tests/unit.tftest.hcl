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
    condition     = length(aws_oam_sink.this) + length(aws_oam_sink_policy.this) + length(aws_oam_link.this) == 0
    error_message = "Nothing may be shared by default."
  }

  assert {
    condition     = output.sink_arn == null && length(output.link_arns) == 0
    error_message = "Outputs must be empty."
  }
}

run "null_inputs" {
  command = plan

  variables {
    sink  = null
    tags  = null
    links = null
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
    environment = "qa"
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
    tags = { "a b" = "v" }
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
