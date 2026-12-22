mock_provider "aws" {
  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  # private_zone is optional and not computed in the provider schema, so a mock cannot set it (it
  # stays null). The private zone postcondition is covered by tests/sandbox (run
  # "private_zone_fails"), not here.
  mock_data "aws_route53_zone" {
    defaults = {
      zone_id = "Z0123456789ABCDEFGHIJ"
      name    = "example.com"
      arn     = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
    }
  }

  mock_resource "aws_acm_certificate" {
    defaults = {
      arn = "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      domain_validation_options = [
        {
          domain_name           = "example.com"
          resource_record_name  = "_a1.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_b1.acm-validations.aws."
        },
        {
          domain_name           = "*.example.com"
          resource_record_name  = "_a1.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_b1.acm-validations.aws."
        },
        {
          domain_name           = "www.example.com"
          resource_record_name  = "_a2.www.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_b2.acm-validations.aws."
        },
        {
          domain_name           = "api.example.com"
          resource_record_name  = "_a3.api.example.com."
          resource_record_type  = "CNAME"
          resource_record_value = "_b3.acm-validations.aws."
        },
      ]
    }
  }

  mock_resource "aws_route53_record" {
    defaults = {
      fqdn = "_a1.example.com"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-web-days_to_expiry"
    }
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "web"
  certificate = { domain_name = "example.com" }
  validation  = { zone_id = "Z0123456789ABCDEFGHIJ" }
}

# Baseline

run "defaults" {
  assert {
    condition     = aws_acm_certificate.this.domain_name == "example.com" && aws_acm_certificate.this.validation_method == "DNS" && aws_acm_certificate.this.key_algorithm == "RSA_2048"
    error_message = "The minimal call requests a DNS-validated RSA_2048 certificate for the domain."
  }

  assert {
    condition     = aws_acm_certificate.this.tags == tomap({ Application = "orders", Environment = "dev", Name = "orders-dev-web", ManagedBy = "Terraform" })
    error_message = "The certificate carries the four governance tags."
  }

  assert {
    condition     = keys(aws_route53_record.validation) == ["example.com"]
    error_message = "One validation record per input name, keyed by the name."
  }

  assert {
    condition = alltrue([
      aws_route53_record.validation["example.com"].zone_id == "Z0123456789ABCDEFGHIJ",
      aws_route53_record.validation["example.com"].name == "_a1.example.com.",
      aws_route53_record.validation["example.com"].type == "CNAME",
      aws_route53_record.validation["example.com"].records == toset(["_b1.acm-validations.aws."]),
      aws_route53_record.validation["example.com"].ttl == 60,
      aws_route53_record.validation["example.com"].allow_overwrite,
    ])
    error_message = "The validation record is the ACM CNAME in the zone, TTL 60, allow_overwrite true."
  }

  assert {
    condition     = length(data.aws_route53_zone.this) == 1 && length(aws_acm_certificate_validation.this.validation_record_fqdns) == 1
    error_message = "The zone is read and the validation resource waits on the written record."
  }

  assert {
    condition     = aws_acm_certificate_validation.this.timeouts.create == "75m"
    error_message = "The default validation timeout is 75m."
  }

  assert {
    condition     = output.name == "orders-dev-web" && output.domain_name == "example.com" && length(output.validation_record_fqdns) == 1
    error_message = "name, domain_name and validation_record_fqdns outputs."
  }

  assert {
    condition     = output.alarm_arns == {} && length(module.alarms) == 0
    error_message = "Alarms are off by default."
  }
}

run "arn_equality" {
  assert {
    condition     = output.arn == aws_acm_certificate.this.arn && output.id == output.arn && output.arn == "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "arn and id both come from the validation resource and equal the certificate ARN."
  }

  assert {
    condition     = aws_acm_certificate_validation.this.certificate_arn == aws_acm_certificate.this.arn
    error_message = "The validation resource validates this certificate."
  }
}

run "tags_merge_governance_wins" {
  variables {
    tags = { CostCentre = "platform", Name = "override", ManagedBy = "someone" }
  }

  assert {
    condition     = aws_acm_certificate.this.tags == tomap({ CostCentre = "platform", Application = "orders", Environment = "dev", Name = "orders-dev-web", ManagedBy = "Terraform" })
    error_message = "Caller tags are added; governance tags win."
  }
}

run "environment_is_a_label" {
  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_acm_certificate.this.key_algorithm == "RSA_2048" && keys(aws_route53_record.validation) == ["example.com"] && output.alarm_arns == {}
    error_message = "prod changes no default."
  }

  assert {
    condition     = output.name == "orders-prod-web" && aws_acm_certificate.this.tags["Environment"] == "prod"
    error_message = "environment only changes the name and the Environment tag."
  }
}

run "no_kms_key_input" {
  command = plan

  # The minimal call has no kms_key_arn: ACM protects private keys with the AWS managed aws/acm key
  # and offers no customer managed key option (README, KMS exemption).
  assert {
    condition     = output.name == "orders-dev-web"
    error_message = "The module plans without a KMS key input."
  }
}

# Names and validation records

run "apex_and_wildcard_share_one_record" {
  variables {
    certificate = { domain_name = "example.com", subject_alternative_names = ["*.example.com", "www.example.com"] }
  }

  assert {
    condition     = keys(aws_route53_record.validation) == ["example.com", "www.example.com"]
    error_message = "The wildcard record is dropped when its base name is listed."
  }

  # The mock provider skips the provider's CustomizeDiff that adds domain_name to this set (and ACM
  # returns the common name in SubjectAlternativeNames), so here the set holds only the names the
  # module sends. Against AWS it also holds example.com; see the output description.
  assert {
    condition     = aws_acm_certificate.this.subject_alternative_names == toset(["*.example.com", "www.example.com"])
    error_message = "The certificate still covers the wildcard."
  }

  assert {
    condition     = output.domain_validation_options["*.example.com"] == output.domain_validation_options["example.com"] && output.domain_validation_options["www.example.com"] == { name = "_a2.www.example.com.", type = "CNAME", value = "_b2.acm-validations.aws." }
    error_message = "domain_validation_options is keyed by name with { name, type, value }."
  }

  assert {
    condition     = length(output.validation_record_fqdns) == 2 && length(aws_acm_certificate_validation.this.validation_record_fqdns) <= 2
    error_message = "Two records are written and passed to the validation resource."
  }
}

run "wildcard_only" {
  variables {
    certificate = { domain_name = "*.example.com" }
  }

  assert {
    condition     = keys(aws_route53_record.validation) == ["*.example.com"] && aws_route53_record.validation["*.example.com"].name == "_a1.example.com."
    error_message = "A wildcard without its base name keeps its own record."
  }
}

run "uppercase_input_is_lowercased" {
  variables {
    certificate = { domain_name = "Example.COM", subject_alternative_names = ["WWW.Example.com", "example.com"] }
  }

  assert {
    condition     = aws_acm_certificate.this.domain_name == "example.com" && aws_acm_certificate.this.subject_alternative_names == toset(["www.example.com"])
    error_message = "Names are lowercased, and domain_name is not repeated in the alternative names sent to ACM."
  }

  assert {
    condition     = keys(aws_route53_record.validation) == ["example.com", "www.example.com"] && output.domain_name == "example.com"
    error_message = "Record keys are lowercased input names."
  }
}

run "records_off" {
  variables {
    certificate = { domain_name = "example.org" }
    validation  = { create_dns_records = false }
  }

  assert {
    condition     = length(aws_route53_record.validation) == 0 && length(data.aws_route53_zone.this) == 0
    error_message = "No records and no zone lookup when create_dns_records = false."
  }

  assert {
    condition     = aws_acm_certificate_validation.this.validation_record_fqdns == null && output.validation_record_fqdns == []
    error_message = "The validation resource waits without record FQDNs; the output is empty."
  }

  assert {
    condition     = output.arn == aws_acm_certificate.this.arn && length(output.domain_validation_options) > 0
    error_message = "The ARN and the validation options are still exported for external DNS."
  }
}

run "records_off_skips_zone_checks" {
  variables {
    certificate = { domain_name = "example.org" }
    validation  = { create_dns_records = false, zone_id = "Z0123456789ABCDEFGHIJ" }
  }

  assert {
    condition     = length(data.aws_route53_zone.this) == 0 && length(aws_route53_record.validation) == 0
    error_message = "The zone is not read (so example.org outside example.com passes) when the module writes no records."
  }
}

run "custom_timeout_and_key_algorithm" {
  variables {
    certificate = { domain_name = "example.com", key_algorithm = "EC_prime256v1" }
    validation  = { zone_id = "Z0123456789ABCDEFGHIJ", timeout = "2h" }
  }

  assert {
    condition     = aws_acm_certificate.this.key_algorithm == "EC_prime256v1" && aws_acm_certificate_validation.this.timeouts.create == "2h"
    error_message = "key_algorithm and timeout pass through."
  }
}

# Region guard

run "us_east_1_guard_passes_in_us_east_1" {
  variables {
    certificate = { domain_name = "example.com", require_us_east_1 = true }
  }

  assert {
    condition     = output.arn == aws_acm_certificate.this.arn
    error_message = "require_us_east_1 passes when the provider's Region is us-east-1."
  }
}

run "us_east_1_guard_fails_elsewhere" {
  command = plan

  variables {
    certificate = { domain_name = "example.com", require_us_east_1 = true }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "eu-west-1", name = "eu-west-1" }
  }

  expect_failures = [aws_acm_certificate.this]
}

run "us_east_1_not_required_elsewhere" {
  command = plan

  override_data {
    target = data.aws_region.current
    values = { region = "eu-west-1", name = "eu-west-1" }
  }

  assert {
    condition     = keys(aws_route53_record.validation) == ["example.com"]
    error_message = "Without require_us_east_1 any Region is accepted."
  }
}

# Zone checks

run "zone_name_with_trailing_dot" {
  override_data {
    target = data.aws_route53_zone.this
    values = { zone_id = "Z0123456789ABCDEFGHIJ", name = "Example.com." }
  }

  variables {
    certificate = { domain_name = "example.com", subject_alternative_names = ["*.example.com", "api.example.com"] }
  }

  assert {
    condition     = keys(aws_route53_record.validation) == ["api.example.com", "example.com"]
    error_message = "A zone name with a trailing period or capitals still matches."
  }
}

run "subdomain_zone" {
  override_data {
    target = data.aws_route53_zone.this
    values = { zone_id = "Z0123456789ABCDEFGHIJ", name = "www.example.com" }
  }

  variables {
    certificate = { domain_name = "www.example.com" }
  }

  assert {
    condition     = keys(aws_route53_record.validation) == ["www.example.com"]
    error_message = "A name equal to the zone name is inside the zone."
  }
}

run "name_outside_zone_fails" {
  command = plan

  variables {
    certificate = { domain_name = "example.com", subject_alternative_names = ["example.org"] }
  }

  expect_failures = [data.aws_route53_zone.this]
}

run "name_sharing_zone_suffix_fails" {
  command = plan

  variables {
    certificate = { domain_name = "badexample.com" }
  }

  expect_failures = [data.aws_route53_zone.this]
}

run "wildcard_outside_zone_fails" {
  command = plan

  variables {
    certificate = { domain_name = "example.com", subject_alternative_names = ["*.example.net"] }
  }

  expect_failures = [data.aws_route53_zone.this]
}

run "zone_id_too_long_fails" {
  command = plan

  variables {
    validation = { zone_id = "Z0123456789ABCDEFGHIJKLMNOPQRSTUV" }
  }

  expect_failures = [var.validation]
}

# Alarms

run "alarms_on" {
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" }
    tags   = { CostCentre = "platform" }
  }

  assert {
    condition     = keys(module.alarms) == ["this"] && keys(output.alarm_arns) == ["days_to_expiry"] && module.alarms["this"].alarm_names["days_to_expiry"] == "orders-dev-web-days_to_expiry"
    error_message = "The alarm child is at key \"this\"; one alarm keyed days_to_expiry, named <rendered>-days_to_expiry."
  }

  assert {
    condition = alltrue([
      local.alarms["days_to_expiry"].namespace == "AWS/CertificateManager",
      local.alarms["days_to_expiry"].metric_name == "DaysToExpiry",
      local.alarms["days_to_expiry"].dimensions == { CertificateArn = output.arn },
      local.alarms["days_to_expiry"].statistic == "Minimum",
      local.alarms["days_to_expiry"].period == 86400,
      local.alarms["days_to_expiry"].evaluation_periods == 1,
      local.alarms["days_to_expiry"].comparison_operator == "LessThanThreshold",
      local.alarms["days_to_expiry"].threshold == 30,
      local.alarms["days_to_expiry"].treat_missing_data == "ignore",
    ])
    error_message = "DaysToExpiry on the validated ARN, daily Minimum below 30, missing data ignored."
  }
}

run "alarms_threshold_override" {
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", thresholds = { days_to_expiry = 45 } }
  }

  assert {
    condition     = local.alarms["days_to_expiry"].threshold == 45
    error_message = "thresholds overrides the default by key."
  }
}

run "alarms_disabled_key" {
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", disabled = ["days_to_expiry"] }
  }

  assert {
    condition     = output.alarm_arns == {} && local.alarms == {}
    error_message = "disabled skips the key."
  }
}

run "alarms_without_topic_warns" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [check.alarm_notifications]
}

run "alarms_unknown_threshold_key_fails" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", thresholds = { expiry = 10 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled_key_fails" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", disabled = ["days_to_expire"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_zero_fails" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", thresholds = { days_to_expiry = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_negative_fails" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", thresholds = { days_to_expiry = -5 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_bad_topic_fails" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "ops-topic" }
  }

  expect_failures = [var.alarms]
}

# Identity inputs

run "environment_qa_fails" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "application_invalid_fails" {
  command = plan

  variables {
    application = "orders app"
  }

  expect_failures = [var.application]
}

run "name_invalid_fails" {
  command = plan

  variables {
    name = "web/cert"
  }

  expect_failures = [var.name]
}

run "rendered_name_too_long_fails" {
  command = plan

  variables {
    name = join("", [for index in range(250) : "n"])
  }

  expect_failures = [var.name]
}

run "tags_too_many_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

# Standard 12: the limit counts the caller's keys plus the 4 governance keys (union). 43 caller keys
# are 47 distinct keys with the governance tags, so the plan fails.
run "tags_plus_governance_over_limit_fails" {
  command = plan

  variables {
    tags = { for index in range(43) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

# A caller key that repeats a governance key is counted once: 42 own keys plus the 4 governance
# keys are 46 distinct keys, so the plan passes and the governance values still win.
run "tags_union_at_limit_passes" {
  command = plan

  variables {
    tags = merge({ for index in range(42) : "key${index}" => "value" }, { Application = "x", Environment = "x", Name = "x", ManagedBy = "x" })
  }

  assert {
    condition     = length(aws_acm_certificate.this.tags) == 46 && aws_acm_certificate.this.tags["ManagedBy"] == "Terraform" && aws_acm_certificate.this.tags["Name"] != "x"
    error_message = "46 distinct keys including the governance keys must pass, with the governance values winning."
  }
}

run "tags_aws_prefix_fails" {
  command = plan

  variables {
    tags = { "AWS:owner" = "me" }
  }

  expect_failures = [var.tags]
}

# Certificate validations (spec section 5, items 1 to 6)

run "domain_name_null_fails" {
  command = plan

  variables {
    certificate = { domain_name = null }
  }

  expect_failures = [var.certificate]
}

run "domain_name_too_long_fails" {
  command = plan

  variables {
    # 53 + 12 = 65 characters.
    certificate = { domain_name = "${join("", [for index in range(53) : "a"])}.example.com" }
  }

  expect_failures = [var.certificate]
}

run "domain_name_64_characters_passes" {
  command   = plan
  state_key = "domain_name_64_characters_passes"

  variables {
    certificate = { domain_name = "${join("", [for index in range(52) : "a"])}.example.com" }
  }

  assert {
    condition     = length(aws_acm_certificate.this.domain_name) == 64
    error_message = "A 64-character domain_name is accepted."
  }
}

run "san_too_long_fails" {
  command = plan

  variables {
    # 4 x 63 + 4 periods + example.com = 267 characters.
    certificate = {
      domain_name               = "example.com"
      subject_alternative_names = ["${join(".", [for label in range(4) : join("", [for index in range(63) : "a"])])}.example.com"]
    }
  }

  expect_failures = [var.certificate]
}

run "name_inner_wildcard_fails" {
  command = plan

  variables {
    certificate = { domain_name = "example.com", subject_alternative_names = ["foo.*.example.com"] }
  }

  expect_failures = [var.certificate]
}

run "name_double_wildcard_fails" {
  command = plan

  variables {
    certificate = { domain_name = "*.*.example.com" }
  }

  expect_failures = [var.certificate]
}

run "name_partial_wildcard_fails" {
  command = plan

  variables {
    certificate = { domain_name = "www*.example.com" }
  }

  expect_failures = [var.certificate]
}

run "name_underscore_fails" {
  command = plan

  variables {
    certificate = { domain_name = "a_b.example.com" }
  }

  expect_failures = [var.certificate]
}

run "name_leading_hyphen_fails" {
  command = plan

  variables {
    certificate = { domain_name = "example.com", subject_alternative_names = ["-api.example.com"] }
  }

  expect_failures = [var.certificate]
}

run "name_label_too_long_fails" {
  command = plan

  variables {
    certificate = { domain_name = "example.com", subject_alternative_names = ["${join("", [for index in range(64) : "a"])}.example.com"] }
  }

  expect_failures = [var.certificate]
}

run "name_single_label_fails" {
  command = plan

  variables {
    certificate = { domain_name = "localhost" }
  }

  expect_failures = [var.certificate]
}

run "domain_name_trailing_period_fails" {
  command = plan

  variables {
    certificate = { domain_name = "example.com." }
  }

  expect_failures = [var.certificate]
}

run "san_trailing_period_fails" {
  command = plan

  variables {
    certificate = { domain_name = "example.com", subject_alternative_names = ["www.example.com."] }
  }

  expect_failures = [var.certificate]
}

run "too_many_names_fails" {
  command = plan

  variables {
    # domain_name plus 100 alternative names = 101 distinct names.
    certificate = { domain_name = "example.com", subject_alternative_names = [for index in range(100) : "host${index}.example.com"] }
  }

  expect_failures = [var.certificate]
}

run "one_hundred_names_passes" {
  command   = plan
  state_key = "one_hundred_names_passes"

  variables {
    certificate = { domain_name = "example.com", subject_alternative_names = [for index in range(99) : "host${index}.example.com"] }
  }

  assert {
    condition     = length(aws_route53_record.validation) == 100
    error_message = "100 distinct names are accepted, one record each."
  }
}

run "key_algorithm_rsa_4096_fails" {
  command = plan

  variables {
    certificate = { domain_name = "example.com", key_algorithm = "RSA_4096" }
  }

  expect_failures = [var.certificate]
}

run "key_algorithm_ec_secp521r1_fails" {
  command = plan

  variables {
    certificate = { domain_name = "example.com", key_algorithm = "EC_secp521r1" }
  }

  expect_failures = [var.certificate]
}

# Validation object (spec section 5, items 7 to 9)

run "records_without_zone_fails" {
  command = plan

  variables {
    validation = {}
  }

  expect_failures = [var.validation]
}

run "zone_id_empty_fails" {
  command = plan

  variables {
    validation = { zone_id = "" }
  }

  expect_failures = [var.validation]
}

run "timeout_not_a_duration_fails" {
  command = plan

  variables {
    validation = { zone_id = "Z0123456789ABCDEFGHIJ", timeout = "75 minutes" }
  }

  expect_failures = [var.validation]
}

run "timeout_empty_fails" {
  command = plan

  variables {
    validation = { zone_id = "Z0123456789ABCDEFGHIJ", timeout = "" }
  }

  expect_failures = [var.validation]
}
