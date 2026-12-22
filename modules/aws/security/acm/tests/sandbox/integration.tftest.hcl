# Sandbox integration test. Requests a real public certificate (names go into Certificate
# Transparency logs) and writes real Route 53 records. Run only in a sandbox account, never in CI by
# default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region other than us-east-1>' \
#     -var 'sandbox_domain=<name delegated to the sandbox zone, such as acm-itest.example.net>' \
#     -var 'sandbox_zone_id=<public hosted zone ID for sandbox_domain>' \
#     -var 'sandbox_private_zone_id=<any private hosted zone ID in the account>' \
#     -var 'sandbox_alarm_topic_arn=<SNS topic ARN in sandbox_region>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# Facts this file checks, from the spec:
#   - DNS validation through the module's records reaches ISSUED within the timeout.
#   - The apex and wildcard share one record (two records for three names).
#   - A private hosted zone fails the plan (the provider's private_zone attribute cannot be mocked,
#     so the unit tests do not cover this postcondition).
#   - require_us_east_1 fails the plan outside us-east-1.
# Checked by hand after the run, before destroy if needed (spec open question 10): the DaysToExpiry
# metric appears in AWS/CertificateManager in sandbox_region for the certificate ARN, and when.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "acmsbx"
  environment = "dev"
  name        = "itest"
  certificate = {
    domain_name               = var.sandbox_domain
    subject_alternative_names = ["*.${var.sandbox_domain}", "www.${var.sandbox_domain}"]
  }
  validation = { zone_id = var.sandbox_zone_id }
  alarms     = { create = true, sns_topic_arn = var.sandbox_alarm_topic_arn }
}

run "issue" {
  assert {
    condition     = startswith(output.arn, "arn:aws:acm:${var.sandbox_region}:") && output.id == output.arn
    error_message = "The validated ARN is in the sandbox Region."
  }

  assert {
    condition     = length(output.validation_record_fqdns) == 2
    error_message = "Two records for the apex, the wildcard and www (apex and wildcard share one)."
  }

  assert {
    condition     = keys(output.alarm_arns) == ["days_to_expiry"]
    error_message = "The days_to_expiry alarm is created."
  }
}

# A plan refreshes the certificate, whose status in state was read before validation finished.
run "issued" {
  command = plan

  assert {
    condition     = aws_acm_certificate.this.status == "ISSUED"
    error_message = "The certificate is ISSUED after the validation resource returns."
  }

  assert {
    condition     = contains(keys(output.domain_validation_options), "*.${var.sandbox_domain}")
    error_message = "domain_validation_options lists every name, the wildcard included."
  }
}

run "private_zone_fails" {
  command   = plan
  state_key = "private_zone"

  variables {
    validation = { zone_id = var.sandbox_private_zone_id }
  }

  expect_failures = [data.aws_route53_zone.this]
}

run "us_east_1_guard_fails" {
  command   = plan
  state_key = "us_east_1_guard"

  variables {
    certificate = { domain_name = var.sandbox_domain, require_us_east_1 = true }
  }

  expect_failures = [aws_acm_certificate.this]
}
