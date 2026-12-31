variables {
  application = "shop"
  environment = "dev"
  name        = "main"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_guardduty_detector" {
    defaults = { id = "0123456789abcdef0123456789abcdef", arn = "arn:aws:guardduty:eu-west-1:111122223333:detector/0123456789abcdef0123456789abcdef" }
  }

  mock_resource "aws_guardduty_malware_protection_plan" {
    defaults = { arn = "arn:aws:guardduty:eu-west-1:111122223333:malware-protection-plan/mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_guardduty_detector.this[0].enable && aws_guardduty_detector.this[0].finding_publishing_frequency == "FIFTEEN_MINUTES" && output.id == "0123456789abcdef0123456789abcdef"
    error_message = "GuardDuty must be on."
  }

  assert {
    condition     = length(aws_guardduty_detector_feature.this) == 6 && alltrue([for feature in aws_guardduty_detector_feature.this : feature.status == "DISABLED"])
    error_message = "Paid extras must be off, also those that AWS turns on by itself."
  }

  assert {
    condition     = length(aws_guardduty_filter.this) + length(aws_guardduty_ipset.this) + length(aws_guardduty_threatintelset.this) + length(aws_cloudcontrolapi_resource.entity_list) + length(terraform_data.entity_list) + length(aws_guardduty_malware_protection_plan.this) + length(module.scan_role) + length(aws_guardduty_publishing_destination.this) + length(aws_guardduty_organization_configuration.this) + length(aws_guardduty_organization_configuration_feature.this) + length(aws_guardduty_organization_admin_account.this) + length(aws_guardduty_member.this) + length(aws_guardduty_invite_accepter.this) + length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "Everything else is off."
  }
}

run "bucket_policy" {
  command = plan

  assert {
    condition     = output.bucket_policy_statements["GuardDutyWrite"].conditions[0].values == tolist(["111122223333"]) && length(output.bucket_policy_statements) == 2
    error_message = "Only this account may write."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    update_minutes             = 60
    features                   = { s3_events = true, rds_logins = true, rds_data_risk = true, runtime_monitoring = true, runtime_agents = ["ec2", "eks"], ai_protection = false }
    findings_export            = { bucket_name = "findings", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", prefix = "gd" }
    filters                    = { quiet = { archive = true, criteria = { type = { equals = ["a"] }, severity = { less_than = "4" } } }, seen = { position = 5, criteria = { type = { matches = ["b*"] } } } }
    trusted_ip_lists           = { office = { location = "s3://lists/office.txt" } }
    threat_ip_lists            = { bad = { location = "s3://lists/bad.txt", enabled = false } }
    malware_scans              = { uploads = { bucket_name = "uploads", prefixes = ["in/"], kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }, plain = { bucket_name = "plain", tag_files = false, role = { arn = "arn:aws:iam::111122223333:role/scan" } } }
    delegated_admin_account_id = "444455556666"
    organization               = { auto_enable = "NEW", features = { s3_events = true, runtime_monitoring = true, runtime_agents = ["ecs"] } }
    members                    = { partner = { account_id = "555566667777", email = "aws@example.com", invite = true, features = { lambda_network = true } }, plain = { account_id = "666677778888", email = "b@example.com" } }
    alerts                     = { ops = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }, all = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["medium", "low"], enabled = false } }
  }

  assert {
    condition     = aws_guardduty_detector_feature.this["S3_DATA_EVENTS"].status == "ENABLED" && aws_guardduty_detector_feature.this["LAMBDA_NETWORK_LOGS"].status == "DISABLED" && aws_guardduty_detector_feature.this["AI_PROTECTION"].status == "DISABLED" && !contains(keys(aws_guardduty_detector_feature.this), "AI_ANALYST") && { for extra in aws_guardduty_detector_feature.this["RUNTIME_MONITORING"].additional_configuration : extra.name => extra.status } == { EC2_AGENT_MANAGEMENT = "ENABLED", ECS_FARGATE_AGENT_MANAGEMENT = "DISABLED", EKS_ADDON_MANAGEMENT = "ENABLED" }
    error_message = "Each extra must be on or off as asked."
  }

  assert {
    condition     = aws_guardduty_publishing_destination.this[0].destination_arn == "arn:aws:s3:::findings/gd" && aws_guardduty_filter.this["quiet"].action == "ARCHIVE" && aws_guardduty_filter.this["quiet"].rank == 1 && aws_guardduty_filter.this["seen"].rank == 5 && !aws_guardduty_threatintelset.this["bad"].activate
    error_message = "Export, filters and lists."
  }

  assert {
    condition     = jsonencode(keys(module.scan_role)) == jsonencode(["uploads"]) && aws_guardduty_malware_protection_plan.this["plain"].role == "arn:aws:iam::111122223333:role/scan" && aws_guardduty_malware_protection_plan.this["plain"].actions[0].tagging[0].status == "DISABLED"
    error_message = "Two scans, one with your role."
  }

  assert {
    condition     = aws_guardduty_organization_configuration.this[0].auto_enable_organization_members == "NEW" && aws_guardduty_organization_configuration_feature.this["S3_DATA_EVENTS"].auto_enable == "NEW" && aws_guardduty_organization_configuration_feature.this["EKS_AUDIT_LOGS"].auto_enable == "NONE"
    error_message = "The organization must have its own extras."
  }

  assert {
    condition     = length(aws_guardduty_member.this) == 2 && aws_guardduty_member_detector_feature.this["partner/LAMBDA_NETWORK_LOGS"].status == "ENABLED" && length(aws_guardduty_member_detector_feature.this) == 6
    error_message = "Only one member has its own extras."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["all"].state == "DISABLED" && length(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern)["$or"]) == 4
    error_message = "Two alerts, one paused."
  }
}

run "only_a_scan" {
  command   = apply
  state_key = "scan"

  variables {
    create_detector = false
    malware_scans   = { a = { bucket_name = "uploads" } }
  }

  assert {
    condition     = length(aws_guardduty_detector.this) + length(aws_guardduty_detector_feature.this) == 0 && length(output.malware_scan_arns) == 1 && output.id == null
    error_message = "A scan works without GuardDuty."
  }
}

run "existing_detector" {
  command   = apply
  state_key = "existing"

  variables {
    create_detector        = false
    existing_detector_id   = "0123456789abcdef0123456789abcdef"
    accept_invitation_from = "444455556666"
    filters                = { a = { criteria = { type = { equals = ["a"] } } } }
  }

  assert {
    condition     = aws_guardduty_filter.this["a"].detector_id == "0123456789abcdef0123456789abcdef" && length(aws_guardduty_invite_accepter.this) == 1
    error_message = "The detector of somebody else is used."
  }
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
    name = join("", [for index in range(200) : "a"])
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

run "alerts_key_fails" {
  command = plan

  variables {
    alerts = { X = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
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

run "alerts_event_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "existing_detector_id_fails" {
  command = plan

  variables {
    create_detector      = false
    existing_detector_id = "x"
  }

  expect_failures = [var.existing_detector_id]
}

run "no_detector_fails" {
  command = plan

  variables {
    create_detector = false
    organization    = {}
  }

  expect_failures = [var.existing_detector_id]
}

run "update_minutes_fails" {
  command = plan

  variables {
    update_minutes = 30
  }

  expect_failures = [var.update_minutes]
}

run "features_agents_fails" {
  command = plan

  variables {
    features = { runtime_agents = ["ec2"] }
  }

  expect_failures = [var.features]
}

run "findings_export_fails" {
  command = plan

  variables {
    findings_export = { bucket_name = "a-bucket", kms_key_arn = "alias/x" }
  }

  expect_failures = [var.findings_export]
}

run "findings_export_bucket_fails" {
  command = plan

  variables {
    findings_export = { bucket_name = "A", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  }

  expect_failures = [var.findings_export]
}

run "filters_fails" {
  command = plan

  variables {
    filters = { a = { criteria = {} } }
  }

  expect_failures = [var.filters]
}

run "trusted_ip_lists_fails" {
  command = plan

  variables {
    trusted_ip_lists = { a = { location = "x" } }
  }

  expect_failures = [var.trusted_ip_lists]
}

run "trusted_ip_lists_two_fails" {
  command = plan

  variables {
    trusted_ip_lists = { a = { location = "s3://a/a" }, b = { location = "s3://a/b" } }
  }

  expect_failures = [var.trusted_ip_lists]
}

run "threat_ip_lists_fails" {
  command = plan

  variables {
    threat_ip_lists = { a = { location = "s3://a/a", format = "PDF" } }
  }

  expect_failures = [var.threat_ip_lists]
}

run "threat_ip_lists_many_fails" {
  command = plan

  variables {
    threat_ip_lists = { for index in range(7) : "a${index}" => { location = "s3://a/a" } }
  }

  expect_failures = [var.threat_ip_lists]
}

run "malware_scans_fails" {
  command = plan

  variables {
    malware_scans = { A = { bucket_name = "a-bucket" } }
  }

  expect_failures = [var.malware_scans]
}

run "malware_scans_key_fails" {
  command = plan

  variables {
    malware_scans = { a = { bucket_name = "a-bucket", kms_key_arn = "x" } }
  }

  expect_failures = [var.malware_scans]
}

run "delegated_admin_account_id_fails" {
  command = plan

  variables {
    delegated_admin_account_id = "1"
  }

  expect_failures = [var.delegated_admin_account_id]
}

run "organization_fails" {
  command = plan

  variables {
    organization = { auto_enable = "SOME" }
  }

  expect_failures = [var.organization]
}

run "organization_features_fails" {
  command = plan

  variables {
    organization = { features = { rds_data_risk = true } }
  }

  expect_failures = [var.organization]
}

run "members_fails" {
  command = plan

  variables {
    members = { a = { account_id = "1", email = "a@example.com" } }
  }

  expect_failures = [var.members]
}

run "members_features_fails" {
  command = plan

  variables {
    members = { a = { account_id = "444455556666", email = "a@example.com", features = { ai_analyst = true } } }
  }

  expect_failures = [var.members]
}

run "accept_invitation_from_fails" {
  command = plan

  variables {
    accept_invitation_from = "1"
  }

  expect_failures = [var.accept_invitation_from]
}

run "permissions_boundary_arn_fails" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "alert_with_one_event" {
  command = plan

  variables {
    alerts = { one = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["critical"] } }
  }

  assert {
    condition     = !can(jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern)["$or"]) && jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern).source[0] == "aws.guardduty" && jsondecode(aws_cloudwatch_event_rule.alert["one"].event_pattern)["detail-type"][0] == "GuardDuty Finding"
    error_message = "EventBridge ignores $or with one entry, so one event stands alone."
  }
}

run "entity_lists" {
  command   = apply
  state_key = "all"

  variables {
    tags                 = { Team = "security" }
    trusted_entity_lists = { offices = { location = "s3://shop-lists/offices.txt", bucket_owner = "444455556666" } }
    threat_entity_lists  = { offices = { location = "s3://shop-lists/bad.csv", format = "OTX_CSV", enabled = false } }
  }

  assert {
    condition = aws_cloudcontrolapi_resource.entity_list["trusted/offices"].type_name == "AWS::GuardDuty::TrustedEntitySet" && jsondecode(aws_cloudcontrolapi_resource.entity_list["trusted/offices"].desired_state) == {
      DetectorId          = "0123456789abcdef0123456789abcdef"
      Name                = "shop-dev-main-offices"
      Format              = "TXT"
      Location            = "s3://shop-lists/offices.txt"
      Activate            = true
      ExpectedBucketOwner = "444455556666"
      Tags = [
        { Key = "Application", Value = "shop" },
        { Key = "Environment", Value = "dev" },
        { Key = "ManagedBy", Value = "Terraform" },
        { Key = "Name", Value = "shop-dev-main-offices" },
        { Key = "Team", Value = "security" },
      ]
    }
    error_message = "Every field of a trusted list must reach AWS."
  }

  assert {
    condition     = aws_cloudcontrolapi_resource.entity_list["threat/offices"].type_name == "AWS::GuardDuty::ThreatEntitySet" && jsondecode(aws_cloudcontrolapi_resource.entity_list["threat/offices"].desired_state).Format == "OTX_CSV" && jsondecode(aws_cloudcontrolapi_resource.entity_list["threat/offices"].desired_state).Activate == false && !can(jsondecode(aws_cloudcontrolapi_resource.entity_list["threat/offices"].desired_state).ExpectedBucketOwner)
    error_message = "A paused threat list with the same name must be a list of its own, and AWS checks the owner by itself."
  }

  assert {
    condition     = output.id == run.defaults.id
    error_message = "The detector must stay."
  }
}

run "entity_list_with_a_new_file" {
  command   = apply
  state_key = "all"

  variables {
    tags                 = { Team = "security" }
    trusted_entity_lists = { offices = { location = "s3://shop-lists/offices-2.txt", bucket_owner = "444455556666" } }
    threat_entity_lists  = { offices = { location = "s3://shop-lists/bad.csv", format = "OTX_CSV", enabled = false } }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.entity_list["trusted/offices"].desired_state).Location == "s3://shop-lists/offices-2.txt" && terraform_data.entity_list["trusted/offices"].output.location == "s3://shop-lists/offices-2.txt" && output.id == run.defaults.id
    error_message = "A new file must reach the list and what makes it again."
  }
}

run "entity_lists_off" {
  command   = apply
  state_key = "all"

  assert {
    condition     = length(aws_cloudcontrolapi_resource.entity_list) == 0 && output.id == run.defaults.id
    error_message = "The lists must go and the detector must stay."
  }
}

run "entity_lists_limits" {
  command = plan

  variables {
    trusted_entity_lists = { a = { location = "s3://abc/${join("", [for index in range(291) : "a"])}" } }
    threat_entity_lists  = { for index in range(6) : "list_${index}" => { location = "s3://shop-lists/${index}.txt" } }
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.entity_list) == 7
    error_message = "One trusted and six threat lists with a location of 300 characters must work."
  }
}

run "trusted_entity_lists_key_fails" {
  command = plan

  variables {
    trusted_entity_lists = { "a b" = { location = "s3://shop-lists/a.txt" } }
  }

  expect_failures = [var.trusted_entity_lists]
}

run "trusted_entity_lists_length_fails" {
  command = plan

  variables {
    trusted_entity_lists = { (join("", [for index in range(290) : "a"])) = { location = "s3://shop-lists/a.txt" } }
  }

  expect_failures = [var.trusted_entity_lists]
}

run "trusted_entity_lists_location_fails" {
  command = plan

  variables {
    trusted_entity_lists = { a = { location = "https://example.com/a.txt" } }
  }

  expect_failures = [var.trusted_entity_lists]
}

run "trusted_entity_lists_long_location_fails" {
  command = plan

  variables {
    trusted_entity_lists = { a = { location = "s3://abc/${join("", [for index in range(292) : "a"])}" } }
  }

  expect_failures = [var.trusted_entity_lists]
}

run "trusted_entity_lists_format_fails" {
  command = plan

  variables {
    trusted_entity_lists = { a = { location = "s3://shop-lists/a.txt", format = "PDF" } }
  }

  expect_failures = [var.trusted_entity_lists]
}

run "trusted_entity_lists_bucket_owner_fails" {
  command = plan

  variables {
    trusted_entity_lists = { a = { location = "s3://shop-lists/a.txt", bucket_owner = "1" } }
  }

  expect_failures = [var.trusted_entity_lists]
}

run "trusted_entity_lists_many_fails" {
  command = plan

  variables {
    trusted_entity_lists = { for index in range(2) : "a${index}" => { location = "s3://shop-lists/a.txt" } }
  }

  expect_failures = [var.trusted_entity_lists]
}

run "threat_entity_lists_key_fails" {
  command = plan

  variables {
    threat_entity_lists = { "a b" = { location = "s3://shop-lists/a.txt" } }
  }

  expect_failures = [var.threat_entity_lists]
}

run "threat_entity_lists_length_fails" {
  command = plan

  variables {
    threat_entity_lists = { (join("", [for index in range(290) : "a"])) = { location = "s3://shop-lists/a.txt" } }
  }

  expect_failures = [var.threat_entity_lists]
}

run "threat_entity_lists_location_fails" {
  command = plan

  variables {
    threat_entity_lists = { a = { location = "https://example.com/a.txt" } }
  }

  expect_failures = [var.threat_entity_lists]
}

run "threat_entity_lists_long_location_fails" {
  command = plan

  variables {
    threat_entity_lists = { a = { location = "s3://abc/${join("", [for index in range(292) : "a"])}" } }
  }

  expect_failures = [var.threat_entity_lists]
}

run "threat_entity_lists_format_fails" {
  command = plan

  variables {
    threat_entity_lists = { a = { location = "s3://shop-lists/a.txt", format = "PDF" } }
  }

  expect_failures = [var.threat_entity_lists]
}

run "threat_entity_lists_bucket_owner_fails" {
  command = plan

  variables {
    threat_entity_lists = { a = { location = "s3://shop-lists/a.txt", bucket_owner = "1" } }
  }

  expect_failures = [var.threat_entity_lists]
}

run "threat_entity_lists_many_fails" {
  command = plan

  variables {
    threat_entity_lists = { for index in range(7) : "a${index}" => { location = "s3://shop-lists/a.txt" } }
  }

  expect_failures = [var.threat_entity_lists]
}

run "entity_lists_without_detector_fails" {
  command = plan

  variables {
    create_detector     = false
    threat_entity_lists = { a = { location = "s3://shop-lists/a.txt" } }
  }

  expect_failures = [var.existing_detector_id]
}
