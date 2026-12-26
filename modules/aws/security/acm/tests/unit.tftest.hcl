variables {
  application = "shop"
  environment = "dev"
  name        = "web"
  domain_name = "example.com"
}

mock_provider "aws" {
  mock_resource "aws_acm_certificate" {
    defaults = {
      arn = "arn:aws:acm:eu-west-1:111122223333:certificate/mocked"
      domain_validation_options = [
        { domain_name = "example.com", resource_record_name = "_a.example.com.", resource_record_type = "CNAME", resource_record_value = "_a.acm-validations.aws." },
        { domain_name = "*.example.com", resource_record_name = "_a.example.com.", resource_record_type = "CNAME", resource_record_value = "_a.acm-validations.aws." },
        { domain_name = "www.example.net", resource_record_name = "_b.www.example.net.", resource_record_type = "CNAME", resource_record_value = "_b.acm-validations.aws." },
      ]
    }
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

  variables {
    zone_id = "Z0123456789"

  }

  assert {
    condition     = aws_acm_certificate.this.validation_method == "DNS" && aws_acm_certificate.this.key_algorithm == "RSA_2048" && aws_acm_certificate.this.options[0].export == "DISABLED" && aws_acm_certificate.this.options[0].certificate_transparency_logging_preference == "ENABLED"
    error_message = "The certificate must be free, public and checked by DNS."
  }

  assert {
    condition     = keys(aws_route53_record.validation) == ["example.com"] && aws_route53_record.validation["example.com"].name == "_a.example.com" && aws_route53_record.validation["example.com"].zone_id == "Z0123456789" && aws_acm_certificate_validation.this[0].timeouts.create == "75m"
    error_message = "The record must be written, and the apply must wait."
  }

  assert {
    condition     = output.arn == aws_acm_certificate_validation.this[0].certificate_arn && output.id == output.arn && aws_acm_certificate.this.tags["Name"] == "shop-dev-web" && length(output.alarm_arns) + length(output.alert_rule_arns) == 0
    error_message = "The ARN must wait for the certificate, and alarms are off."
  }
}

run "many_names_and_alarms" {
  command   = apply
  state_key = "all"

  variables {
    zone_id        = "Z0123456789"
    other_names    = ["*.example.com", "www.example.net"]
    other_zone_ids = { "www.example.net" = "Z9999999999" }
    key_algorithm  = "EC_prime256v1"
    exportable     = true
    alarms         = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", thresholds = { days_to_expiry = 20 } }
    alerts         = { renew = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }, all = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["available"], enabled = false } }
  }

  assert {
    condition     = toset(keys(aws_route53_record.validation)) == toset(["example.com", "www.example.net"]) && aws_route53_record.validation["www.example.net"].zone_id == "Z9999999999"
    error_message = "A wildcard shares the record of its domain, and each name goes to its zone."
  }

  assert {
    condition     = aws_acm_certificate.this.options[0].export == "ENABLED" && aws_acm_certificate.this.key_algorithm == "EC_prime256v1"
    error_message = "Export and key must follow the input."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["days_to_expiry"]) && local.alarms["days_to_expiry"].threshold == 20 && length(jsondecode(aws_cloudwatch_event_rule.alert["renew"].event_pattern)["detail-type"]) == 3 && aws_cloudwatch_event_rule.alert["all"].state == "DISABLED"
    error_message = "Alarm and alerts must exist."
  }
}

run "alarms_off_again" {
  command   = apply
  state_key = "all"

  variables {
    zone_id = "Z0123456789"

  }

  assert {
    condition     = length(output.alarm_arns) + length(output.alert_rule_arns) == 0
    error_message = "Alarm and alerts must go again."
  }
}

run "dns_elsewhere" {
  command = apply

  variables {
    validation   = "dns_elsewhere"
    wait_minutes = 0
  }

  assert {
    condition     = length(aws_route53_record.validation) + length(aws_acm_certificate_validation.this) == 0 && output.arn == "arn:aws:acm:eu-west-1:111122223333:certificate/mocked" && output.validation_records["example.com"].values == tolist(["_a.acm-validations.aws."])
    error_message = "The records must be an output, and nothing waits."
  }
}

run "email" {
  command = apply

  variables {
    validation   = "email"
    other_names  = ["shop.example.com"]
    email_domain = "example.com"
  }

  assert {
    condition     = aws_acm_certificate.this.validation_method == "EMAIL" && length(aws_acm_certificate.this.validation_option) == 2 && length(aws_route53_record.validation) == 0 && length(aws_acm_certificate_validation.this) == 1
    error_message = "The mail must go to the domain."
  }
}

run "private_ca" {
  command = apply

  variables {
    private_ca       = { arn = "arn:aws:acm-pca:eu-west-1:111122223333:certificate-authority/11111111-1111-4111-8111-111111111111", renew_days_before = 90 }
    key_algorithm    = "RSA_4096"
    transparency_log = false
  }

  assert {
    condition     = aws_acm_certificate.this.certificate_authority_arn != null && aws_acm_certificate.this.early_renewal_duration == "P90D" && length(aws_route53_record.validation) + length(aws_acm_certificate_validation.this) == 0 && length(output.validation_records) == 0 && aws_acm_certificate.this.options[0].certificate_transparency_logging_preference == "DISABLED"
    error_message = "A private certificate needs no proof."
  }
}

run "application_fails" {
  command = plan

  variables {
    zone_id     = "Z0123456789"
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    zone_id     = "Z0123456789"
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    name    = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    name    = join("", [for index in range(200) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    tags    = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    tags    = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "domain_name_fails" {
  command = plan

  variables {
    zone_id     = "Z0123456789"
    domain_name = "Example.com"
  }

  expect_failures = [var.domain_name]
}

run "domain_name_length_fails" {
  command = plan

  variables {
    zone_id     = "Z0123456789"
    domain_name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.example.com"
  }

  expect_failures = [var.domain_name]
}

run "other_names_fails" {
  command = plan

  variables {
    zone_id     = "Z0123456789"
    other_names = ["a b"]
  }

  expect_failures = [var.other_names]
}

run "other_names_twice_fails" {
  command = plan

  variables {
    zone_id     = "Z0123456789"
    other_names = ["example.com"]
  }

  expect_failures = [var.other_names]
}

run "other_names_count_fails" {
  command = plan

  variables {
    zone_id     = "Z0123456789"
    other_names = [for index in range(100) : "a${index}.example.com"]
  }

  expect_failures = [var.other_names]
}

run "validation_fails" {
  command = plan

  variables {
    validation = "http"
  }

  expect_failures = [var.validation]
}

run "validation_with_ca_fails" {
  command = plan

  variables {
    validation = "email"
    private_ca = { arn = "arn:aws:acm-pca:eu-west-1:111122223333:certificate-authority/11111111-1111-4111-8111-111111111111" }
  }

  expect_failures = [var.validation]
}

run "zone_missing_fails" {
  command = plan

  expect_failures = [var.zone_id]
}

run "zone_id_fails" {
  command = plan

  variables {
    zone_id = "example.com"
  }

  expect_failures = [var.zone_id]
}

run "other_zone_fails" {
  command = plan

  variables {
    zone_id        = "Z0123456789"
    other_zone_ids = { "x.example.com" = "Z1" }
  }

  expect_failures = [var.other_zone_ids]
}

run "email_domain_fails" {
  command = plan

  variables {
    zone_id      = "Z0123456789"
    email_domain = "example.com"
  }

  expect_failures = [var.email_domain]
}

run "wait_minutes_fails" {
  command = plan

  variables {
    zone_id      = "Z0123456789"
    wait_minutes = -1
  }

  expect_failures = [var.wait_minutes]
}

run "key_algorithm_fails" {
  command = plan

  variables {
    zone_id       = "Z0123456789"
    key_algorithm = "RSA_4096"
  }

  expect_failures = [var.key_algorithm]
}

run "exportable_with_ca_fails" {
  command = plan

  variables {
    exportable = true
    private_ca = { arn = "arn:aws:acm-pca:eu-west-1:111122223333:certificate-authority/11111111-1111-4111-8111-111111111111" }
  }

  expect_failures = [var.exportable]
}

run "private_ca_fails" {
  command = plan

  variables {
    private_ca = { arn = "x" }
  }

  expect_failures = [var.private_ca]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    alarms  = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    alarms  = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    alarms  = { thresholds = { days_to_expiry = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alert_key_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    alerts  = { A = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alert_topic_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    alerts  = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alert_event_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    alerts  = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}
