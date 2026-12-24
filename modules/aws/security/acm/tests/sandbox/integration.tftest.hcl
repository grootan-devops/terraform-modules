provider "aws" {}

variables {
  application = "acm-sbx"
  environment = "dev"
  name        = "test"
}

run "issued_by_dns" {
  variables {
    domain_name = "acm-sbx.${var.sandbox_domain}"
    other_names = ["*.acm-sbx.${var.sandbox_domain}"]
    zone_id     = var.sandbox_zone_id
    alarms      = { create = true }
  }

  assert {
    condition     = can(regex(":certificate/", output.arn)) && length(output.alarm_arns) == 1
    error_message = "AWS must issue the certificate."
  }
}

run "second_plan_is_empty" {
  command = plan

  variables {
    domain_name = "acm-sbx.${var.sandbox_domain}"
    other_names = ["*.acm-sbx.${var.sandbox_domain}"]
    zone_id     = var.sandbox_zone_id
    alarms      = { create = true }
  }

  assert {
    condition     = output.arn == run.issued_by_dns.arn
    error_message = "A second plan must keep the certificate."
  }
}
