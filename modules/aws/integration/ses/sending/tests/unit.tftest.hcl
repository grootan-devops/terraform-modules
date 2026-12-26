mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_cloudcontrolapi_resource" {
    defaults = {
      properties = "{\"DkimDNSTokenName1\":\"one._domainkey.shop.example.com\",\"DkimDNSTokenName2\":\"two._domainkey.shop.example.com\",\"DkimDNSTokenName3\":\"three._domainkey.shop.example.com\",\"DkimDNSTokenValue1\":\"one.dkim.us-east-1.amazonses.com\",\"DkimDNSTokenValue2\":\"two.dkim.us-east-1.amazonses.com\",\"DkimDNSTokenValue3\":\"three.dkim.us-east-1.amazonses.com\"}"
    }
  }

  mock_resource "aws_sesv2_email_identity" {
    defaults = {
      id  = "shop.example.com"
      arn = "arn:aws:ses:us-east-1:111122223333:identity/shop.example.com"
    }
  }

  mock_resource "aws_sesv2_configuration_set" {
    defaults = { arn = "arn:aws:ses:us-east-1:111122223333:configuration-set/shop-prod-email" }
  }

  mock_resource "aws_sesv2_multi_region_endpoint" {
    defaults = { endpoint_id = "abc123.x1y" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "govcloud"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-us-gov" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-gov-west-1" }
  }

  mock_data "aws_cloudcontrolapi_resource" {
    defaults = {
      properties = "{\"DkimDNSTokenName1\":\"a\",\"DkimDNSTokenName2\":\"b\",\"DkimDNSTokenName3\":\"c\",\"DkimDNSTokenValue1\":\"a\",\"DkimDNSTokenValue2\":\"b\",\"DkimDNSTokenValue3\":\"c\"}"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-us-gov:iam::111122223333:role/mocked" }
  }
}

variables {
  application = "shop"
  environment = "prod"
  name        = "email"
  identity    = "shop.example.com"
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_sesv2_email_identity.this.email_identity == "shop.example.com" && aws_sesv2_email_identity.this.configuration_set_name == "shop-prod-email" && aws_sesv2_email_identity.this.dkim_signing_attributes[0].next_signing_key_length == "RSA_2048_BIT"
    error_message = "The domain must use the configuration set and the longest DKIM key."
  }

  assert {
    condition     = aws_sesv2_configuration_set.this.configuration_set_name == "shop-prod-email" && aws_sesv2_configuration_set.this.delivery_options[0].tls_policy == "REQUIRE" && aws_sesv2_configuration_set.this.delivery_options[0].max_delivery_seconds == null && aws_sesv2_configuration_set.this.delivery_options[0].sending_pool_name == null && aws_sesv2_configuration_set.this.sending_options[0].sending_enabled && !aws_sesv2_configuration_set.this.reputation_options[0].reputation_metrics_enabled && aws_sesv2_configuration_set.this.suppression_options[0].suppressed_reasons == tolist(["BOUNCE", "COMPLAINT"]) && length(aws_sesv2_configuration_set.this.tracking_options) == 0 && length(aws_sesv2_configuration_set.this.vdm_options) == 0
    error_message = "TLS must be required, bad addresses suppressed, and nothing paid be on."
  }

  assert {
    condition     = aws_sesv2_configuration_set.this.tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-email", ManagedBy = "Terraform" }) && aws_sesv2_email_identity.this.tags == aws_sesv2_configuration_set.this.tags
    error_message = "Both must have the governance tags."
  }

  assert {
    condition     = aws_sesv2_email_identity_feedback_attributes.this.email_forwarding_enabled
    error_message = "Bounces must arrive as email."
  }

  assert {
    condition     = length(aws_sesv2_email_identity_mail_from_attributes.this) == 0 && length(aws_sesv2_email_identity_policy.this) == 0 && length(aws_sesv2_configuration_set_event_destination.this) == 0 && length(module.firehose_role) == 0 && length(aws_sesv2_dedicated_ip_pool.this) == 0 && length(aws_sesv2_dedicated_ip_assignment.this) == 0 && length(aws_sesv2_contact_list.this) == 0 && length(aws_cloudcontrolapi_resource.template) == 0 && length(aws_sesv2_tenant.this) == 0 && length(aws_sesv2_tenant_resource_association.this) == 0 && length(aws_sesv2_multi_region_endpoint.this) == 0 && length(output.alarm_arns) == 0
    error_message = "Nothing optional must exist, and no other account may send."
  }

  assert {
    condition     = data.aws_cloudcontrolapi_resource.identity[0].type_name == "AWS::SES::EmailIdentity" && data.aws_cloudcontrolapi_resource.identity[0].identifier == "shop.example.com"
    error_message = "The DKIM records must be read for this identity."
  }

  assert {
    condition     = output.dns_records == tomap({ dkim_1 = { name = "one._domainkey.shop.example.com", type = "CNAME", ttl = 1800, records = tolist(["one.dkim.us-east-1.amazonses.com"]) }, dkim_2 = { name = "two._domainkey.shop.example.com", type = "CNAME", ttl = 1800, records = tolist(["two.dkim.us-east-1.amazonses.com"]) }, dkim_3 = { name = "three._domainkey.shop.example.com", type = "CNAME", ttl = 1800, records = tolist(["three.dkim.us-east-1.amazonses.com"]) }, dmarc = { name = "_dmarc.shop.example.com", type = "TXT", ttl = 1800, records = tolist(["v=DMARC1; p=none"]) } })
    error_message = "The records must be DKIM with the hosted zone from AWS, and DMARC."
  }

  assert {
    condition     = output.id == "shop.example.com" && output.arn == "arn:aws:ses:us-east-1:111122223333:identity/shop.example.com" && output.configuration_set_name == "shop-prod-email" && output.configuration_set_arn == "arn:aws:ses:us-east-1:111122223333:configuration-set/shop-prod-email" && output.global_endpoint_id == null && length(output.template_names) == 0
    error_message = "The outputs must name the identity and the configuration set."
  }

  assert {
    condition     = jsondecode(output.sender_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "SendMail", Effect = "Allow", Action = ["ses:SendBulkEmail", "ses:SendEmail", "ses:SendRawEmail"], Resource = ["arn:aws:ses:us-east-1:111122223333:identity/shop.example.com", "arn:aws:ses:us-east-1:111122223333:configuration-set/shop-prod-email"] }] }
    error_message = "The sender may use this identity and configuration set only."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                      = null
    mail_from                 = null
    forward_feedback_by_email = null
    senders                   = null
    cognito_user_pools        = null
    require_tls               = null
    sending_enabled           = null
    max_delivery_seconds      = null
    reputation_metrics        = null
    tracking                  = null
    event_destinations        = null
    role                      = null
    managed_policy_arns       = null
    permissions_boundary_arn  = null
    dedicated_ips             = null
    deliverability_manager    = null
    contact_list              = null
    templates                 = null
    tenants                   = null
    global_endpoint           = null
    alarms                    = null
    dmarc                     = null
    suppressed_reasons        = null
  }

  assert {
    condition     = length(aws_sesv2_email_identity_mail_from_attributes.this) == 0 && length(aws_sesv2_email_identity_policy.this) == 0 && length(aws_sesv2_configuration_set_event_destination.this) == 0 && length(module.firehose_role) == 0 && length(aws_sesv2_dedicated_ip_pool.this) == 0 && length(aws_sesv2_dedicated_ip_assignment.this) == 0 && length(aws_sesv2_contact_list.this) == 0 && length(aws_cloudcontrolapi_resource.template) == 0 && length(aws_sesv2_tenant.this) == 0 && length(aws_sesv2_tenant_resource_association.this) == 0 && length(aws_sesv2_multi_region_endpoint.this) == 0 && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }

  assert {
    condition     = aws_sesv2_configuration_set.this.delivery_options[0].tls_policy == "REQUIRE" && length(aws_sesv2_configuration_set.this.suppression_options) == 0 && aws_sesv2_email_identity_feedback_attributes.this.email_forwarding_enabled
    error_message = "null in suppressed_reasons must leave it to the account."
  }

  assert {
    condition     = toset(keys(output.dns_records)) == toset(["dkim_1", "dkim_2", "dkim_3"])
    error_message = "dmarc = null must leave the DMARC record out."
  }
}

run "null_fields" {
  command = apply

  variables {
    dmarc         = { policy = null, report_address = null }
    mail_from     = { domain = "bounce.shop.example.com", reject_without_mx = null }
    tracking      = { domain = "click.shop.example.com", https = "optional", cdn_domain_name = null }
    alarms        = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    contact_list  = { description = null, topics = null }
    senders       = { Partner = { arns = ["arn:aws:iam::444455556666:root"], from_addresses = null } }
    dedicated_ips = { type = "managed", addresses = null, pool_name = null }
    templates     = { hello = { subject = "Hello", html = null, text = "Hello" } }

    event_destinations = {
      rules = { events = null, enabled = null, sns = null, firehose = null, event_bridge = true, cloudwatch = null }
    }
  }

  assert {
    condition     = output.dns_records["dmarc"].records == tolist(["v=DMARC1; p=none"]) && aws_sesv2_email_identity_mail_from_attributes.this[0].behavior_on_mx_failure == "USE_DEFAULT_VALUE" && output.dns_records["tracking"].records == tolist(["r.us-east-1.awstrack.me"])
    error_message = "null fields must be the same as not set."
  }

  assert {
    condition     = aws_sesv2_configuration_set_event_destination.this["rules"].event_destination[0].matching_event_types == toset(["BOUNCE", "COMPLAINT", "REJECT", "RENDERING_FAILURE"]) && aws_sesv2_configuration_set_event_destination.this["rules"].event_destination[0].enabled
    error_message = "The default events must be the problems."
  }

  assert {
    condition     = !can(jsondecode(aws_sesv2_email_identity_policy.this[0].policy).Statement[0].Condition) && length(aws_sesv2_contact_list.this[0].topic) == 0 && length(aws_sesv2_dedicated_ip_assignment.this) == 0
    error_message = "null lists must be empty."
  }
}

run "settings" {
  command   = apply
  state_key = "settings"

  variables {
    tags                   = { Team = "shop", Environment = "wrong" }
    mail_from              = { domain = "bounce.shop.example.com", reject_without_mx = true }
    dmarc                  = { policy = "reject", report_address = "dmarc@example.com" }
    require_tls            = false
    sending_enabled        = false
    max_delivery_seconds   = 300
    suppressed_reasons     = ["COMPLAINT"]
    reputation_metrics     = true
    tracking               = { domain = "click.shop.example.com", cdn_domain_name = "d111111abcdef8.cloudfront.net" }
    deliverability_manager = { engagement_metrics = false, optimized_shared_delivery = true }
  }

  assert {
    condition     = aws_sesv2_configuration_set.this.delivery_options[0].tls_policy == "OPTIONAL" && aws_sesv2_configuration_set.this.delivery_options[0].max_delivery_seconds == 300 && !aws_sesv2_configuration_set.this.sending_options[0].sending_enabled && aws_sesv2_configuration_set.this.reputation_options[0].reputation_metrics_enabled && aws_sesv2_configuration_set.this.suppression_options[0].suppressed_reasons == tolist(["COMPLAINT"])
    error_message = "Each setting must reach the configuration set."
  }

  assert {
    condition     = aws_sesv2_configuration_set.this.tracking_options[0].custom_redirect_domain == "click.shop.example.com" && aws_sesv2_configuration_set.this.tracking_options[0].https_policy == "REQUIRE" && aws_sesv2_configuration_set.this.vdm_options[0].dashboard_options[0].engagement_metrics == "DISABLED" && aws_sesv2_configuration_set.this.vdm_options[0].guardian_options[0].optimized_shared_delivery == "ENABLED"
    error_message = "Tracking must use HTTPS, and both deliverability settings must reach AWS."
  }

  assert {
    condition     = aws_sesv2_configuration_set.this.tags["Team"] == "shop" && aws_sesv2_configuration_set.this.tags["Environment"] == "prod"
    error_message = "The governance tags must win."
  }

  assert {
    condition     = aws_sesv2_email_identity_mail_from_attributes.this[0].mail_from_domain == "bounce.shop.example.com" && aws_sesv2_email_identity_mail_from_attributes.this[0].behavior_on_mx_failure == "REJECT_MESSAGE"
    error_message = "The MAIL FROM domain must reach AWS."
  }

  assert {
    condition     = output.dns_records["mail_from_mx"] == { name = "bounce.shop.example.com", type = "MX", ttl = 1800, records = tolist(["10 feedback-smtp.us-east-1.amazonses.com"]) } && output.dns_records["mail_from_spf"] == { name = "bounce.shop.example.com", type = "TXT", ttl = 1800, records = tolist(["v=spf1 include:amazonses.com ~all"]) }
    error_message = "MAIL FROM needs its MX and SPF record."
  }

  assert {
    condition     = output.dns_records["dmarc"].records == tolist(["v=DMARC1; p=reject; rua=mailto:dmarc@example.com"]) && output.dns_records["tracking"] == { name = "click.shop.example.com", type = "CNAME", ttl = 1800, records = tolist(["d111111abcdef8.cloudfront.net"]) }
    error_message = "DMARC and the CNAME to the CDN must be in the records."
  }
}

run "settings_off_again" {
  command   = apply
  state_key = "settings"

  assert {
    condition     = length(aws_sesv2_configuration_set.this.tracking_options) == 0 && length(aws_sesv2_configuration_set.this.vdm_options) == 0 && length(aws_sesv2_email_identity_mail_from_attributes.this) == 0 && aws_sesv2_configuration_set.this.delivery_options[0].tls_policy == "REQUIRE" && aws_sesv2_configuration_set.this.sending_options[0].sending_enabled && toset(keys(output.dns_records)) == toset(["dkim_1", "dkim_2", "dkim_3", "dmarc"]) && aws_sesv2_email_identity.this.email_identity == "shop.example.com"
    error_message = "Without the inputs only the identity and its set stay."
  }
}

run "tracking_open_only" {
  command = apply

  variables {
    tracking               = { domain = "click.shop.example.com", https = "open_only", cdn_domain_name = "cdn.example.net" }
    max_delivery_seconds   = 50400
    deliverability_manager = { engagement_metrics = true }
  }

  assert {
    condition     = aws_sesv2_configuration_set.this.tracking_options[0].https_policy == "REQUIRE_OPEN_ONLY" && aws_sesv2_configuration_set.this.delivery_options[0].max_delivery_seconds == 50400 && aws_sesv2_configuration_set.this.vdm_options[0].dashboard_options[0].engagement_metrics == "ENABLED" && length(aws_sesv2_configuration_set.this.vdm_options[0].guardian_options) == 0
    error_message = "Only the fields that are set must reach AWS."
  }
}

run "tracking_optional" {
  command = apply

  variables {
    tracking               = { domain = "click.shop.example.com", https = "optional" }
    deliverability_manager = { optimized_shared_delivery = false }
  }

  assert {
    condition     = aws_sesv2_configuration_set.this.tracking_options[0].https_policy == "OPTIONAL" && length(aws_sesv2_configuration_set.this.vdm_options[0].dashboard_options) == 0 && aws_sesv2_configuration_set.this.vdm_options[0].guardian_options[0].optimized_shared_delivery == "DISABLED"
    error_message = "HTTP must work without a CDN."
  }
}

run "email_address" {
  command = apply

  variables {
    identity  = "login@example.com"
    mail_from = { domain = "bounce.example.com" }
  }

  assert {
    condition     = aws_sesv2_email_identity.this.email_identity == "login@example.com" && length(data.aws_cloudcontrolapi_resource.identity) == 0 && toset(keys(output.dns_records)) == toset(["mail_from_mx", "mail_from_spf"])
    error_message = "An address has no DKIM and DMARC records."
  }
}

run "senders" {
  command   = apply
  state_key = "senders"

  variables {
    senders = {
      Partner = { arns = ["arn:aws:iam::444455556666:root"], from_addresses = ["partner-*@shop.example.com"] }
      Team    = { arns = ["arn:aws:iam::777788889999:user/mailer", "arn:aws:iam::777788889999:role/mailer"] }
    }
  }

  assert {
    condition     = aws_sesv2_email_identity_policy.this[0].policy_name == "senders" && jsondecode(aws_sesv2_email_identity_policy.this[0].policy) == { Version = "2012-10-17", Statement = [{ Sid = "Partner", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:root"] }, Action = ["ses:SendEmail", "ses:SendRawEmail"], Resource = "arn:aws:ses:us-east-1:111122223333:identity/shop.example.com", Condition = { StringLike = { "ses:FromAddress" = ["partner-*@shop.example.com"] } } }, { Sid = "Team", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::777788889999:role/mailer", "arn:aws:iam::777788889999:user/mailer"] }, Action = ["ses:SendEmail", "ses:SendRawEmail"], Resource = "arn:aws:ses:us-east-1:111122223333:identity/shop.example.com" }] }
    error_message = "The policy must name exactly the given principals and addresses."
  }
}

run "senders_off_again" {
  command   = apply
  state_key = "senders"

  assert {
    condition     = length(aws_sesv2_email_identity_policy.this) == 0
    error_message = "Without senders no other account may send."
  }
}

run "cognito_pools" {
  command   = apply
  state_key = "pools"

  variables {
    senders = { Partner = { arns = ["arn:aws:iam::444455556666:root"] } }
    cognito_user_pools = {
      Login = "arn:aws:cognito-idp:me-central-1:111122223333:userpool/me-central-1_AbCd12345"
      Other = "arn:aws:cognito-idp:mx-central-1:111122223333:userpool/*"
    }
  }

  assert {
    condition     = [for statement in jsondecode(aws_sesv2_email_identity_policy.this[0].policy).Statement : statement.Sid] == ["Partner", "Login", "Other"] && jsondecode(aws_sesv2_email_identity_policy.this[0].policy).Statement[1] == { Sid = "Login", Effect = "Allow", Principal = { Service = "cognito-idp.me-central-1.amazonaws.com" }, Action = ["ses:SendEmail", "ses:SendRawEmail"], Resource = "arn:aws:ses:us-east-1:111122223333:identity/shop.example.com", Condition = { StringEquals = { "aws:SourceAccount" = "111122223333" }, ArnLike = { "aws:SourceArn" = "arn:aws:cognito-idp:me-central-1:111122223333:userpool/me-central-1_AbCd12345" } } } && jsondecode(aws_sesv2_email_identity_policy.this[0].policy).Statement[2].Principal.Service == "cognito-idp.mx-central-1.amazonaws.com"
    error_message = "Cognito of the Region of the pool may send, only for this account and pool."
  }
}

run "only_cognito_pools" {
  command   = apply
  state_key = "pools"

  variables {
    cognito_user_pools = { Other = "arn:aws:cognito-idp:mx-central-1:111122223333:userpool/*" }
  }

  assert {
    condition     = length(jsondecode(aws_sesv2_email_identity_policy.this[0].policy).Statement) == 1
    error_message = "The policy must exist without senders too."
  }
}

run "cognito_pools_off_again" {
  command   = apply
  state_key = "pools"

  assert {
    condition     = length(aws_sesv2_email_identity_policy.this) == 0
    error_message = "Without pools the policy must go."
  }
}

run "events" {
  command   = apply
  state_key = "events"

  variables {
    forward_feedback_by_email = false
    managed_policy_arns       = ["arn:aws:iam::111122223333:policy/extra"]
    permissions_boundary_arn  = "arn:aws:iam::111122223333:policy/boundary"

    event_destinations = {
      problems  = { events = ["BOUNCE", "COMPLAINT"], sns = { topic_arn = "arn:aws:sns:us-east-1:111122223333:events" } }
      history   = { events = ["SEND"], firehose = { stream_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/history" } }
      rules     = { events = ["REJECT"], event_bridge = true, enabled = false }
      campaigns = { events = ["OPEN"], cloudwatch = { campaign = { default_value = "none" }, "ses:from-domain" = { source = "email_header", default_value = "a@b.c" }, link = { source = "link_tag", default_value = "x" } } }
    }
  }

  assert {
    condition     = !aws_sesv2_email_identity_feedback_attributes.this.email_forwarding_enabled && aws_sesv2_configuration_set_event_destination.this["problems"].event_destination[0].sns_destination[0].topic_arn == "arn:aws:sns:us-east-1:111122223333:events" && aws_sesv2_configuration_set_event_destination.this["problems"].event_destination[0].matching_event_types == toset(["BOUNCE", "COMPLAINT"]) && aws_sesv2_configuration_set_event_destination.this["problems"].event_destination[0].enabled
    error_message = "Problems must go to SNS in place of emails."
  }

  assert {
    condition     = aws_sesv2_configuration_set_event_destination.this["history"].event_destination[0].kinesis_firehose_destination[0].delivery_stream_arn == "arn:aws:firehose:us-east-1:111122223333:deliverystream/history" && aws_sesv2_configuration_set_event_destination.this["history"].event_destination[0].kinesis_firehose_destination[0].iam_role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The history must go to Firehose with the role of the module."
  }

  assert {
    condition     = aws_sesv2_configuration_set_event_destination.this["rules"].event_destination[0].event_bridge_destination[0].event_bus_arn == "arn:aws:events:us-east-1:111122223333:event-bus/default" && !aws_sesv2_configuration_set_event_destination.this["rules"].event_destination[0].enabled
    error_message = "EventBridge must use the default bus, and enabled = false must pause."
  }

  assert {
    condition     = toset([for dimension in aws_sesv2_configuration_set_event_destination.this["campaigns"].event_destination[0].cloud_watch_destination[0].dimension_configuration : "${dimension.dimension_name} ${dimension.dimension_value_source} ${dimension.default_dimension_value}"]) == toset(["campaign MESSAGE_TAG none", "ses:from-domain EMAIL_HEADER a@b.c", "link LINK_TAG x"])
    error_message = "Each dimension must reach CloudWatch."
  }

  assert {
    condition     = length(module.firehose_role) == 1 && local.firehose_streams == { history = "arn:aws:firehose:us-east-1:111122223333:deliverystream/history" } && local.configuration_set_arn == "arn:aws:ses:us-east-1:111122223333:configuration-set/shop-prod-email"
    error_message = "One role must exist, for this stream and configuration set only."
  }
}

run "own_role" {
  command   = apply
  state_key = "events"

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/own" }

    event_destinations = {
      history = { firehose = { stream_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/history" } }
    }
  }

  assert {
    condition     = length(module.firehose_role) == 0 && aws_sesv2_configuration_set_event_destination.this["history"].event_destination[0].kinesis_firehose_destination[0].iam_role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "With an own role the module must make none."
  }
}

run "events_off_again" {
  command   = apply
  state_key = "events"

  assert {
    condition     = length(aws_sesv2_configuration_set_event_destination.this) == 0 && length(module.firehose_role) == 0 && aws_sesv2_configuration_set.this.configuration_set_name == "shop-prod-email"
    error_message = "Events and role must go."
  }
}

run "managed_ips" {
  command   = apply
  state_key = "ips"

  variables {
    dedicated_ips = { type = "managed" }
  }

  assert {
    condition     = aws_sesv2_dedicated_ip_pool.this[0].pool_name == "shop-prod-email" && aws_sesv2_dedicated_ip_pool.this[0].scaling_mode == "MANAGED" && aws_sesv2_configuration_set.this.delivery_options[0].sending_pool_name == "shop-prod-email"
    error_message = "The mail must use the managed pool."
  }
}

run "standard_ips" {
  command   = apply
  state_key = "ips"

  variables {
    dedicated_ips = { type = "standard", addresses = { first = "203.0.113.10" } }
  }

  assert {
    condition     = aws_sesv2_dedicated_ip_pool.this[0].scaling_mode == "STANDARD" && aws_sesv2_dedicated_ip_assignment.this["first"].ip == "203.0.113.10" && aws_sesv2_dedicated_ip_assignment.this["first"].destination_pool_name == "shop-prod-email"
    error_message = "The address must go into the pool."
  }
}

run "existing_pool" {
  command   = apply
  state_key = "ips"

  variables {
    dedicated_ips = { pool_name = "shared" }
  }

  assert {
    condition     = length(aws_sesv2_dedicated_ip_pool.this) == 0 && aws_sesv2_configuration_set.this.delivery_options[0].sending_pool_name == "shared"
    error_message = "An existing pool must be used, and none be made."
  }
}

run "ips_off_again" {
  command   = apply
  state_key = "ips"

  assert {
    condition     = length(aws_sesv2_dedicated_ip_pool.this) == 0 && length(aws_sesv2_dedicated_ip_assignment.this) == 0 && aws_sesv2_configuration_set.this.delivery_options[0].sending_pool_name == null
    error_message = "The mail must use the shared addresses again."
  }
}

run "extras" {
  command   = apply
  state_key = "extras"

  variables {
    contact_list    = { description = "Customers.", topics = { offers = { display_name = "Offers", description = "Weekly." }, news = { display_name = "News", subscribed_by_default = true } } }
    templates       = { welcome = { subject = "Welcome", html = "<p>Hi</p>", text = "Hi" }, code = { subject = "Code", text = "{{code}}" } }
    tenants         = ["north", "south"]
    global_endpoint = { secondary_region = "eu-west-1" }
  }

  assert {
    condition     = aws_sesv2_contact_list.this[0].contact_list_name == "shop-prod-email" && aws_sesv2_contact_list.this[0].description == "Customers." && toset([for topic in aws_sesv2_contact_list.this[0].topic : "${topic.topic_name} ${topic.display_name} ${topic.default_subscription_status}"]) == toset(["offers Offers OPT_OUT", "news News OPT_IN"]) && contains([for topic in aws_sesv2_contact_list.this[0].topic : topic.description], "Weekly.")
    error_message = "The list must have both topics, and nobody be subscribed without a choice."
  }

  assert {
    condition     = aws_cloudcontrolapi_resource.template["welcome"].type_name == "AWS::SES::Template" && jsondecode(aws_cloudcontrolapi_resource.template["welcome"].desired_state).Template == { TemplateName = "shop-prod-email-welcome", SubjectPart = "Welcome", HtmlPart = "<p>Hi</p>", TextPart = "Hi" } && jsondecode(aws_cloudcontrolapi_resource.template["code"].desired_state).Template == { TemplateName = "shop-prod-email-code", SubjectPart = "Code", TextPart = "{{code}}" }
    error_message = "Each template must have only the parts that are set."
  }

  assert {
    condition     = contains(jsondecode(aws_cloudcontrolapi_resource.template["code"].desired_state).Tags, { Key = "Name", Value = "shop-prod-email-code" }) && output.template_names == tomap({ welcome = "shop-prod-email-welcome", code = "shop-prod-email-code" })
    error_message = "Templates must have tags, and the output their names."
  }

  assert {
    condition     = aws_sesv2_tenant.this["north"].tenant_name == "shop-prod-email-north" && aws_sesv2_tenant.this["south"].tags["Name"] == "shop-prod-email-south" && length(aws_sesv2_tenant_resource_association.this) == 8
    error_message = "Each tenant must get the identity, the set and both templates."
  }

  assert {
    condition     = aws_sesv2_tenant_resource_association.this["north/identity"].resource_arn == "arn:aws:ses:us-east-1:111122223333:identity/shop.example.com" && aws_sesv2_tenant_resource_association.this["north/identity"].tenant_name == "shop-prod-email-north" && aws_sesv2_tenant_resource_association.this["south/configuration-set"].resource_arn == "arn:aws:ses:us-east-1:111122223333:configuration-set/shop-prod-email" && aws_sesv2_tenant_resource_association.this["south/template/code"].resource_arn == "arn:aws:ses:us-east-1:111122223333:template/shop-prod-email-code"
    error_message = "The associations must name the right resources."
  }

  assert {
    condition     = aws_sesv2_multi_region_endpoint.this[0].endpoint_name == "shop-prod-email" && aws_sesv2_multi_region_endpoint.this[0].details[0].routes_details[0].region == "eu-west-1" && output.global_endpoint_id == "abc123.x1y"
    error_message = "The endpoint must use the second Region."
  }

  assert {
    condition     = toset(jsondecode(output.sender_policy_json).Statement[0].Resource) == toset(flatten([for region in ["us-east-1", "eu-west-1"] : ["arn:aws:ses:${region}:111122223333:identity/shop.example.com", "arn:aws:ses:${region}:111122223333:configuration-set/shop-prod-email", "arn:aws:ses:${region}:111122223333:template/shop-prod-email-code", "arn:aws:ses:${region}:111122223333:template/shop-prod-email-welcome"]]))
    error_message = "The sender must be allowed in both Regions, with the templates."
  }
}

run "extras_off_again" {
  command   = apply
  state_key = "extras"

  assert {
    condition     = length(aws_sesv2_email_identity_mail_from_attributes.this) == 0 && length(aws_sesv2_email_identity_policy.this) == 0 && length(aws_sesv2_configuration_set_event_destination.this) == 0 && length(module.firehose_role) == 0 && length(aws_sesv2_dedicated_ip_pool.this) == 0 && length(aws_sesv2_dedicated_ip_assignment.this) == 0 && length(aws_sesv2_contact_list.this) == 0 && length(aws_cloudcontrolapi_resource.template) == 0 && length(aws_sesv2_tenant.this) == 0 && length(aws_sesv2_tenant_resource_association.this) == 0 && length(aws_sesv2_multi_region_endpoint.this) == 0 && length(output.alarm_arns) == 0
    error_message = "Everything optional must go."
  }

  assert {
    condition     = aws_sesv2_email_identity.this.email_identity == "shop.example.com"
    error_message = "The identity must stay."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = aws_sesv2_configuration_set.this.reputation_options[0].reputation_metrics_enabled && toset(keys(output.alarm_arns)) == toset(["bounce_rate", "complaint_rate"])
    error_message = "Both alarms must exist, with the metrics that they need."
  }

  assert {
    condition     = local.alarms["bounce_rate"].metric_name == "Reputation.BounceRate" && local.alarms["bounce_rate"].threshold == 0.02 && local.alarms["bounce_rate"].dimensions == { "ses:configuration-set" = "shop-prod-email" } && local.alarms["complaint_rate"].metric_name == "Reputation.ComplaintRate" && local.alarms["complaint_rate"].threshold == 0.001
    error_message = "The alarms must watch only this configuration set, with the rates of AWS."
  }
}

run "one_alarm" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true, disabled = ["complaint_rate"], thresholds = { bounce_rate = 1, complaint_rate = 0.5 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["bounce_rate"]) && local.alarms["bounce_rate"].threshold == 1
    error_message = "disabled must win over thresholds."
  }
}

run "alarms_off_again" {
  command   = apply
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0 && !aws_sesv2_configuration_set.this.reputation_options[0].reputation_metrics_enabled
    error_message = "Alarms and metrics must go."
  }
}

run "longest_name" {
  command = apply

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  assert {
    condition     = length(aws_sesv2_configuration_set.this.configuration_set_name) == 64
    error_message = "64 characters must work."
  }
}

run "other_partition" {
  command = apply

  providers = {
    aws = aws.govcloud
  }

  variables {
    event_destinations = {
      rules = { event_bridge = true }
    }
    mail_from = { domain = "bounce.shop.example.com" }
    tracking  = { domain = "click.shop.example.com", https = "optional" }
  }

  assert {
    condition     = startswith(jsondecode(output.sender_policy_json).Statement[0].Resource[0], "arn:aws-us-gov:ses:us-gov-west-1:") && aws_sesv2_configuration_set_event_destination.this["rules"].event_destination[0].event_bridge_destination[0].event_bus_arn == "arn:aws-us-gov:events:us-gov-west-1:111122223333:event-bus/default" && output.dns_records["mail_from_mx"].records == tolist(["10 feedback-smtp.us-gov-west-1.amazonses.com"]) && output.dns_records["tracking"].records == tolist(["r.us-gov-west-1.awstrack.me"])
    error_message = "ARNs and DNS names must have the partition and Region of the provider."
  }
}

run "wrong_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name" {
  command = plan

  variables {
    name = "email-"
  }

  expect_failures = [var.name]
}

run "long_name" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "too_many_tags" {
  command = plan

  variables {
    tags = { for number in range(47) : "tag${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "reserved_tag" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "uppercase_domain" {
  command = plan

  variables {
    identity = "Example.com"
    dmarc    = null
  }

  expect_failures = [var.identity]
}

run "no_domain" {
  command = plan

  variables {
    identity = "example"
    dmarc    = null
  }

  expect_failures = [var.identity]
}

run "mail_from_elsewhere" {
  command = plan

  variables {
    mail_from = { domain = "bounce.example.org" }
  }

  expect_failures = [var.mail_from]
}

run "mail_from_same" {
  command = plan

  variables {
    mail_from = { domain = "shop.example.com" }
  }

  expect_failures = [var.mail_from]
}

run "wrong_dmarc" {
  command = plan

  variables {
    dmarc = { policy = "block" }
  }

  expect_failures = [var.dmarc]
}

run "wrong_report_address" {
  command = plan

  variables {
    dmarc = { report_address = "example.com" }
  }

  expect_failures = [var.dmarc]
}

run "no_feedback" {
  command = plan

  variables {
    forward_feedback_by_email = false
  }

  expect_failures = [var.forward_feedback_by_email]
}

run "feedback_only_bounce" {
  command = plan

  variables {
    forward_feedback_by_email = false
    event_destinations        = { a = { events = ["BOUNCE"], event_bridge = true } }
  }

  expect_failures = [var.forward_feedback_by_email]
}

run "feedback_paused" {
  command = plan

  variables {
    forward_feedback_by_email = false
    event_destinations        = { a = { enabled = false, event_bridge = true } }
  }

  expect_failures = [var.forward_feedback_by_email]
}

run "sender_star" {
  command = plan

  variables {
    senders = { All = { arns = ["*"] } }
  }

  expect_failures = [var.senders]
}

run "sender_label" {
  command = plan

  variables {
    senders = { "a-b" = { arns = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.senders]
}

run "sender_nobody" {
  command = plan

  variables {
    senders = { Partner = { arns = [] } }
  }

  expect_failures = [var.senders]
}

run "sender_address" {
  command = plan

  variables {
    senders = { Partner = { arns = ["arn:aws:iam::444455556666:root"], from_addresses = ["*"] } }
  }

  expect_failures = [var.senders]
}

run "pool_id" {
  command = plan

  variables {
    cognito_user_pools = { Login = "me-central-1_AbCd12345" }
  }

  expect_failures = [var.cognito_user_pools]
}

run "pool_any_region" {
  command = plan

  variables {
    cognito_user_pools = { Login = "arn:aws:cognito-idp:*:111122223333:userpool/*" }
  }

  expect_failures = [var.cognito_user_pools]
}

run "pool_label" {
  command = plan

  variables {
    cognito_user_pools = { "a-b" = "arn:aws:cognito-idp:me-central-1:111122223333:userpool/*" }
  }

  expect_failures = [var.cognito_user_pools]
}

run "pool_same_label" {
  command = plan

  variables {
    senders            = { Login = { arns = ["arn:aws:iam::444455556666:root"] } }
    cognito_user_pools = { Login = "arn:aws:cognito-idp:me-central-1:111122223333:userpool/*" }
  }

  expect_failures = [var.cognito_user_pools]
}

run "short_delivery" {
  command = plan

  variables {
    max_delivery_seconds = 299
  }

  expect_failures = [var.max_delivery_seconds]
}

run "long_delivery" {
  command = plan

  variables {
    max_delivery_seconds = 50401
  }

  expect_failures = [var.max_delivery_seconds]
}

run "no_reason" {
  command = plan

  variables {
    suppressed_reasons = []
  }

  expect_failures = [var.suppressed_reasons]
}

run "wrong_reason" {
  command = plan

  variables {
    suppressed_reasons = ["SPAM"]
  }

  expect_failures = [var.suppressed_reasons]
}

run "tracking_domain" {
  command = plan

  variables {
    tracking = { domain = "example.com", https = "optional" }
  }

  expect_failures = [var.tracking]
}

run "tracking_https" {
  command = plan

  variables {
    tracking = { domain = "click.shop.example.com", https = "yes", cdn_domain_name = "cdn.example.net" }
  }

  expect_failures = [var.tracking]
}

run "tracking_without_cdn" {
  command = plan

  variables {
    tracking = { domain = "click.shop.example.com" }
  }

  expect_failures = [var.tracking]
}

run "tracking_cdn_url" {
  command = plan

  variables {
    tracking = { domain = "click.shop.example.com", cdn_domain_name = "https://cdn.example.net" }
  }

  expect_failures = [var.tracking]
}

run "too_many_destinations" {
  command = plan

  variables {
    event_destinations = { for number in range(11) : "d${number}" => { event_bridge = true } }
  }

  expect_failures = [var.event_destinations]
}

run "no_target" {
  command = plan

  variables {
    event_destinations = { a = {} }
  }

  expect_failures = [var.event_destinations]
}

run "two_targets" {
  command = plan

  variables {
    event_destinations = { a = { event_bridge = true, sns = { topic_arn = "arn:aws:sns:us-east-1:111122223333:events" } } }
  }

  expect_failures = [var.event_destinations]
}

run "wrong_event" {
  command = plan

  variables {
    event_destinations = { a = { events = ["OPENED"], event_bridge = true } }
  }

  expect_failures = [var.event_destinations]
}

run "no_event" {
  command = plan

  variables {
    event_destinations = { a = { events = [], event_bridge = true } }
  }

  expect_failures = [var.event_destinations]
}

run "fifo_topic" {
  command = plan

  variables {
    event_destinations = { a = { sns = { topic_arn = "arn:aws:sns:us-east-1:111122223333:events.fifo" } } }
  }

  expect_failures = [var.event_destinations]
}

run "wrong_stream" {
  command = plan

  variables {
    event_destinations = { a = { firehose = { stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/x" } } }
  }

  expect_failures = [var.event_destinations]
}

run "wrong_dimension" {
  command = plan

  variables {
    event_destinations = { a = { cloudwatch = { campaign = { source = "header", default_value = "x" } } } }
  }

  expect_failures = [var.event_destinations]
}

run "too_many_dimensions" {
  command = plan

  variables {
    event_destinations = { a = { cloudwatch = { for number in range(11) : "d${number}" => { default_value = "x" } } } }
  }

  expect_failures = [var.event_destinations]
}

run "wrong_role" {
  command = plan

  variables {
    role               = { arn = "own" }
    event_destinations = { a = { firehose = { stream_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/x" } } }
  }

  expect_failures = [var.role]
}

run "role_without_firehose" {
  command = plan

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/own" }
  }

  expect_failures = [var.role]
}

run "policies_for_own_role" {
  command = plan

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/own" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/x"]
    event_destinations  = { a = { firehose = { stream_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/x" } } }
  }

  expect_failures = [var.managed_policy_arns]
}

run "wrong_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "ips_nothing" {
  command = plan

  variables {
    dedicated_ips = {}
  }

  expect_failures = [var.dedicated_ips]
}

run "ips_both" {
  command = plan

  variables {
    dedicated_ips = { type = "managed", pool_name = "x" }
  }

  expect_failures = [var.dedicated_ips]
}

run "ips_type" {
  command = plan

  variables {
    dedicated_ips = { type = "own" }
  }

  expect_failures = [var.dedicated_ips]
}

run "ips_managed_address" {
  command = plan

  variables {
    dedicated_ips = { type = "managed", addresses = { a = "203.0.113.10" } }
  }

  expect_failures = [var.dedicated_ips]
}

run "ips_wrong_address" {
  command = plan

  variables {
    dedicated_ips = { type = "standard", addresses = { a = "203.0.113.999" } }
  }

  expect_failures = [var.dedicated_ips]
}

run "empty_deliverability" {
  command = plan

  variables {
    deliverability_manager = {}
  }

  expect_failures = [var.deliverability_manager]
}

run "too_many_topics" {
  command = plan

  variables {
    contact_list = { topics = { for number in range(21) : "t${number}" => { display_name = "T" } } }
  }

  expect_failures = [var.contact_list]
}

run "wrong_topic_name" {
  command = plan

  variables {
    contact_list = { topics = { "a b" = { display_name = "T" } } }
  }

  expect_failures = [var.contact_list]
}

run "empty_template" {
  command = plan

  variables {
    templates = { a = { subject = "x" } }
  }

  expect_failures = [var.templates]
}

run "long_template" {
  command = plan

  variables {
    templates = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { subject = "x", text = "x" } }
  }

  expect_failures = [var.templates]
}

run "wrong_tenant" {
  command = plan

  variables {
    tenants = ["a b"]
  }

  expect_failures = [var.tenants]
}

run "wrong_second_region" {
  command = plan

  variables {
    global_endpoint = { secondary_region = "Ireland" }
  }

  expect_failures = [var.global_endpoint]
}

run "wrong_alarm_key" {
  command = plan

  variables {
    alarms = { disabled = ["rejects"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { bounce_rate = 0 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "topic" }
  }

  expect_failures = [var.alarms]
}

run "same_region" {
  command = plan

  variables {
    global_endpoint = { secondary_region = "us-east-1" }
  }

  expect_failures = [aws_sesv2_multi_region_endpoint.this]
}

run "topic_elsewhere" {
  command = plan

  variables {
    event_destinations = { a = { sns = { topic_arn = "arn:aws:sns:eu-west-1:111122223333:events" } } }
  }

  expect_failures = [aws_sesv2_configuration_set_event_destination.this]
}

run "stream_elsewhere" {
  command = plan

  variables {
    event_destinations = { a = { firehose = { stream_arn = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/x" } } }
  }

  expect_failures = [aws_sesv2_configuration_set_event_destination.this]
}

run "long_policy" {
  command = plan

  variables {
    senders = { for number in range(20) : "Sender${number}" => { arns = ["arn:aws:iam::444455556666:role/a-long-role-name-for-the-mail-of-team-${number}"] } }
  }

  expect_failures = [aws_sesv2_email_identity_policy.this]
}
