mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_resource "aws_licensemanager_license_configuration" {
    defaults = { arn = "arn:aws:license-manager:eu-west-1:111122223333:license-configuration:lic-1" }
  }

  mock_resource "aws_licensemanager_grant" {
    defaults = { arn = "arn:aws:license-manager::999988887777:grant:g-123e4567e89b12d3a456426655440001" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "lic"
}

run "defaults" {
  command = plan

  assert {
    condition     = length(aws_licensemanager_license_configuration.this) + length(aws_licensemanager_association.this) + length(aws_licensemanager_grant.this) + length(aws_licensemanager_grant_accepter.this) == 0
    error_message = "Nothing may exist by default."
  }

  assert {
    condition     = length(output.license_arns) + length(output.grant_arns) + length(output.alarm_arns) == 0
    error_message = "Outputs must be empty."
  }
}

run "null_inputs" {
  command = plan

  variables {
    licenses      = null
    grants        = null
    accept_grants = null
    alarms        = null
    tags          = null
  }

  assert {
    condition     = length(aws_licensemanager_license_configuration.this) + length(aws_licensemanager_association.this) + length(aws_licensemanager_grant.this) + length(aws_licensemanager_grant_accepter.this) == 0
    error_message = "null must behave as not set."
  }
}

run "license_defaults" {
  command = plan

  variables {
    licenses = { a = { counting_type = "Instance" } }
  }

  assert {
    condition     = aws_licensemanager_license_configuration.this["a"].name == "shop-dev-lic-a" && aws_licensemanager_license_configuration.this["a"].license_counting_type == "Instance" && aws_licensemanager_license_configuration.this["a"].license_count == null && !aws_licensemanager_license_configuration.this["a"].license_count_hard_limit && aws_licensemanager_license_configuration.this["a"].license_rules == null && aws_licensemanager_license_configuration.this["a"].description == null
    error_message = "Only the counting type may be set."
  }

  assert {
    condition     = aws_licensemanager_license_configuration.this["a"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-lic-a", ManagedBy = "Terraform" })
    error_message = "The license must have its tags."
  }
}

run "license_every_field" {
  command = apply

  variables {
    tags = { Team = "it", Name = "x" }
    licenses = {
      sql = {
        counting_type = "vCPU"
        count         = 64
        hard_limit    = true
        description   = "SQL Server"
        rules         = { minimumVcpus = "4", honorVcpuOptimization = "True" }
        resource_arns = { ami = "arn:aws:ec2:eu-west-1::image/ami-1", server = "arn:aws:ec2:eu-west-1:111122223333:instance/i-1" }
      }
    }
  }

  assert {
    condition     = aws_licensemanager_license_configuration.this["sql"].license_count == 64 && aws_licensemanager_license_configuration.this["sql"].license_count_hard_limit && aws_licensemanager_license_configuration.this["sql"].description == "SQL Server" && toset(aws_licensemanager_license_configuration.this["sql"].license_rules) == toset(["#minimumVcpus=4", "#honorVcpuOptimization=True"]) && aws_licensemanager_license_configuration.this["sql"].tags["Team"] == "it" && aws_licensemanager_license_configuration.this["sql"].tags["Name"] == "shop-dev-lic-sql"
    error_message = "Every field must be passed."
  }

  assert {
    condition     = keys(aws_licensemanager_association.this) == ["sql/ami", "sql/server"] && aws_licensemanager_association.this["sql/ami"].resource_arn == "arn:aws:ec2:eu-west-1::image/ami-1" && aws_licensemanager_association.this["sql/ami"].license_configuration_arn == output.license_arns["sql"]
    error_message = "Each resource must use this license."
  }
}

run "every_rule" {
  command = plan

  variables {
    licenses = { core = { counting_type = "Core", rules = { allowedTenancy = "EC2-DedicatedHost", includedStoppedInstances = "True", licenseAffinityToHost = "180", maximumCores = "10000", minimumCores = "1" } }, instance = { counting_type = "Instance", rules = { allowedTenancy = "EC2-Default,EC2-DedicatedInstance", includedStoppedInstances = "False", maximumVcpus = "8", minimumVcpus = "2" } }, socket = { counting_type = "Socket", rules = { allowedTenancy = "EC2-DedicatedHost", includedStoppedInstances = "True", licenseAffinityToHost = "1", maximumSockets = "4", minimumSockets = "1" } }, vcpu = { counting_type = "vCPU", rules = { allowedTenancy = "EC2-Default", honorVcpuOptimization = "False", includedStoppedInstances = "True", maximumVcpus = "8", minimumVcpus = "2" } } }
  }

  assert {
    condition     = length(aws_licensemanager_license_configuration.this["core"].license_rules) == 5 && length(aws_licensemanager_license_configuration.this["instance"].license_rules) == 4 && length(aws_licensemanager_license_configuration.this["socket"].license_rules) == 5 && length(aws_licensemanager_license_configuration.this["vcpu"].license_rules) == 5
    error_message = "Every rule of every counting type must be accepted."
  }
}

run "null_fields" {
  command = plan

  variables {
    licenses = { a = { counting_type = "Core", count = null, hard_limit = null, description = null, rules = null, resource_arns = null } }
  }

  assert {
    condition     = length(aws_licensemanager_license_configuration.this) == 1 && !aws_licensemanager_license_configuration.this["a"].license_count_hard_limit
    error_message = "null must behave as not set."
  }
}

run "limits" {
  command = plan

  variables {
    name     = join("", [for n in range(182) : "a"])
    licenses = { (join("", [for n in range(64) : "a"])) = { counting_type = "Core", count = 1 } }
  }

  assert {
    condition     = length(one(values(aws_licensemanager_license_configuration.this)).tags["Name"]) == 256
    error_message = "The highest accepted values must work."
  }
}

run "grants_and_accept" {
  command = apply

  variables {
    grants        = { team = { license_arn = "arn:aws:license-manager::999988887777:license:l-5805db4afcda4f788aa92f1a05601e29", share_with = "444455556666", allowed_operations = ["CheckoutLicense"] }, org = { license_arn = "arn:aws:license-manager::999988887777:license:l-5805db4afcda4f788aa92f1a05601e29", share_with = "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5", allowed_operations = ["CheckoutLicense", "CreateGrant"] } }
    accept_grants = { vendor = "arn:aws:license-manager::999988887777:grant:g-123e4567e89b12d3a456426655440001" }
  }

  assert {
    condition     = aws_licensemanager_grant.this["team"].name == "shop-dev-lic-team" && aws_licensemanager_grant.this["team"].principal == "arn:aws:iam::444455556666:root" && aws_licensemanager_grant.this["team"].license_arn == "arn:aws:license-manager::999988887777:license:l-5805db4afcda4f788aa92f1a05601e29" && aws_licensemanager_grant.this["team"].allowed_operations == toset(["CheckoutLicense"])
    error_message = "An account ID must become the ARN of the account."
  }

  assert {
    condition     = aws_licensemanager_grant.this["org"].principal == "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5" && length(output.grant_arns) == 2
    error_message = "The ARN of an organization must stay."
  }

  assert {
    condition     = aws_licensemanager_grant_accepter.this["vendor"].grant_arn == "arn:aws:license-manager::999988887777:grant:g-123e4567e89b12d3a456426655440001"
    error_message = "The grant must be accepted."
  }
}

run "china" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  variables {
    grants = { team = { license_arn = "arn:aws-cn:license-manager::999988887777:license:l-5805db4afcda4f788aa92f1a05601e29", share_with = "444455556666", allowed_operations = ["CheckoutLicense"] } }
  }

  assert {
    condition     = aws_licensemanager_grant.this["team"].principal == "arn:aws-cn:iam::444455556666:root"
    error_message = "The ARN must have the partition."
  }
}

run "alarms_off" {
  command = plan

  variables {
    licenses = { sql = { counting_type = "vCPU", count = 10 }, free = { counting_type = "Core" } }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "Alarms must be off by default."
  }
}

run "alarms_on" {
  command = apply

  variables {
    licenses = { sql = { counting_type = "vCPU", count = 10 }, free = { counting_type = "Core" } }
    alarms   = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "sql_usage" && local.alarms["sql_usage"].threshold == 90 && local.alarms["sql_usage"].comparison_operator == "GreaterThanOrEqualToThreshold" && local.alarms["sql_usage"].treat_missing_data == "ignore"
    error_message = "Only a license with a count can have an alarm."
  }

  assert {
    condition     = local.alarms["sql_usage"].metric_queries.q1.expression == "SELECT MAX(LicenseConfigurationUsagePercentage) FROM \"AWSLicenseManager/licenseUsage\" WHERE LicenseConfigurationArn = '${output.license_arns["sql"]}'"
    error_message = "The alarm must watch only this license."
  }
}

run "alarms_changed" {
  command = plan

  variables {
    licenses = { sql = { counting_type = "vCPU", count = 10 }, free = { counting_type = "Core" } }
    alarms   = { create = true, thresholds = { sql_usage = 50 } }
  }

  assert {
    condition     = local.alarms["sql_usage"].threshold == 50
    error_message = "The threshold must change."
  }
}

run "alarms_disabled" {
  command = plan

  variables {
    licenses = { sql = { counting_type = "vCPU", count = 10 }, free = { counting_type = "Core" } }
    alarms   = { create = true, disabled = ["sql_usage"] }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "disabled must win."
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
    application = "shop"
    environment = "dev"
    name        = join("", [for n in range(183) : "a"])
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

run "rejects_license_key" {
  command = plan

  variables {
    licenses = { "A b" = { counting_type = "Core" } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_null" {
  command = plan

  variables {
    licenses = { a = null }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_type" {
  command = plan

  variables {
    licenses = { a = { counting_type = "vcpu" } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_count" {
  command = plan

  variables {
    licenses = { a = { counting_type = "vCPU", count = 1.5 } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_negative" {
  command = plan

  variables {
    licenses = { a = { counting_type = "vCPU", count = -1 } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_zero" {
  command = plan

  variables {
    licenses = { a = { counting_type = "vCPU", count = 0, hard_limit = true } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_hard_limit" {
  command = plan

  variables {
    licenses = { a = { counting_type = "vCPU", hard_limit = true } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_rule_of_other_type" {
  command = plan

  variables {
    licenses = { a = { counting_type = "vCPU", rules = { minimumCores = "1" } } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_unknown_rule" {
  command = plan

  variables {
    licenses = { a = { counting_type = "vCPU", rules = { x = "1" } } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_rule_value" {
  command = plan

  variables {
    licenses = { a = { counting_type = "vCPU", rules = { minimumVcpus = "0" } } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_affinity" {
  command = plan

  variables {
    licenses = { a = { counting_type = "Core", rules = { licenseAffinityToHost = "181" } } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_tenancy" {
  command = plan

  variables {
    licenses = { a = { counting_type = "vCPU", rules = { allowedTenancy = "Default" } } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_core_tenancy" {
  command = plan

  variables {
    licenses = { a = { counting_type = "Core", rules = { allowedTenancy = "EC2-Default" } } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_socket_tenancy" {
  command = plan

  variables {
    licenses = { a = { counting_type = "Socket", rules = { allowedTenancy = "EC2-DedicatedHost,EC2-DedicatedInstance" } } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_empty_description" {
  command = plan

  variables {
    licenses = { a = { counting_type = "vCPU", description = " " } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_resource_arn" {
  command = plan

  variables {
    licenses = { a = { counting_type = "vCPU", resource_arns = { x = "ami-1" } } }
  }

  expect_failures = [var.licenses]
}

run "rejects_license_same_resource" {
  command = plan

  variables {
    licenses = { a = { counting_type = "vCPU", resource_arns = { x = "arn:aws:ec2:eu-west-1::image/ami-1", y = "arn:aws:ec2:eu-west-1::image/ami-1" } } }
  }

  expect_failures = [var.licenses]
}

run "rejects_grant_key" {
  command = plan

  variables {
    grants = { "A" = { license_arn = "arn:aws:license-manager::999988887777:license:l-5805db4afcda4f788aa92f1a05601e29", share_with = "444455556666", allowed_operations = ["CheckoutLicense"] } }
  }

  expect_failures = [var.grants]
}

run "rejects_grant_null" {
  command = plan

  variables {
    grants = { a = null }
  }

  expect_failures = [var.grants]
}

run "rejects_grant_license" {
  command = plan

  variables {
    grants = { a = { license_arn = "l-1", share_with = "444455556666", allowed_operations = ["CheckoutLicense"] } }
  }

  expect_failures = [var.grants]
}

run "rejects_grant_principal" {
  command = plan

  variables {
    grants = { a = { license_arn = "arn:aws:license-manager::999988887777:license:l-5805db4afcda4f788aa92f1a05601e29", share_with = "*", allowed_operations = ["CheckoutLicense"] } }
  }

  expect_failures = [var.grants]
}

run "rejects_grant_no_operation" {
  command = plan

  variables {
    grants = { a = { license_arn = "arn:aws:license-manager::999988887777:license:l-5805db4afcda4f788aa92f1a05601e29", share_with = "444455556666", allowed_operations = [] } }
  }

  expect_failures = [var.grants]
}

run "rejects_grant_unknown_operation" {
  command = plan

  variables {
    grants = { a = { license_arn = "arn:aws:license-manager::999988887777:license:l-5805db4afcda4f788aa92f1a05601e29", share_with = "444455556666", allowed_operations = ["Everything"] } }
  }

  expect_failures = [var.grants]
}

run "rejects_accept_grant" {
  command = plan

  variables {
    accept_grants = { a = "g-1" }
  }

  expect_failures = [var.accept_grants]
}

run "rejects_alarm_topic" {
  command = plan

  variables {
    licenses = { sql = { counting_type = "vCPU", count = 10 }, free = { counting_type = "Core" } }
    alarms   = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "rejects_alarm_disabled" {
  command = plan

  variables {
    licenses = { sql = { counting_type = "vCPU", count = 10 }, free = { counting_type = "Core" } }
    alarms   = { disabled = ["free_usage"] }
  }

  expect_failures = [var.alarms]
}

run "rejects_alarm_threshold_key" {
  command = plan

  variables {
    licenses = { sql = { counting_type = "vCPU", count = 10 }, free = { counting_type = "Core" } }
    alarms   = { thresholds = { x = 1 } }
  }

  expect_failures = [var.alarms]
}

run "rejects_alarm_threshold_value" {
  command = plan

  variables {
    licenses = { sql = { counting_type = "vCPU", count = 10 }, free = { counting_type = "Core" } }
    alarms   = { thresholds = { sql_usage = 101 } }
  }

  expect_failures = [var.alarms]
}

run "rejects_alarm_threshold_zero" {
  command = plan

  variables {
    licenses = { sql = { counting_type = "vCPU", count = 10 }, free = { counting_type = "Core" } }
    alarms   = { thresholds = { sql_usage = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alerts_on" {
  command = apply

  variables {

    alerts = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["expired", "token", "grant"] }, night = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["expired"], enabled = false } }
  }

  assert {
    condition     = join(",", keys(output.alert_rule_arns)) == "night/expired,team/expired,team/grant,team/token" && aws_cloudwatch_event_rule.alert["team/expired"].name == "shop-dev-lic-license-manager-team-expired" && aws_cloudwatch_event_rule.alert["team/expired"].event_bus_name == "default" && aws_cloudwatch_event_rule.alert["team/expired"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["night/expired"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["team/expired"].tags["Name"] == "shop-dev-lic-license-manager-team-expired"
    error_message = "There must be a rule for each event."
  }

  assert {
    condition     = aws_cloudwatch_event_target.alert["team/expired"].arn == "arn:aws:sns:eu-west-1:111122223333:alerts" && aws_cloudwatch_event_target.alert["team/expired"].event_bus_name == "default" && alltrue([for target in aws_cloudwatch_event_target.alert : startswith(target.input_transformer[0].input_template, "\"") && endswith(target.input_transformer[0].input_template, "\"") && alltrue([for name in flatten(regexall("<([a-z]+)>", target.input_transformer[0].input_template)) : contains(keys(target.input_transformer[0].input_paths), name)])])
    error_message = "Each message must have a path for every word in it."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["team/expired"].event_pattern) == jsondecode(jsonencode({ source = ["aws.license-manager"], detail-type = ["License Change"], detail = { eventType = ["LICENSE_EXPIRED"] } })) && jsondecode(aws_cloudwatch_event_rule.alert["team/token"].event_pattern) == jsondecode(jsonencode({ source = ["aws.license-manager"], detail-type = ["License Token Change"], detail = { eventType = ["TOKEN_ABOUT_TO_EXPIRE"] } })) && jsondecode(aws_cloudwatch_event_rule.alert["team/grant"].event_pattern) == jsondecode(jsonencode({ source = ["aws.license-manager"], detail-type = ["Grant Change"], detail = { eventType = ["GRANT_CREATED"], grantStatus = ["PENDING_ACCEPT"] } }))
    error_message = "Each rule must fit one event of AWS."
  }
}

run "alerts_default_events" {
  command = plan

  variables {

    alerts = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  assert {
    condition     = join(",", keys(aws_cloudwatch_event_rule.alert)) == "team/expired,team/grant,team/token"
    error_message = "The default events must be right."
  }
}

run "alerts_off" {
  command = plan

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) == 0
    error_message = "Alerts must be off by default."
  }
}

run "alerts_key" {
  command = plan

  variables {
    alerts = { Team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_long_key" {
  command = plan

  variables {
    alerts = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_fifo" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_no_event" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "alerts_unknown_event" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["other"] } }
  }

  expect_failures = [var.alerts]
}
