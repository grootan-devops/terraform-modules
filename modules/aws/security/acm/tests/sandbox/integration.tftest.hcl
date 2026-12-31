variable "sandbox_domain" {
  type = string
}

variable "sandbox_zone_id" {
  type = string
}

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

run "no_change" {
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

run "acme_endpoint" {
  state_key = "acme"

  variables {
    acme = {
      domains = { "acme-sbx.${var.sandbox_domain}" = { zone_id = var.sandbox_zone_id, subdomains = true } }
      clients = { certbot = { expires_after_days = 1, can_revoke = true } }

      certificate_tags = { Sandbox = "acm-sbx" }
    }
    alarms = { create = true }
  }

  assert {
    condition     = can(regex(":acme-endpoint/", output.acme_endpoint_arn)) && startswith(output.acme_directory_url, "https://") && can(regex("/acme-external-account-binding/", output.acme_client_arns["certbot"]))
    error_message = "AWS must accept the endpoint, the domain, and the role of the client."
  }

  assert {
    condition     = !strcontains(lower(aws_cloudcontrolapi_resource.acme_client["certbot"].properties), "mackey")
    error_message = "The secret of the client must not be in the state."
  }
}

run "acme_endpoint_changed" {
  state_key = "acme"

  variables {
    acme = {
      domains = { "acme-sbx.${var.sandbox_domain}" = { zone_id = var.sandbox_zone_id, wildcards = true } }

      key_algorithms   = ["EC_secp384r1"]
      certificate_tags = { Sandbox = "acm-sbx" }
    }
  }

  assert {
    condition     = output.acme_endpoint_arn == run.acme_endpoint.acme_endpoint_arn && length(output.acme_client_arns) == 0 && jsondecode(aws_cloudcontrolapi_resource.acme_endpoint[0].properties).CertificateAuthority.PublicCertificateAuthority.AllowedKeyAlgorithms == ["EC_secp384r1"]
    error_message = "The endpoint must stay with its new key type, and the client must go."
  }
}
