# Unit tests for network/route53/zone. Mock providers only: no credentials, no AWS calls.
# Default provider: the stack's Region (eu-west-1). Alias aws.us_east_1: us-east-1. Account 111122223333.
# override_during = plan gives computed attributes (zone ID, DS records, ARNs) mock values at plan.

mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_vpc" {
    defaults = {
      arn                  = "arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0123456789abcdef0"
      owner_id             = "111122223333"
      enable_dns_support   = true
      enable_dns_hostnames = true
    }
  }

  mock_resource "aws_route53_zone" {
    defaults = {
      zone_id             = "Z0123456789ABCDEFGHIJ"
      arn                 = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
      name_servers        = ["ns-1.awsdns-01.org", "ns-2.awsdns-02.co.uk", "ns-3.awsdns-03.com", "ns-4.awsdns-04.net"]
      primary_name_server = "ns-1.awsdns-01.org"
    }
  }
}

mock_provider "aws" {
  alias           = "us_east_1"
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/route53/example.com"
    }
  }

  mock_resource "aws_route53_query_log" {
    defaults = {
      arn = "arn:aws:route53:::queryloggingconfig/11111111-2222-3333-4444-555555555555"
    }
  }

  mock_resource "aws_route53_key_signing_key" {
    defaults = {
      ds_record     = "12345 13 2 0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF"
      dnskey_record = "257 3 13 bW9ja19wdWJsaWNfa2V5"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-public-dns-mock"
    }
  }
}

# Every DNSSEC signing key read in this file is a valid ECC_NIST_P256 SIGN_VERIFY key unless a run
# overrides it.
override_data {
  target = data.aws_kms_key.signing
  values = {
    arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
    key_state      = "Enabled"
    enabled        = true
    key_manager    = "CUSTOMER"
    key_spec       = "ECC_NIST_P256"
    key_usage      = "SIGN_VERIFY"
    aws_account_id = "111122223333"
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "public-dns"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  zone = {
    domain_name = "example.com"
    type        = "public"
  }
}

# ---------------------------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------------------------

run "public_minimal" {
  command = plan

  assert {
    condition     = aws_route53_zone.this.name == "example.com" && aws_route53_zone.this.force_destroy == false && aws_route53_zone.this.delegation_set_id == null
    error_message = "The public zone is example.com with force_destroy false and no delegation set."
  }

  assert {
    condition     = length(aws_route53_zone.this.vpc) == 0
    error_message = "A public zone has no VPC associations."
  }

  assert {
    condition     = aws_route53_zone.this.enable_accelerated_recovery == false
    error_message = "Accelerated recovery is set explicitly to false on a public zone by default."
  }

  assert {
    condition     = length(module.query_log_group) == 1 && length(aws_route53_query_log.this) == 1
    error_message = "Query logging is on by default for a public zone."
  }

  assert {
    condition     = module.query_log_group["this"].name == "/aws/route53/example.com" && module.query_log_group["this"].kms_key_arn == var.kms_key_arn
    error_message = "The query log group is /aws/route53/<domain_name>, encrypted with kms_key_arn."
  }

  assert {
    condition     = aws_route53_query_log.this["this"].cloudwatch_log_group_arn == module.query_log_group["this"].arn && aws_route53_query_log.this["this"].zone_id == "Z0123456789ABCDEFGHIJ"
    error_message = "The query log config points the zone at the module's log group."
  }

  assert {
    condition     = length(aws_route53_key_signing_key.this) == 0 && length(aws_route53_hosted_zone_dnssec.this) == 0 && length(data.aws_kms_key.signing) == 0
    error_message = "DNSSEC is off by default: no KSK, no DNSSEC resource, no signing key read."
  }

  assert {
    condition     = length(module.alarms) == 0 && output.alarm_arns == {}
    error_message = "Alarms are off by default."
  }

  assert {
    condition     = length(data.aws_vpc.this) == 0
    error_message = "No VPC is read for a public zone."
  }
}

run "outputs_shape" {
  command = plan

  assert {
    condition     = output.id == "Z0123456789ABCDEFGHIJ" && output.arn == "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
    error_message = "id is the zone ID and arn the zone ARN."
  }

  assert {
    condition     = output.name == "example.com"
    error_message = "name is the zone's DNS name."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "kms_key_arn is the caller's key, read back by the inline key check."
  }

  assert {
    condition     = length(output.name_servers) == 4
    error_message = "name_servers lists the zone's name servers."
  }

  assert {
    condition     = output.query_log_group_name == "/aws/route53/example.com" && output.query_log_group_arn == "arn:aws:logs:us-east-1:111122223333:log-group:/aws/route53/example.com"
    error_message = "The query log group outputs are set when logging is on."
  }

  assert {
    condition     = output.dnssec_signing_status == null && output.dnssec_ds_records == {} && output.dnssec_dnskey_records == {}
    error_message = "DNSSEC outputs are null or empty when DNSSEC is off."
  }
}

run "governance_tags_win" {
  command = plan

  variables {
    tags = {
      Name      = "override"
      ManagedBy = "someone"
      Team      = "dns"
    }
  }

  assert {
    condition     = aws_route53_zone.this.tags["Name"] == "orders-dev-public-dns" && aws_route53_zone.this.tags["ManagedBy"] == "Terraform"
    error_message = "Governance tags (Name, ManagedBy) override caller tags."
  }

  assert {
    condition     = aws_route53_zone.this.tags["Application"] == "orders" && aws_route53_zone.this.tags["Environment"] == "dev" && aws_route53_zone.this.tags["Team"] == "dns"
    error_message = "Application, Environment and caller tags are applied."
  }
}

run "zone_settings_pass_through" {
  command = plan

  variables {
    zone = {
      domain_name       = "example.com"
      type              = "public"
      comment           = "Public zone"
      force_destroy     = true
      delegation_set_id = "N1PA6795SAMPLE"
      timeouts          = { create = "4h", update = "4h", delete = "45m" }
    }
  }

  assert {
    condition     = aws_route53_zone.this.comment == "Public zone" && aws_route53_zone.this.force_destroy == true && aws_route53_zone.this.delegation_set_id == "N1PA6795SAMPLE"
    error_message = "comment, force_destroy and delegation_set_id reach the zone."
  }

  assert {
    condition     = aws_route53_zone.this.timeouts.create == "4h" && aws_route53_zone.this.timeouts.update == "4h" && aws_route53_zone.this.timeouts.delete == "45m"
    error_message = "zone.timeouts reach the zone."
  }
}

run "private_zone" {
  command = plan

  variables {
    name = "private-dns"
    zone = {
      domain_name = "internal.example.com"
      type        = "private"
      vpc_ids = {
        core   = "vpc-0123456789abcdef0"
        shared = "vpc-0fedcba9876543210"
      }
    }
  }

  assert {
    condition     = length(aws_route53_zone.this.vpc) == 2 && toset([for vpc in aws_route53_zone.this.vpc : vpc.vpc_id]) == toset(["vpc-0123456789abcdef0", "vpc-0fedcba9876543210"])
    error_message = "A private zone associates every VPC in zone.vpc_ids inline."
  }

  assert {
    condition     = length(data.aws_vpc.this) == 2
    error_message = "Each VPC is read for the DNS attribute check."
  }

  assert {
    condition     = length(module.query_log_group) == 0 && length(aws_route53_query_log.this) == 0 && output.query_log_group_arn == null && output.query_log_group_name == null
    error_message = "Query logging defaults to off for a private zone."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "kms_key_arn is required and read back on a private zone too."
  }
}

run "private_zone_logging_false" {
  command = plan

  variables {
    zone = {
      domain_name = "internal.example.com"
      type        = "private"
      vpc_ids     = { core = "vpc-0123456789abcdef0" }
    }
    logging = { create = false }
  }

  assert {
    condition     = length(module.query_log_group) == 0 && length(aws_route53_query_log.this) == 0
    error_message = "logging.create = false is accepted on a private zone."
  }
}

run "logging_off_public" {
  command = plan

  variables {
    logging = { create = false }
  }

  assert {
    condition     = length(module.query_log_group) == 0 && length(aws_route53_query_log.this) == 0 && output.query_log_group_arn == null
    error_message = "logging.create = false turns query logging off on a public zone."
  }
}

run "logging_retention_override" {
  command = plan

  variables {
    logging = { create = true, retention_in_days = 365 }
  }

  assert {
    condition     = length(module.query_log_group) == 1 && length(aws_route53_query_log.this) == 1
    error_message = "logging.create = true creates the query log on a public zone."
  }
}

run "accelerated_recovery_public" {
  command = plan

  variables {
    ha = { accelerated_recovery = true }
  }

  assert {
    condition     = aws_route53_zone.this.enable_accelerated_recovery == true
    error_message = "ha.accelerated_recovery = true reaches the public zone."
  }
}

run "dnssec_one_key" {
  command = plan

  variables {
    dnssec = {
      create = true
      key_signing_keys = {
        ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" }
      }
    }
  }

  assert {
    condition     = keys(aws_route53_key_signing_key.this) == ["ksk_2026"] && aws_route53_key_signing_key.this["ksk_2026"].name == "ksk_2026"
    error_message = "The KSK is named by its stable map key."
  }

  assert {
    condition     = aws_route53_key_signing_key.this["ksk_2026"].status == "ACTIVE" && aws_route53_key_signing_key.this["ksk_2026"].key_management_service_arn == "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
    error_message = "The KSK is ACTIVE by default and wraps the checked signing key."
  }

  assert {
    condition     = aws_route53_key_signing_key.this["ksk_2026"].hosted_zone_id == "Z0123456789ABCDEFGHIJ"
    error_message = "The KSK belongs to the module's zone."
  }

  assert {
    condition     = length(aws_route53_hosted_zone_dnssec.this) == 1 && aws_route53_hosted_zone_dnssec.this["this"].signing_status == "SIGNING" && aws_route53_hosted_zone_dnssec.this["this"].hosted_zone_id == "Z0123456789ABCDEFGHIJ"
    error_message = "DNSSEC signing is enabled on the zone."
  }

  assert {
    condition     = output.dnssec_signing_status == "SIGNING" && keys(output.dnssec_ds_records) == ["ksk_2026"] && keys(output.dnssec_dnskey_records) == ["ksk_2026"]
    error_message = "DNSSEC outputs are keyed by KSK name."
  }

  assert {
    condition     = startswith(output.dnssec_ds_records["ksk_2026"], "12345 13 2 ") && startswith(output.dnssec_dnskey_records["ksk_2026"], "257 ")
    error_message = "The DS and DNSKEY records come from the KSK."
  }
}

run "dnssec_two_keys" {
  command = plan

  variables {
    dnssec = {
      create = true
      key_signing_keys = {
        ksk_old = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" }
        ksk_new = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/2b3c4d5e-6f7a-4b8c-9d0e-1f2a3b4c5d6e", status = "INACTIVE" }
      }
    }
  }

  override_data {
    target = data.aws_kms_key.signing["ksk_new"]
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/2b3c4d5e-6f7a-4b8c-9d0e-1f2a3b4c5d6e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "ECC_NIST_P256"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition     = length(aws_route53_key_signing_key.this) == 2 && aws_route53_key_signing_key.this["ksk_old"].status == "ACTIVE" && aws_route53_key_signing_key.this["ksk_new"].status == "INACTIVE"
    error_message = "Two KSKs are created with their own status."
  }

  assert {
    condition     = aws_route53_key_signing_key.this["ksk_new"].key_management_service_arn == "arn:aws:kms:us-east-1:111122223333:key/2b3c4d5e-6f7a-4b8c-9d0e-1f2a3b4c5d6e"
    error_message = "Each KSK wraps its own signing key."
  }

  assert {
    condition     = toset(keys(output.dnssec_ds_records)) == toset(["ksk_old", "ksk_new"])
    error_message = "dnssec_ds_records has one entry per KSK."
  }
}

run "dnssec_not_signing_inactive_keys" {
  command = plan

  variables {
    dnssec = {
      create         = true
      signing_status = "NOT_SIGNING"
      key_signing_keys = {
        ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d", status = "INACTIVE" }
      }
    }
  }

  assert {
    condition     = aws_route53_hosted_zone_dnssec.this["this"].signing_status == "NOT_SIGNING" && aws_route53_key_signing_key.this["ksk_2026"].status == "INACTIVE"
    error_message = "NOT_SIGNING with only inactive keys is accepted (the AWS disable order)."
  }

  assert {
    condition     = output.dnssec_signing_status == "NOT_SIGNING"
    error_message = "dnssec_signing_status reports NOT_SIGNING."
  }
}

run "alarms_with_dnssec" {
  command = plan

  variables {
    dnssec = {
      create = true
      key_signing_keys = {
        ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" }
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:dns-alarms"
      thresholds    = { dnssec_ksk_needing_action = 2 }
    }
  }

  assert {
    condition     = length(module.alarms) == 1 && toset(keys(module.alarms["this"].alarm_names)) == toset(["dnssec_internal_failure", "dnssec_ksk_needing_action"])
    error_message = "Both DNSSEC alarms are created when alarms and DNSSEC are on."
  }

  assert {
    condition     = module.alarms["this"].alarm_names["dnssec_internal_failure"] == "orders-dev-public-dns-dnssec_internal_failure"
    error_message = "Alarm names are <rendered>-<key>."
  }

  assert {
    condition     = local.alarms["dnssec_ksk_needing_action"].threshold == 2 && local.alarms["dnssec_internal_failure"].threshold == 1
    error_message = "A threshold override replaces the default 1 for its key only."
  }

  assert {
    condition = alltrue([
      for alarm in values(local.alarms) :
      alarm.namespace == "AWS/Route53" && alarm.statistic == "Sum" && alarm.period == 14400 && alarm.evaluation_periods == 1 && alarm.comparison_operator == "GreaterThanOrEqualToThreshold" && alarm.treat_missing_data == "notBreaching" && alarm.dimensions == { HostedZoneId = "Z0123456789ABCDEFGHIJ" }
    ])
    error_message = "DNSSEC alarms use AWS/Route53, HostedZoneId, Sum over 14400 seconds, one period, >= threshold, missing data not breaching."
  }

  assert {
    condition     = local.alarms["dnssec_internal_failure"].metric_name == "DNSSECInternalFailure" && local.alarms["dnssec_ksk_needing_action"].metric_name == "DNSSECKeySigningKeysNeedingAction"
    error_message = "Alarm metrics are DNSSECInternalFailure and DNSSECKeySigningKeysNeedingAction."
  }

  assert {
    condition     = length(output.alarm_arns) == 2
    error_message = "alarm_arns has one entry per alarm."
  }
}

run "alarms_disabled_key" {
  command = plan

  variables {
    dnssec = {
      create = true
      key_signing_keys = {
        ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" }
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:dns-alarms"
      disabled      = ["dnssec_internal_failure"]
    }
  }

  assert {
    condition     = keys(module.alarms["this"].alarm_names) == ["dnssec_ksk_needing_action"]
    error_message = "alarms.disabled skips that key only."
  }
}

run "alarms_without_dnssec_create_none" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:dns-alarms"
    }
  }

  assert {
    condition     = length(module.alarms) == 0 && output.alarm_arns == {}
    error_message = "X11: alarms.create with DNSSEC off creates no alarms."
  }
}

run "alarms_without_topic_warns" {
  command = plan

  variables {
    dnssec = {
      create = true
      key_signing_keys = {
        ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" }
      }
    }
    alarms = { create = true }
  }

  expect_failures = [check.alarm_notifications]
}

# ---------------------------------------------------------------------------------------------
# Identity, name and tag validation
# ---------------------------------------------------------------------------------------------

run "environment_invalid_fails" {
  command = plan
  variables { environment = "qa" }
  expect_failures = [var.environment]
}

run "application_empty_fails" {
  command = plan
  variables { application = " " }
  expect_failures = [var.application]
}

run "application_colon_fails" {
  command = plan
  variables { application = "orders:api" }
  expect_failures = [var.application]
}

run "name_empty_fails" {
  command = plan
  variables { name = " " }
  expect_failures = [var.name]
}

run "name_star_fails" {
  command = plan
  variables { name = "dns*" }
  expect_failures = [var.name]
}

run "rendered_name_too_long_fails" {
  command = plan
  variables { name = "n${join("", [for i in range(220) : "x"])}" }
  expect_failures = [var.name]
}

run "tags_too_many_fails" {
  command = plan
  variables { tags = { for i in range(47) : "k${i}" => "v" } }
  expect_failures = [var.tags]
}

# Standard 12: the limit counts the caller's keys plus the 4 governance keys (union). 43 caller keys
# are 47 distinct keys with the governance tags, so the plan fails.
run "tags_plus_governance_over_limit_fails" {
  command = plan
  variables { tags = { for i in range(43) : "k${i}" => "v" } }
  expect_failures = [var.tags]
}

# A caller key that repeats a governance key is counted once: 42 own keys plus the 4 governance
# keys are 46 distinct keys, so the plan passes and the governance values still win.
run "tags_union_at_limit_passes" {
  command = plan
  variables { tags = merge({ for i in range(42) : "k${i}" => "v" }, { Application = "x", Environment = "x", Name = "x", ManagedBy = "x" }) }

  assert {
    condition     = length(aws_route53_zone.this.tags) == 46 && aws_route53_zone.this.tags["ManagedBy"] == "Terraform" && aws_route53_zone.this.tags["Name"] != "x"
    error_message = "46 distinct keys including the governance keys must pass, with the governance values winning."
  }
}

run "tags_aws_prefix_fails" {
  command = plan
  variables { tags = { "aws:owner" = "me" } }
  expect_failures = [var.tags]
}

run "tags_invalid_characters_fails" {
  command = plan
  variables { tags = { "team" = "dns|ops" } }
  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------------------------
# kms_key_arn (variable form and X8)
# ---------------------------------------------------------------------------------------------

run "kms_alias_fails" {
  command = plan
  variables { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/dns" }
  expect_failures = [var.kms_key_arn]
}

run "kms_key_id_fails" {
  command = plan
  variables { kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  expect_failures = [var.kms_key_arn]
}

run "kms_outside_us_east_1_fails" {
  command = plan
  variables { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  expect_failures = [var.kms_key_arn]
}

# ---------------------------------------------------------------------------------------------
# zone
# ---------------------------------------------------------------------------------------------

run "domain_uppercase_fails" {
  command = plan
  variables { zone = { domain_name = "Example.com", type = "public" } }
  expect_failures = [var.zone]
}

run "domain_single_label_fails" {
  command = plan
  variables { zone = { domain_name = "localhost", type = "public" } }
  expect_failures = [var.zone]
}

run "domain_wildcard_fails" {
  command = plan
  variables { zone = { domain_name = "*.example.com", type = "public" } }
  expect_failures = [var.zone]
}

run "domain_trailing_dot_fails" {
  command = plan
  variables { zone = { domain_name = "example.com.", type = "public" } }
  expect_failures = [var.zone]
}

run "domain_label_too_long_fails" {
  command = plan
  variables { zone = { domain_name = "${join("", [for i in range(64) : "a"])}.com", type = "public" } }
  expect_failures = [var.zone]
}

run "domain_too_long_fails" {
  command = plan
  variables { zone = { domain_name = "${join(".", [for i in range(5) : join("", [for j in range(60) : "a"])])}.com", type = "public" } }
  expect_failures = [var.zone]
}

run "zone_type_invalid_fails" {
  command = plan
  variables { zone = { domain_name = "example.com", type = "internal" } }
  expect_failures = [var.zone]
}

run "zone_comment_too_long_fails" {
  command = plan
  variables { zone = { domain_name = "example.com", type = "public", comment = join("", [for i in range(257) : "c"]) } }
  expect_failures = [var.zone]
}

run "delegation_set_id_too_long_fails" {
  command = plan
  variables { zone = { domain_name = "example.com", type = "public", delegation_set_id = join("", [for i in range(33) : "N"]) } }
  expect_failures = [var.zone]
}

run "vpc_id_invalid_fails" {
  command = plan
  variables { zone = { domain_name = "internal.example.com", type = "private", vpc_ids = { core = "vpc-xyz" } } }
  expect_failures = [var.zone]
}

run "vpc_ids_duplicate_fails" {
  command = plan
  variables { zone = { domain_name = "internal.example.com", type = "private", vpc_ids = { a = "vpc-0123456789abcdef0", b = "vpc-0123456789abcdef0" } } }
  expect_failures = [var.zone]
}

run "vpc_ids_too_many_fails" {
  command = plan
  variables { zone = { domain_name = "internal.example.com", type = "private", vpc_ids = { for i in range(301) : "v${i}" => format("vpc-%017x", i) } } }
  expect_failures = [var.zone]
}

run "private_with_delegation_set_fails" {
  command = plan
  variables { zone = { domain_name = "internal.example.com", type = "private", vpc_ids = { core = "vpc-0123456789abcdef0" }, delegation_set_id = "N1PA6795SAMPLE" } }
  expect_failures = [var.zone]
}

run "private_without_vpcs_fails" {
  command = plan
  variables { zone = { domain_name = "internal.example.com", type = "private" } }
  expect_failures = [var.zone]
}

run "public_with_vpcs_fails" {
  command = plan
  variables { zone = { domain_name = "example.com", type = "public", vpc_ids = { core = "vpc-0123456789abcdef0" } } }
  expect_failures = [var.zone]
}

run "zone_timeouts_invalid_fails" {
  command = plan
  variables { zone = { domain_name = "example.com", type = "public", timeouts = { create = "two hours" } } }
  expect_failures = [var.zone]
}

# ---------------------------------------------------------------------------------------------
# dnssec
# ---------------------------------------------------------------------------------------------

run "dnssec_signing_status_invalid_fails" {
  command = plan
  variables { dnssec = { create = true, signing_status = "ON", key_signing_keys = { ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" } } } }
  expect_failures = [var.dnssec]
}

run "dnssec_key_name_invalid_fails" {
  command = plan
  variables { dnssec = { create = true, key_signing_keys = { "ksk-2026" = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" } } } }
  expect_failures = [var.dnssec]
}

run "dnssec_key_status_invalid_fails" {
  command = plan
  variables {
    dnssec = {
      create = true
      key_signing_keys = {
        ksk_a = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" }
        ksk_b = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/2b3c4d5e-6f7a-4b8c-9d0e-1f2a3b4c5d6e", status = "ENABLED" }
      }
    }
  }
  expect_failures = [var.dnssec]
}

run "dnssec_key_arn_invalid_fails" {
  command = plan
  variables { dnssec = { create = true, key_signing_keys = { ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/dnssec" } } } }
  expect_failures = [var.dnssec]
}

run "dnssec_key_outside_us_east_1_fails" {
  command = plan
  variables { dnssec = { create = true, key_signing_keys = { ksk_2026 = { signing_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" } } } }
  expect_failures = [var.dnssec]
}

run "dnssec_key_arns_duplicate_fails" {
  command = plan
  variables {
    dnssec = {
      create = true
      key_signing_keys = {
        ksk_a = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" }
        ksk_b = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" }
      }
    }
  }
  expect_failures = [var.dnssec]
}

run "dnssec_three_keys_fails" {
  command = plan
  variables {
    dnssec = {
      create = true
      key_signing_keys = {
        ksk_a = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" }
        ksk_b = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/2b3c4d5e-6f7a-4b8c-9d0e-1f2a3b4c5d6e" }
        ksk_c = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/3c4d5e6f-7a8b-4c9d-8e0f-2a3b4c5d6e7f" }
      }
    }
  }
  expect_failures = [var.dnssec]
}

run "dnssec_no_keys_fails" {
  command = plan
  variables { dnssec = { create = true } }
  expect_failures = [var.dnssec]
}

run "dnssec_keys_while_off_fails" {
  command = plan
  variables { dnssec = { create = false, key_signing_keys = { ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" } } } }
  expect_failures = [var.dnssec]
}

run "dnssec_signing_without_active_key_fails" {
  command = plan
  variables { dnssec = { create = true, signing_status = "SIGNING", key_signing_keys = { ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d", status = "INACTIVE" } } } }
  expect_failures = [var.dnssec]
}

run "private_with_dnssec_fails" {
  command = plan
  variables {
    zone   = { domain_name = "internal.example.com", type = "private", vpc_ids = { core = "vpc-0123456789abcdef0" } }
    dnssec = { create = true, key_signing_keys = { ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" } } }
  }
  expect_failures = [var.dnssec]
}

# ---------------------------------------------------------------------------------------------
# logging, ha, alarms
# ---------------------------------------------------------------------------------------------

run "logging_retention_invalid_fails" {
  command = plan
  variables { logging = { retention_in_days = 10 } }
  expect_failures = [var.logging]
}

run "private_with_logging_fails" {
  command = plan
  variables {
    zone    = { domain_name = "internal.example.com", type = "private", vpc_ids = { core = "vpc-0123456789abcdef0" } }
    logging = { create = true }
  }
  expect_failures = [var.logging]
}

run "private_with_accelerated_recovery_fails" {
  command = plan
  variables {
    zone = { domain_name = "internal.example.com", type = "private", vpc_ids = { core = "vpc-0123456789abcdef0" } }
    ha   = { accelerated_recovery = true }
  }
  expect_failures = [var.ha]
}

run "alarms_topic_invalid_fails" {
  command = plan
  variables { alarms = { create = true, sns_topic_arn = "dns-alarms" } }
  expect_failures = [var.alarms]
}

run "alarms_disabled_unknown_key_fails" {
  command = plan
  variables { alarms = { create = true, disabled = ["dnssec_failure"] } }
  expect_failures = [var.alarms]
}

run "alarms_thresholds_unknown_key_fails" {
  command = plan
  variables { alarms = { create = true, thresholds = { query_volume = 5 } } }
  expect_failures = [var.alarms]
}

run "alarms_threshold_below_one_fails" {
  command = plan
  variables { alarms = { create = true, thresholds = { dnssec_internal_failure = 0 } } }
  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------------------------
# Data source checks: alias Region (X9), VPC DNS attributes (X10), inline key checks
# ---------------------------------------------------------------------------------------------

run "alias_not_us_east_1_fails" {
  command = plan

  override_data {
    target = data.aws_region.us_east_1
    values = {
      region = "eu-west-1"
    }
  }

  expect_failures = [data.aws_region.us_east_1]
}

run "vpc_dns_support_off_fails" {
  command = plan

  variables {
    zone = { domain_name = "internal.example.com", type = "private", vpc_ids = { core = "vpc-0123456789abcdef0" } }
  }

  override_data {
    target = data.aws_vpc.this
    values = {
      enable_dns_support   = false
      enable_dns_hostnames = true
    }
  }

  expect_failures = [data.aws_vpc.this]
}

run "vpc_dns_hostnames_off_fails" {
  command = plan

  variables {
    zone = { domain_name = "internal.example.com", type = "private", vpc_ids = { core = "vpc-0123456789abcdef0" } }
  }

  override_data {
    target = data.aws_vpc.this
    values = {
      enable_dns_support   = true
      enable_dns_hostnames = false
    }
  }

  expect_failures = [data.aws_vpc.this]
}

run "log_key_disabled_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "log_key_aws_managed_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "log_key_wrong_spec_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "log_key_wrong_usage_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

# The only account ID allowed in tests is 111122223333, so a non-matching sentinel stands in for
# another account; the postcondition compares the strings.
run "log_key_other_account_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "other-account"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "log_key_wrong_region_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "signing_key_disabled_fails" {
  command = plan

  variables {
    dnssec = { create = true, key_signing_keys = { ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" } } }
  }

  override_data {
    target = data.aws_kms_key.signing
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
      key_state      = "PendingDeletion"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "ECC_NIST_P256"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.signing]
}

run "signing_key_aws_managed_fails" {
  command = plan

  variables {
    dnssec = { create = true, key_signing_keys = { ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" } } }
  }

  override_data {
    target = data.aws_kms_key.signing
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "ECC_NIST_P256"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.signing]
}

run "signing_key_wrong_spec_fails" {
  command = plan

  variables {
    dnssec = { create = true, key_signing_keys = { ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" } } }
  }

  override_data {
    target = data.aws_kms_key.signing
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "ECC_NIST_P384"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.signing]
}

run "signing_key_wrong_usage_fails" {
  command = plan

  variables {
    dnssec = { create = true, key_signing_keys = { ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" } } }
  }

  override_data {
    target = data.aws_kms_key.signing
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "ECC_NIST_P256"
      key_usage      = "KEY_AGREEMENT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.signing]
}

run "signing_key_other_account_fails" {
  command = plan

  variables {
    dnssec = { create = true, key_signing_keys = { ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" } } }
  }

  override_data {
    target = data.aws_kms_key.signing
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "ECC_NIST_P256"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "other-account"
    }
  }

  expect_failures = [data.aws_kms_key.signing]
}

run "signing_key_wrong_region_fails" {
  command = plan

  variables {
    dnssec = { create = true, key_signing_keys = { ksk_2026 = { signing_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d" } } }
  }

  override_data {
    target = data.aws_kms_key.signing
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/1a2b3c4d-5e6f-4a7b-8c9d-0e1f2a3b4c5d"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "ECC_NIST_P256"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.signing]
}
