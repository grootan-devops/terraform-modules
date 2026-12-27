variables {
  application = "shop"
  environment = "dev"
  name        = "web"
  domain_name = "example.com"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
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

  mock_resource "aws_cloudcontrolapi_resource" {
    defaults = {
      id         = "arn:aws:acm:eu-west-1:111122223333:acme-endpoint/mocked"
      properties = "{\"EndpointUrl\":\"https://acm-acme-enroll.eu-west-1.api.aws/mocked/directory\"}"
    }
  }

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
    condition     = aws_acm_certificate.this[0].validation_method == "DNS" && aws_acm_certificate.this[0].key_algorithm == "RSA_2048" && aws_acm_certificate.this[0].options[0].export == "DISABLED" && aws_acm_certificate.this[0].options[0].certificate_transparency_logging_preference == "ENABLED"
    error_message = "The certificate must be free, public and checked by DNS."
  }

  assert {
    condition     = keys(aws_route53_record.validation) == ["example.com"] && aws_route53_record.validation["example.com"].name == "_a.example.com" && aws_route53_record.validation["example.com"].zone_id == "Z0123456789" && aws_acm_certificate_validation.this[0].timeouts.create == "75m"
    error_message = "The record must be written, and the apply must wait."
  }

  assert {
    condition     = output.arn == aws_acm_certificate_validation.this[0].certificate_arn && output.id == output.arn && aws_acm_certificate.this[0].tags["Name"] == "shop-dev-web" && length(output.alarm_arns) + length(output.alert_rule_arns) == 0 && length(aws_cloudcontrolapi_resource.acme_endpoint) + length(aws_cloudcontrolapi_resource.acme_domain) + length(aws_cloudcontrolapi_resource.acme_client) + length(aws_iam_role.acme_client) == 0 && output.acme_endpoint_arn == null && output.acme_directory_url == null && length(output.acme_client_arns) == 0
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
    condition     = aws_acm_certificate.this[0].options[0].export == "ENABLED" && aws_acm_certificate.this[0].key_algorithm == "EC_prime256v1"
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
    condition     = aws_acm_certificate.this[0].validation_method == "EMAIL" && length(aws_acm_certificate.this[0].validation_option) == 2 && length(aws_route53_record.validation) == 0 && length(aws_acm_certificate_validation.this) == 1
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
    condition     = aws_acm_certificate.this[0].certificate_authority_arn != null && aws_acm_certificate.this[0].early_renewal_duration == "P90D" && length(aws_route53_record.validation) + length(aws_acm_certificate_validation.this) == 0 && length(output.validation_records) == 0 && aws_acm_certificate.this[0].options[0].certificate_transparency_logging_preference == "DISABLED"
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

run "acme_with_defaults" {
  command   = apply
  state_key = "acme"

  variables {
    domain_name = null
    acme        = { domains = { "example.com" = {} }, clients = { certbot = {} } }
  }

  assert {
    condition     = length(aws_acm_certificate.this) + length(aws_acm_certificate_validation.this) + length(aws_route53_record.validation) == 0 && output.arn == null && output.id == null && length(output.validation_records) == 0
    error_message = "Without domain_name there must be no certificate."
  }

  assert {
    condition = aws_cloudcontrolapi_resource.acme_endpoint[0].type_name == "AWS::CertificateManager::AcmeEndpoint" && jsondecode(aws_cloudcontrolapi_resource.acme_endpoint[0].desired_state) == {
      AuthorizationBehavior = "PRE_APPROVED"
      Contact               = "NOT_REQUIRED"
      CertificateAuthority  = { PublicCertificateAuthority = { AllowedKeyAlgorithms = ["EC_secp384r1", "RSA_2048"] } }
      Tags                  = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-web" }]
    }
    error_message = "The endpoint must refuse the key type that AWS ends, and tag no certificates."
  }

  assert {
    condition     = aws_cloudcontrolapi_resource.acme_domain["example.com"].type_name == "AWS::CertificateManager::AcmeDomainValidation" && jsondecode(aws_cloudcontrolapi_resource.acme_domain["example.com"].desired_state).DomainName == "example.com" && jsondecode(aws_cloudcontrolapi_resource.acme_domain["example.com"].desired_state).PrevalidationOptions == { DnsPrevalidation = { DomainScope = { ExactDomain = "ENABLED", Subdomains = "DISABLED", Wildcards = "DISABLED" } } }
    error_message = "Only the domain itself must be allowed."
  }

  assert {
    condition     = aws_cloudcontrolapi_resource.acme_client["certbot"].type_name == "AWS::CertificateManager::AcmeExternalAccountBinding" && jsondecode(aws_cloudcontrolapi_resource.acme_client["certbot"].desired_state).Expiration == { Type = "DAYS", Value = 7 } && jsondecode(aws_cloudcontrolapi_resource.acme_client["certbot"].desired_state).AcmeEndpointArn == output.acme_endpoint_arn && jsondecode(aws_cloudcontrolapi_resource.acme_client["certbot"].desired_state).RoleArn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "Unused credentials must end after 7 days."
  }

  assert {
    condition = jsondecode(aws_iam_role_policy.acme_client["certbot"].policy).Statement == [{
      Sid      = "Issue"
      Effect   = "Allow"
      Action   = "acm:RequestCertificate"
      Resource = "arn:aws:acm:eu-west-1:111122223333:certificate/*"
      Condition = {
        StringEquals              = { "acm:CertificateKeyPairOrigin" = "ACME" }
        "ForAllValues:StringLike" = { "acm:DomainNames" = ["example.com"] }
      }
    }]
    error_message = "A client may only issue certificates for the domains of the endpoint."
  }

  assert {
    condition = jsondecode(aws_iam_role.acme_client["certbot"].assume_role_policy).Statement == [{
      Effect    = "Allow"
      Principal = { Service = "acm-acme.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession", "sts:SetSourceIdentity"]
      Condition = { StringLikeIfExists = { "sts:SourceIdentity" = "acm-acme-*" } }
    }] && startswith(aws_iam_role.acme_client["certbot"].name, "shop-dev-web-acme-certbot-")
    error_message = "Only the ACME service may use the role."
  }

  assert {
    condition     = output.acme_directory_url == "https://acm-acme-enroll.eu-west-1.api.aws/mocked/directory" && jsonencode(keys(output.acme_client_arns)) == jsonencode(["certbot"])
    error_message = "The address and the binding must be outputs."
  }
}

run "acme_every_field" {
  command   = apply
  state_key = "acme"

  variables {
    domain_name              = null
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    acme = {
      domains = {
        "example.com" = { zone_id = "Z0123456789", exact = false, subdomains = true, wildcards = true }
        "example.net" = { zone_id = "Z9999999999" }
      }
      clients = {
        team    = { names = ["*.shop.example.com", "www.example.com"], can_revoke = true, expires_after_days = 0, credential_version = 3, managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"] }
        all     = {}
        partner = { role = { arn = "arn:aws:iam::111122223333:role/partner" } }
      }
      key_algorithms   = ["RSA_2048"]
      contact_required = true
      certificate_tags = { Team = "web" }
    }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", thresholds = { issuance_failed = 5 } }
    alerts = { ending = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["expiring"] } }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.acme_endpoint[0].desired_state).Contact == "REQUIRED" && jsondecode(aws_cloudcontrolapi_resource.acme_endpoint[0].desired_state).CertificateTags == [{ Key = "Team", Value = "web" }] && jsondecode(aws_cloudcontrolapi_resource.acme_endpoint[0].desired_state).CertificateAuthority.PublicCertificateAuthority.AllowedKeyAlgorithms == ["RSA_2048"]
    error_message = "Every setting must reach the endpoint."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.acme_domain["example.com"].desired_state).PrevalidationOptions == { DnsPrevalidation = { DomainScope = { ExactDomain = "DISABLED", Subdomains = "ENABLED", Wildcards = "ENABLED" }, HostedZoneId = "Z0123456789" } } && jsondecode(aws_cloudcontrolapi_resource.acme_domain["example.net"].desired_state).PrevalidationOptions.DnsPrevalidation.HostedZoneId == "Z9999999999"
    error_message = "Each domain must have its scope and its zone."
  }

  assert {
    condition     = !can(jsondecode(aws_cloudcontrolapi_resource.acme_client["team"].desired_state).Expiration) && terraform_data.acme_client["team"].output.credential_version == 3 && jsondecode(aws_cloudcontrolapi_resource.acme_client["partner"].desired_state).RoleArn == "arn:aws:iam::111122223333:role/partner" && toset(keys(aws_iam_role.acme_client)) == toset(["all", "team"])
    error_message = "0 days must send no end, and your own role must be used."
  }

  assert {
    condition     = [for statement in jsondecode(aws_iam_role_policy.acme_client["team"].policy).Statement : statement.Sid] == ["Issue", "Tag", "Revoke"] && jsondecode(aws_iam_role_policy.acme_client["team"].policy).Statement[0].Condition["ForAllValues:StringLike"]["acm:DomainNames"] == ["*.shop.example.com", "www.example.com"] && jsondecode(aws_iam_role_policy.acme_client["all"].policy).Statement[0].Condition["ForAllValues:StringLike"]["acm:DomainNames"] == ["*.example.com", "example.net"] && alltrue([for statement in jsondecode(aws_iam_role_policy.acme_client["team"].policy).Statement : statement.Condition.StringEquals == { "acm:CertificateKeyPairOrigin" = "ACME" }])
    error_message = "A client must have only its names, may tag because the endpoint has tags, and may revoke only certificates of ACME."
  }

  assert {
    condition     = [for statement in jsondecode(aws_iam_role_policy.acme_client["all"].policy).Statement : statement.Sid] == ["Issue", "Tag"] && aws_iam_role.acme_client["team"].permissions_boundary == "arn:aws:iam::111122223333:policy/boundary" && aws_iam_role_policy_attachment.acme_client["team/0"].policy_arn == "arn:aws:iam::111122223333:policy/more"
    error_message = "Revoking is off by default, and the boundary and more policies must be on the role."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["issuance_failed"]) && local.alarms["issuance_failed"].threshold == 5 && local.alarms["issuance_failed"].dimensions["AcmeEndpointArn"] == output.acme_endpoint_arn && jsondecode(aws_cloudwatch_event_rule.alert["ending"].event_pattern) == { source = ["aws.acm"], "detail-type" = ["ACM Certificate Approaching Expiration"], detail = { AcmeEndpointArn = [output.acme_endpoint_arn] } }
    error_message = "Alarm and alert must watch only this endpoint."
  }
}

run "acme_without_clients" {
  command   = apply
  state_key = "acme"

  variables {
    domain_name = null
    acme        = { domains = { "example.com" = {} }, clients = null, key_algorithms = null, contact_required = null, certificate_tags = null }
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.acme_client) + length(aws_iam_role.acme_client) + length(output.alarm_arns) + length(output.alert_rule_arns) == 0 && length(aws_cloudcontrolapi_resource.acme_domain) == 1
    error_message = "Clients, alarm and alert must go, the endpoint must stay, and null must behave like not set."
  }
}

run "certificate_and_acme" {
  command   = apply
  state_key = "all"

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} } }
    alarms  = { create = true, disabled = ["issuance_failed"] }
    alerts  = { both = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["both"].event_pattern)["$or"] == [{ resources = ["arn:aws:acm:eu-west-1:111122223333:certificate/mocked"] }, { detail = { AcmeEndpointArn = ["arn:aws:acm:eu-west-1:111122223333:acme-endpoint/mocked"] } }] && jsonencode(keys(output.alarm_arns)) == jsonencode(["days_to_expiry"])
    error_message = "One alert must watch both, and one alarm can be off."
  }
}

run "acme_off_again" {
  command   = apply
  state_key = "all"

  variables {
    zone_id = "Z0123456789"
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.acme_endpoint) + length(aws_cloudcontrolapi_resource.acme_domain) == 0 && output.arn != null
    error_message = "The endpoint must go and the certificate must stay."
  }
}

run "acme_long_name" {
  command = plan

  variables {
    domain_name = null
    name        = join("", [for index in range(150) : "a"])
    acme        = { domains = { "example.com" = {} }, clients = { certbot = {} } }
  }

  assert {
    condition     = length(aws_iam_role.acme_client["certbot"].name) <= 64
    error_message = "A long role name must be shortened."
  }
}

run "acme_in_china" {
  command = plan

  variables {
    domain_name = null
    acme        = { domains = { "example.com" = {} }, clients = { certbot = {} } }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.acme_client["certbot"].policy).Statement[0].Resource == "arn:aws-cn:acm:eu-west-1:111122223333:certificate/*"
    error_message = "The ARN must have the partition of the account."
  }
}

run "nothing_fails" {
  command = plan

  variables {
    domain_name = null
  }

  expect_failures = [var.domain_name]
}

run "certificate_settings_without_domain_name_fails" {
  command = plan

  variables {
    domain_name = null
    exportable  = true
    acme        = { domains = { "example.com" = {} } }
  }

  expect_failures = [var.exportable]
}

run "other_names_without_domain_name_fails" {
  command = plan

  variables {
    domain_name = null
    other_names = ["www.example.com"]
    acme        = { domains = { "example.com" = {} } }
  }

  expect_failures = [var.other_names]
}

run "zone_without_domain_name_fails" {
  command = plan

  variables {
    domain_name = null
    zone_id     = "Z0123456789"
    acme        = { domains = { "example.com" = {} } }
  }

  expect_failures = [var.zone_id]
}

run "permissions_boundary_arn_fails" {
  command = plan

  variables {
    zone_id                  = "Z0123456789"
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "acme_no_domains_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = {} }
  }

  expect_failures = [var.acme]
}

run "acme_many_domains_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { for pair in setproduct(range(2), range(751)) : "a${pair[0]}-${pair[1]}.example.com" => {} } }
  }

  expect_failures = [var.acme]
}

run "acme_domain_name_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "*.example.com" = {} } }
  }

  expect_failures = [var.acme]
}

run "acme_domain_zone_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = { zone_id = "x" } } }
  }

  expect_failures = [var.acme]
}

run "acme_domain_scope_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = { exact = false } } }
  }

  expect_failures = [var.acme]
}

run "acme_client_key_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, clients = { A = {} } }
  }

  expect_failures = [var.acme]
}

run "acme_client_other_name_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, clients = { a = { names = ["example.org"] } } }
  }

  expect_failures = [var.acme]
}

run "acme_client_name_outside_scope_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, clients = { a = { names = ["www.example.com"] } } }
  }

  expect_failures = [var.acme]
}

run "acme_client_name_with_only_wildcards_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = { wildcards = true } }, clients = { a = { names = ["www.example.com"] } } }
  }

  expect_failures = [var.acme]
}

run "acme_client_no_names_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, clients = { a = { names = [] } } }
  }

  expect_failures = [var.acme]
}

run "acme_client_expiry_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, clients = { a = { expires_after_days = 1.5 } } }
  }

  expect_failures = [var.acme]
}

run "acme_client_credential_version_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, clients = { a = { credential_version = 0 } } }
  }

  expect_failures = [var.acme]
}

run "acme_client_role_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, clients = { a = { role = { arn = "x" } } } }
  }

  expect_failures = [var.acme]
}

run "acme_client_role_and_names_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, clients = { a = { names = ["example.com"], role = { arn = "arn:aws:iam::111122223333:role/a" } } } }
  }

  expect_failures = [var.acme]
}

run "acme_client_policy_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, clients = { a = { managed_policy_arns = ["x"] } } }
  }

  expect_failures = [var.acme]
}

run "acme_old_key_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, key_algorithms = ["EC_prime256v1"] }
  }

  expect_failures = [var.acme]
}

run "acme_no_key_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, key_algorithms = [] }
  }

  expect_failures = [var.acme]
}

run "acme_certificate_tags_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, certificate_tags = { "aws:x" = "y" } }
  }

  expect_failures = [var.acme]
}

run "acme_many_certificate_tags_fails" {
  command = plan

  variables {
    zone_id = "Z0123456789"
    acme    = { domains = { "example.com" = {} }, certificate_tags = { for index in range(51) : "k${index}" => "v" } }
  }

  expect_failures = [var.acme]
}
