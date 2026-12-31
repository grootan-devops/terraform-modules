mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      origin         = "AWS_KMS"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_cloudcontrolapi_resource" {
    defaults = { id = "al-0123456789abcdef" }
  }

  mock_resource "aws_mailmanager_ingress_point" {
    defaults = {
      id       = "inp-0123456789abcdef"
      arn      = "arn:aws:ses:eu-central-1:111122223333:mailmanager-ingress-point/inp-0123456789abcdef"
      a_record = "abc.def.mail-manager-smtp.amazonaws.com"
    }
  }

  mock_resource "aws_mailmanager_rule_set" {
    defaults = {
      id  = "rs-0123456789abcdef"
      arn = "arn:aws:ses:eu-central-1:111122223333:mailmanager-rule-set/rs-0123456789abcdef"
    }
  }

  mock_resource "aws_mailmanager_traffic_policy" {
    defaults = { id = "tp-0123456789abcdef" }
  }

  mock_resource "aws_mailmanager_archive" {
    defaults = {
      id  = "a-0123456789abcdef"
      arn = "arn:aws:ses:eu-central-1:111122223333:mailmanager-archive/a-0123456789abcdef"
    }
  }

  mock_resource "aws_mailmanager_relay" {
    defaults = { id = "rl-0123456789abcdef" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-central-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws:logs:eu-central-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-central-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "ohio"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-2" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-2:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      origin         = "AWS_KMS"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_mailmanager_ingress_point" {
    defaults = {
      id       = "inp-0123456789abcdef"
      arn      = "arn:aws:ses:us-east-2:111122223333:mailmanager-ingress-point/inp-0123456789abcdef"
      a_record = "abc.def.mail-manager-smtp.amazonaws.com"
    }
  }

  mock_resource "aws_mailmanager_rule_set" {
    defaults = {
      id  = "rs-0123456789abcdef"
      arn = "arn:aws:ses:us-east-2:111122223333:mailmanager-rule-set/rs-0123456789abcdef"
    }
  }

  mock_resource "aws_mailmanager_traffic_policy" {
    defaults = { id = "tp-0123456789abcdef" }
  }

  mock_resource "aws_mailmanager_archive" {
    defaults = {
      id  = "a-0123456789abcdef"
      arn = "arn:aws:ses:us-east-2:111122223333:mailmanager-archive/a-0123456789abcdef"
    }
  }

  mock_resource "aws_mailmanager_relay" {
    defaults = { id = "rl-0123456789abcdef" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-2:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws:logs:us-east-2:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-2:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "govcloud"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-us-gov", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-gov-west-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws-us-gov:kms:us-gov-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      origin         = "AWS_KMS"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_mailmanager_ingress_point" {
    defaults = {
      id       = "inp-0123456789abcdef"
      arn      = "arn:aws-us-gov:ses:us-gov-west-1:111122223333:mailmanager-ingress-point/inp-0123456789abcdef"
      a_record = "abc.def.mail-manager-smtp.amazonaws.com"
    }
  }

  mock_resource "aws_mailmanager_rule_set" {
    defaults = {
      id  = "rs-0123456789abcdef"
      arn = "arn:aws-us-gov:ses:us-gov-west-1:111122223333:mailmanager-rule-set/rs-0123456789abcdef"
    }
  }

  mock_resource "aws_mailmanager_traffic_policy" {
    defaults = { id = "tp-0123456789abcdef" }
  }

  mock_resource "aws_mailmanager_archive" {
    defaults = {
      id  = "a-0123456789abcdef"
      arn = "arn:aws-us-gov:ses:us-gov-west-1:111122223333:mailmanager-archive/a-0123456789abcdef"
    }
  }

  mock_resource "aws_mailmanager_relay" {
    defaults = { id = "rl-0123456789abcdef" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-us-gov:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws-us-gov:logs:us-gov-west-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws-us-gov:logs:us-gov-west-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws-us-gov:cloudwatch:us-gov-west-1:111122223333:alarm:mocked" }
  }
}

variables {
  application        = "shop"
  environment        = "prod"
  name               = "inbox"
  kms_key_arn        = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  allowed_recipients = ["@example.com"]
  connection         = { type = "open" }

  rules = [
    {
      name    = "store"
      actions = [{ s3 = { bucket_arn = "arn:aws:s3:::inbox" } }]
    },
  ]
}

run "defaults" {
  command = apply

  assert {
    condition     = output.rule_set_arn == aws_mailmanager_rule_set.this.arn
    error_message = "The output must name the rule set."
  }

  assert {
    condition     = aws_mailmanager_ingress_point.this.name == "shop-prod-inbox" && aws_mailmanager_ingress_point.this.type == "OPEN" && aws_mailmanager_ingress_point.this.tls_policy == "REQUIRED" && aws_mailmanager_ingress_point.this.status_to_update == "ACTIVE" && length(aws_mailmanager_ingress_point.this.ingress_point_configuration) == 0 && aws_mailmanager_ingress_point.this.network_configuration[0].public_network_configuration[0].ip_type == "IPV4" && length(aws_mailmanager_ingress_point.this.network_configuration[0].private_network_configuration) == 0 && aws_mailmanager_ingress_point.this.rule_set_id == "rs-0123456789abcdef" && aws_mailmanager_ingress_point.this.traffic_policy_id == "tp-0123456789abcdef"
    error_message = "The endpoint must be open, need TLS and use the rules and policy of this module."
  }

  assert {
    condition     = aws_mailmanager_traffic_policy.this.name == "shop-prod-inbox" && aws_mailmanager_traffic_policy.this.default_action == "DENY" && aws_mailmanager_traffic_policy.this.max_message_size_bytes == null && length(aws_mailmanager_traffic_policy.this.policy_statement) == 1 && aws_mailmanager_traffic_policy.this.policy_statement[0].action == "ALLOW" && length(aws_mailmanager_traffic_policy.this.policy_statement[0].condition) == 2
    error_message = "Everything that is not allowed must be refused."
  }

  assert {
    condition     = aws_mailmanager_traffic_policy.this.policy_statement[0].condition[0].string_expression[0].operator == "ENDS_WITH" && aws_mailmanager_traffic_policy.this.policy_statement[0].condition[0].string_expression[0].values == tolist(["@example.com"]) && aws_mailmanager_traffic_policy.this.policy_statement[0].condition[0].string_expression[0].evaluate[0].attribute == "RECIPIENT" && aws_mailmanager_traffic_policy.this.policy_statement[0].condition[1].tls_expression[0].operator == "MINIMUM_TLS_VERSION" && aws_mailmanager_traffic_policy.this.policy_statement[0].condition[1].tls_expression[0].value == "TLS1_2"
    error_message = "Only the domain, and only with TLS 1.2 or newer, must be allowed."
  }

  assert {
    condition     = aws_mailmanager_rule_set.this.name == "shop-prod-inbox" && aws_mailmanager_rule_set.this.rule[0].name == "store" && length(aws_mailmanager_rule_set.this.rule[0].condition) == 0 && length(aws_mailmanager_rule_set.this.rule[0].unless) == 0 && aws_mailmanager_rule_set.this.rule[0].action[0].write_to_s3[0].s3_bucket == "inbox" && aws_mailmanager_rule_set.this.rule[0].action[0].write_to_s3[0].role_arn == "arn:aws:iam::111122223333:role/mocked" && aws_mailmanager_rule_set.this.rule[0].action[0].write_to_s3[0].s3_prefix == null && aws_mailmanager_rule_set.this.rule[0].action[0].write_to_s3[0].s3_sse_kms_key_id == null && aws_mailmanager_rule_set.this.rule[0].action[0].write_to_s3[0].action_failure_policy == "CONTINUE"
    error_message = "The rule must store each mail in the bucket with the role of the module."
  }

  assert {
    condition     = jsonencode(local.role_statements) == jsonencode({ WriteMails = { actions = ["s3:PutObject"], resources = ["arn:aws:s3:::inbox/*"], conditions = [] }, FindBuckets = { actions = ["s3:ListBucket"], resources = ["arn:aws:s3:::inbox"], conditions = [] } })
    error_message = "The role must write to this bucket only."
  }

  assert {
    condition     = length(aws_mailmanager_archive.this) == 0 && length(aws_mailmanager_relay.this) == 0 && length(module.log_group) == 0 && length(aws_cloudwatch_log_delivery.this) == 0 && length(output.alarm_arns) == 0
    error_message = "Archive, relay, logs and alarms must not exist."
  }

  assert {
    condition     = aws_mailmanager_ingress_point.this.tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-inbox", ManagedBy = "Terraform" }) && aws_mailmanager_traffic_policy.this.tags == aws_mailmanager_ingress_point.this.tags && aws_mailmanager_rule_set.this.tags == aws_mailmanager_ingress_point.this.tags
    error_message = "The governance tags must be everywhere."
  }

  assert {
    condition     = output.id == "inp-0123456789abcdef" && output.arn == "arn:aws:ses:eu-central-1:111122223333:mailmanager-ingress-point/inp-0123456789abcdef" && output.hostname == "abc.def.mail-manager-smtp.amazonaws.com" && output.archive_arn == null && output.role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The outputs must name the endpoint and the role."
  }

  assert {
    condition     = output.dns_records == tomap({ mx_example_com = { name = "example.com", type = "MX", ttl = 1800, records = tolist(["10 abc.def.mail-manager-smtp.amazonaws.com"]) } })
    error_message = "The MX record must point to the endpoint."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                     = null
    encryption               = null
    allowed_sources          = null
    blocked_sources          = null
    blocked_recipients       = null
    max_message_size_mb      = null
    tls                      = null
    fips                     = null
    enabled                  = null
    relays                   = null
    archive                  = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    mail_logs                = null
    alarms                   = null
  }

  assert {
    condition     = length(aws_mailmanager_archive.this) == 0 && length(aws_mailmanager_relay.this) == 0 && length(module.log_group) == 0 && length(aws_cloudwatch_log_delivery.this) == 0 && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }

  assert {
    condition     = aws_mailmanager_ingress_point.this.type == "OPEN" && aws_mailmanager_ingress_point.this.tls_policy == "REQUIRED" && aws_mailmanager_ingress_point.this.status_to_update == "ACTIVE" && length(aws_mailmanager_traffic_policy.this.policy_statement) == 1
    error_message = "null must be the same as not set for the endpoint."
  }
}

run "null_fields" {
  command = apply

  variables {
    connection = { type = "open", password_secret_arn = null, ca_certificates = null, revocation_lists = null, vpc_endpoint = null, ip_type = null }
    archive    = { retention = null }
    relays     = { office = { server = "mail.example.net", port = null, login = null } }
    mail_logs  = { create = null, types = null, retention_in_days = null }
    alarms     = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    rules      = [{ name = "all", conditions = null, unless = null, actions = [{ archive = { id = null }, add_header = null, s3 = null, sns = null, lambda = null, relay = null, replace_recipients = null, send = null, bounce = null, drop = null, on_failure = null }] }]
  }

  assert {
    condition     = aws_mailmanager_ingress_point.this.type == "OPEN" && aws_mailmanager_archive.this[0].retention[0].retention_period == "THREE_MONTHS" && aws_mailmanager_relay.this["office"].server_port == 25 && length(aws_mailmanager_relay.this["office"].authentication[0].no_authentication) == 1 && length(module.log_group) == 0 && aws_mailmanager_rule_set.this.rule[0].action[0].archive[0].target_archive == "a-0123456789abcdef"
    error_message = "null fields must be the same as not set."
  }

  assert {
    condition     = length(module.role) == 0 && output.role_arn == null
    error_message = "Archive alone needs no role."
  }
}

run "traffic" {
  command   = apply
  state_key = "traffic"

  variables {
    allowed_recipients  = ["@example.com", "@example.org", "orders@example.net", "arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-0123456789abcdef"]
    allowed_sources     = ["192.0.2.0/24", "2001:db8::/32"]
    blocked_sources     = ["198.51.100.0/24", "2001:db8:ffff::/48"]
    blocked_recipients  = ["old@example.com", "@old.example.com"]
    max_message_size_mb = 40
    tls                 = "1.3"
    enabled             = false
    tags                = { Team = "shop", Environment = "wrong" }
    connection          = { type = "open", ip_type = "dual_stack" }
  }

  assert {
    condition     = [for statement in aws_mailmanager_traffic_policy.this.policy_statement : statement.action] == ["DENY", "DENY", "DENY", "DENY", "ALLOW", "ALLOW", "ALLOW", "ALLOW", "ALLOW", "ALLOW"] && aws_mailmanager_traffic_policy.this.max_message_size_bytes == 41943040
    error_message = "Four blocks and three kinds of recipients from two kinds of sources must be there."
  }

  assert {
    condition     = aws_mailmanager_traffic_policy.this.policy_statement[0].condition[0].ip_expression[0].values == tolist(["198.51.100.0/24"]) && aws_mailmanager_traffic_policy.this.policy_statement[1].condition[0].ipv6_expression[0].values == tolist(["2001:db8:ffff::/48"]) && aws_mailmanager_traffic_policy.this.policy_statement[2].condition[0].string_expression[0].operator == "ENDS_WITH" && aws_mailmanager_traffic_policy.this.policy_statement[2].condition[0].string_expression[0].values == tolist(["@old.example.com"]) && aws_mailmanager_traffic_policy.this.policy_statement[3].condition[0].string_expression[0].operator == "EQUALS" && aws_mailmanager_traffic_policy.this.policy_statement[3].condition[0].string_expression[0].values == tolist(["old@example.com"])
    error_message = "The blocks must name the ranges and addresses."
  }

  assert {
    condition     = length(aws_mailmanager_traffic_policy.this.policy_statement[4].condition) == 3 && aws_mailmanager_traffic_policy.this.policy_statement[4].condition[0].string_expression[0].values == tolist(["@example.com", "@example.org"]) && aws_mailmanager_traffic_policy.this.policy_statement[4].condition[1].ip_expression[0].values == tolist(["192.0.2.0/24"]) && aws_mailmanager_traffic_policy.this.policy_statement[4].condition[1].ip_expression[0].evaluate[0].attribute == "SENDER_IP" && aws_mailmanager_traffic_policy.this.policy_statement[5].condition[1].ipv6_expression[0].values == tolist(["2001:db8::/32"]) && aws_mailmanager_traffic_policy.this.policy_statement[5].condition[1].ipv6_expression[0].evaluate[0].attribute == "SENDER_IPV6" && aws_mailmanager_traffic_policy.this.policy_statement[4].condition[2].tls_expression[0].value == "TLS1_3"
    error_message = "Recipient, source and TLS must all match."
  }

  assert {
    condition     = aws_mailmanager_traffic_policy.this.policy_statement[6].condition[0].string_expression[0].values == tolist(["orders@example.net"]) && aws_mailmanager_traffic_policy.this.policy_statement[8].condition[0].boolean_expression[0].operator == "IS_TRUE" && aws_mailmanager_traffic_policy.this.policy_statement[8].condition[0].boolean_expression[0].evaluate[0].is_in_address_list[0].address_lists == tolist(["arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-0123456789abcdef"]) && aws_mailmanager_traffic_policy.this.policy_statement[8].condition[0].boolean_expression[0].evaluate[0].is_in_address_list[0].attribute == "RECIPIENT"
    error_message = "Addresses and the address list must be allowed too."
  }

  assert {
    condition     = toset(keys(output.dns_records)) == toset(["mx_example_com", "mx_example_net", "mx_example_org"])
    error_message = "Each domain needs one MX record."
  }

  assert {
    condition     = aws_mailmanager_ingress_point.this.status_to_update == "CLOSED" && aws_mailmanager_ingress_point.this.network_configuration[0].public_network_configuration[0].ip_type == "DUAL_STACK" && aws_mailmanager_ingress_point.this.tags["Team"] == "shop" && aws_mailmanager_ingress_point.this.tags["Environment"] == "prod"
    error_message = "Closed, both IP versions, and governance tags must reach AWS."
  }
}

run "traffic_off_again" {
  command   = apply
  state_key = "traffic"

  assert {
    condition     = length(aws_mailmanager_traffic_policy.this.policy_statement) == 1 && aws_mailmanager_ingress_point.this.status_to_update == "ACTIVE" && aws_mailmanager_traffic_policy.this.max_message_size_bytes == null
    error_message = "Only the domain must be left."
  }
}

run "password" {
  command = apply

  variables {
    allowed_recipients = ["*"]
    connection         = { type = "password", password_secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:smtp-AbCdEf" }
  }

  assert {
    condition     = aws_mailmanager_ingress_point.this.type == "AUTH" && aws_mailmanager_ingress_point.this.tls_policy == "REQUIRED" && aws_mailmanager_ingress_point.this.ingress_point_configuration[0].secret_arn == "arn:aws:secretsmanager:eu-central-1:111122223333:secret:smtp-AbCdEf" && aws_mailmanager_ingress_point.this.ingress_point_configuration[0].smtp_password_wo == null && length(aws_mailmanager_ingress_point.this.ingress_point_configuration[0].tls_auth_configuration) == 0
    error_message = "The password must come from the secret."
  }

  assert {
    condition     = aws_mailmanager_traffic_policy.this.policy_statement[0].condition[0].string_expression[0].operator == "CONTAINS" && aws_mailmanager_traffic_policy.this.policy_statement[0].condition[0].string_expression[0].values == tolist(["@"]) && length(output.dns_records) == 0
    error_message = "Every recipient must be allowed, and no MX record be given."
  }
}

run "password_in_us" {
  command = apply

  providers = {
    aws = aws.ohio
  }

  variables {
    allowed_recipients = ["*"]
    kms_key_arn        = "arn:aws:kms:us-east-2:111122223333:key/11111111-1111-4111-8111-111111111111"
    connection         = { type = "password", password_secret_arn = "arn:aws:secretsmanager:us-east-2:111122223333:secret:smtp-AbCdEf" }
  }

  assert {
    condition     = aws_mailmanager_ingress_point.this.tls_policy == "FIPS"
    error_message = "AWS wants FIPS for a public endpoint with a password in the US."
  }
}

run "private_password_in_us" {
  command = apply

  providers = {
    aws = aws.ohio
  }

  variables {
    allowed_recipients = ["*"]
    kms_key_arn        = "arn:aws:kms:us-east-2:111122223333:key/11111111-1111-4111-8111-111111111111"
    tls                = "optional"
    connection         = { type = "password", password_secret_arn = "arn:aws:secretsmanager:us-east-2:111122223333:secret:smtp-AbCdEf", vpc_endpoint = { id = "vpce-0123456789abcdef0" } }
  }

  assert {
    condition     = aws_mailmanager_ingress_point.this.tls_policy == "OPTIONAL" && aws_mailmanager_ingress_point.this.network_configuration[0].private_network_configuration[0].vpc_endpoint_id == "vpce-0123456789abcdef0" && length(aws_mailmanager_ingress_point.this.network_configuration[0].public_network_configuration) == 0 && length(aws_mailmanager_traffic_policy.this.policy_statement[0].condition) == 1 && output.hostname == null
    error_message = "A private endpoint may go without TLS and has no public host name."
  }
}

run "open_in_us" {
  command = apply

  providers = {
    aws = aws.ohio
  }

  variables {
    kms_key_arn = "arn:aws:kms:us-east-2:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  assert {
    condition     = aws_mailmanager_ingress_point.this.tls_policy == "REQUIRED"
    error_message = "An open endpoint needs no FIPS."
  }
}

run "fips_in_us" {
  command = apply

  providers = {
    aws = aws.ohio
  }

  variables {
    kms_key_arn = "arn:aws:kms:us-east-2:111122223333:key/11111111-1111-4111-8111-111111111111"
    fips        = true
  }

  assert {
    condition     = aws_mailmanager_ingress_point.this.tls_policy == "FIPS"
    error_message = "fips must reach AWS."
  }
}

run "certificate" {
  command = apply

  variables {
    allowed_recipients = ["*"]
    connection         = { type = "certificate", ca_certificates = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----", revocation_lists = "-----BEGIN X509 CRL-----\nMIIB\n-----END X509 CRL-----" }
  }

  assert {
    condition     = aws_mailmanager_ingress_point.this.type == "MTLS" && aws_mailmanager_ingress_point.this.tls_policy == "REQUIRED" && startswith(aws_mailmanager_ingress_point.this.ingress_point_configuration[0].tls_auth_configuration[0].trust_store[0].ca_content, "-----BEGIN CERTIFICATE") && startswith(aws_mailmanager_ingress_point.this.ingress_point_configuration[0].tls_auth_configuration[0].trust_store[0].crl_content, "-----BEGIN X509 CRL") && aws_mailmanager_ingress_point.this.ingress_point_configuration[0].tls_auth_configuration[0].trust_store[0].kms_key_arn == var.kms_key_arn && aws_mailmanager_ingress_point.this.ingress_point_configuration[0].secret_arn == null
    error_message = "The certificates must reach AWS, encrypted with your key."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption         = "aws_key"
    kms_key_arn        = null
    allowed_recipients = ["*"]
    archive            = {}
    mail_logs          = { create = true }
    connection         = { type = "certificate", ca_certificates = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----" }
  }

  assert {
    condition     = length(data.aws_kms_key.this) == 0 && aws_mailmanager_archive.this[0].name == "shop-prod-inbox-${substr(sha1("shop-prod-inbox/aws_key"), 0, 6)}" && aws_mailmanager_archive.this[0].kms_key_arn == null && aws_mailmanager_ingress_point.this.ingress_point_configuration[0].tls_auth_configuration[0].trust_store[0].kms_key_arn == null && alltrue([for group in module.log_group : group.kms_key_arn == null || group.kms_key_arn == ""])
    error_message = "No key of yours must be used."
  }
}

run "conditions" {
  command = apply

  variables {
    archive = {}

    rules = [
      {
        name = "all-conditions"
        conditions = [
          { property = "SUBJECT", operator = "CONTAINS", values = ["Invoice"] },
          { property = "X-Spam", values = ["yes"] },
          { property = "SPF", values = ["PASS"] },
          { property = "DMARC_POLICY", operator = "NOT_EQUALS", values = ["NONE"] },
          { property = "SOURCE_IP", values = ["192.0.2.0/24", "198.51.100.0/24"] },
          { property = "MESSAGE_SIZE", operator = "GREATER_THAN", values = ["1048576"] },
          { property = "TLS", values = ["true"] },
          { property = "RECIPIENT", operator = "IN_ADDRESS_LIST", values = ["arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-0123456789abcdef"] },
          { property = "CN", values = ["mail.example.net"] },
          { property = "FROM", operator = "ENDS_WITH", values = ["@example.org"] },
        ]
        unless = [
          { property = "TO", operator = "STARTS_WITH", values = ["test"] },
          { property = "X-Skip", operator = "NOT_EQUALS", values = ["no"] },
          { property = "DKIM", operator = "NOT_EQUALS", values = ["FAIL", "GRAY"] },
          { property = "DMARC_POLICY", values = ["REJECT"] },
          { property = "SOURCE_IP", operator = "NOT_CIDR_MATCHES", values = ["192.0.2.0/24"] },
          { property = "MESSAGE_SIZE", values = ["0"] },
          { property = "READ_RECEIPT_REQUESTED", values = ["false"] },
          { property = "MAIL_FROM", operator = "NOT_IN_ADDRESS_LIST", values = ["arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-0123456789abcdef"] },
          { property = "SAN_DNS_NAME", values = ["mail.example.net"] },
        ]
        actions = [{ archive = {} }]
      },
    ]
  }

  assert {
    condition     = aws_mailmanager_rule_set.this.rule[0].condition[0].string_expression[0].operator == "CONTAINS" && aws_mailmanager_rule_set.this.rule[0].condition[0].string_expression[0].values == tolist(["Invoice"]) && aws_mailmanager_rule_set.this.rule[0].condition[0].string_expression[0].evaluate[0].attribute == "SUBJECT" && aws_mailmanager_rule_set.this.rule[0].condition[1].string_expression[0].evaluate[0].mime_header_attribute == "X-Spam" && aws_mailmanager_rule_set.this.rule[0].condition[1].string_expression[0].operator == "EQUALS" && aws_mailmanager_rule_set.this.rule[0].condition[8].string_expression[0].evaluate[0].client_certificate_attribute == "CN" && aws_mailmanager_rule_set.this.rule[0].condition[9].string_expression[0].evaluate[0].attribute == "FROM"
    error_message = "Text, header and certificate must be text conditions."
  }

  assert {
    condition     = aws_mailmanager_rule_set.this.rule[0].condition[2].verdict_expression[0].operator == "EQUALS" && aws_mailmanager_rule_set.this.rule[0].condition[2].verdict_expression[0].values == tolist(["PASS"]) && aws_mailmanager_rule_set.this.rule[0].condition[2].verdict_expression[0].evaluate[0].attribute == "SPF" && aws_mailmanager_rule_set.this.rule[0].condition[3].dmarc_expression[0].operator == "NOT_EQUALS" && aws_mailmanager_rule_set.this.rule[0].condition[3].dmarc_expression[0].values == tolist(["NONE"])
    error_message = "SPF and DMARC must reach AWS."
  }

  assert {
    condition     = aws_mailmanager_rule_set.this.rule[0].condition[4].ip_expression[0].operator == "CIDR_MATCHES" && aws_mailmanager_rule_set.this.rule[0].condition[4].ip_expression[0].evaluate[0].attribute == "SOURCE_IP" && length(aws_mailmanager_rule_set.this.rule[0].condition[4].ip_expression[0].values) == 2 && aws_mailmanager_rule_set.this.rule[0].condition[5].number_expression[0].operator == "GREATER_THAN" && aws_mailmanager_rule_set.this.rule[0].condition[5].number_expression[0].value == 1048576 && aws_mailmanager_rule_set.this.rule[0].condition[5].number_expression[0].evaluate[0].attribute == "MESSAGE_SIZE"
    error_message = "Source and size must reach AWS."
  }

  assert {
    condition     = aws_mailmanager_rule_set.this.rule[0].condition[6].boolean_expression[0].operator == "IS_TRUE" && aws_mailmanager_rule_set.this.rule[0].condition[6].boolean_expression[0].evaluate[0].attribute == "TLS" && aws_mailmanager_rule_set.this.rule[0].condition[7].boolean_expression[0].operator == "IS_TRUE" && aws_mailmanager_rule_set.this.rule[0].condition[7].boolean_expression[0].evaluate[0].is_in_address_list[0].attribute == "RECIPIENT" && length(aws_mailmanager_rule_set.this.rule[0].condition[7].boolean_expression[0].evaluate[0].is_in_address_list[0].address_lists) == 1
    error_message = "TLS and the address list must reach AWS."
  }

  assert {
    condition     = aws_mailmanager_rule_set.this.rule[0].unless[0].string_expression[0].evaluate[0].attribute == "TO" && aws_mailmanager_rule_set.this.rule[0].unless[1].string_expression[0].evaluate[0].mime_header_attribute == "X-Skip" && aws_mailmanager_rule_set.this.rule[0].unless[2].verdict_expression[0].operator == "NOT_EQUALS" && aws_mailmanager_rule_set.this.rule[0].unless[2].verdict_expression[0].evaluate[0].attribute == "DKIM" && aws_mailmanager_rule_set.this.rule[0].unless[3].dmarc_expression[0].values == tolist(["REJECT"]) && aws_mailmanager_rule_set.this.rule[0].unless[4].ip_expression[0].operator == "NOT_CIDR_MATCHES" && aws_mailmanager_rule_set.this.rule[0].unless[5].number_expression[0].value == 0 && aws_mailmanager_rule_set.this.rule[0].unless[6].boolean_expression[0].operator == "IS_FALSE" && aws_mailmanager_rule_set.this.rule[0].unless[6].boolean_expression[0].evaluate[0].attribute == "READ_RECEIPT_REQUESTED" && aws_mailmanager_rule_set.this.rule[0].unless[7].boolean_expression[0].operator == "IS_FALSE" && aws_mailmanager_rule_set.this.rule[0].unless[7].boolean_expression[0].evaluate[0].is_in_address_list[0].attribute == "MAIL_FROM" && aws_mailmanager_rule_set.this.rule[0].unless[8].string_expression[0].evaluate[0].client_certificate_attribute == "SAN_DNS_NAME"
    error_message = "unless must take the same conditions."
  }
}

run "actions" {
  command   = apply
  state_key = "actions"

  variables {
    archive                  = { retention = "PERMANENT" }
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/extra"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"

    relays = {
      workspace = { server = "aspmx.l.google.com" }
      gateway   = { server = "smtp.example.net", port = 587, login = { secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:relay-AbCdEf" } }
    }

    rules = [
      {
        name = "first"
        actions = [
          { add_header = { name = "X-Route", value = "orders" } },
          { archive = {}, on_failure = "drop" },
          { archive = { id = "a-other" } },
          { s3 = { bucket_arn = "arn:aws:s3:::inbox", prefix = "orders/", encrypted_bucket = { kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }, on_failure = "drop" },
          { sns = { topic_arn = "arn:aws:sns:eu-central-1:111122223333:mails", headers_only = true, encrypted_topic = { kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111" } } },
          { sns = { topic_arn = "arn:aws:sns:eu-central-1:111122223333:mails", base64 = true } },
          { lambda = { function_arn = "arn:aws:lambda:eu-central-1:111122223333:function:mails" } },
          { lambda = { function_arn = "arn:aws:lambda:eu-central-1:111122223333:function:mails:live", wait = true, retry_minutes = 0 } },
        ]
      },
      {
        name = "second"
        actions = [
          { replace_recipients = ["office@example.com"] },
          { relay = { to = "gateway", keep_mail_from = true }, on_failure = "drop" },
          { relay = { to = "workspace" } },
          { send = { identity_arns = ["arn:aws:ses:eu-central-1:111122223333:identity/example.com"], configuration_set_arns = ["arn:aws:ses:eu-central-1:111122223333:configuration-set/main"] } },
          { bounce = { sender = "postmaster@example.com", reason = "No such address", message = "Please check the address." } },
          { drop = true },
        ]
      },
    ]
  }

  assert {
    condition     = aws_mailmanager_rule_set.this.rule[0].action[0].add_header[0].header_name == "X-Route" && aws_mailmanager_rule_set.this.rule[0].action[0].add_header[0].header_value == "orders" && aws_mailmanager_rule_set.this.rule[0].action[1].archive[0].target_archive == "a-0123456789abcdef" && aws_mailmanager_rule_set.this.rule[0].action[1].archive[0].action_failure_policy == "DROP" && aws_mailmanager_rule_set.this.rule[0].action[2].archive[0].target_archive == "a-other" && aws_mailmanager_rule_set.this.rule[0].action[2].archive[0].action_failure_policy == "CONTINUE"
    error_message = "Header and archives must reach AWS."
  }

  assert {
    condition     = aws_mailmanager_rule_set.this.rule[0].action[3].write_to_s3[0].s3_prefix == "orders/" && aws_mailmanager_rule_set.this.rule[0].action[3].write_to_s3[0].s3_sse_kms_key_id == "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_mailmanager_rule_set.this.rule[0].action[3].write_to_s3[0].action_failure_policy == "DROP" && aws_mailmanager_rule_set.this.rule[0].action[4].publish_to_sns[0].payload_type == "HEADERS" && aws_mailmanager_rule_set.this.rule[0].action[4].publish_to_sns[0].encoding == "UTF-8" && aws_mailmanager_rule_set.this.rule[0].action[4].publish_to_sns[0].topic_arn == "arn:aws:sns:eu-central-1:111122223333:mails" && aws_mailmanager_rule_set.this.rule[0].action[5].publish_to_sns[0].payload_type == "CONTENT" && aws_mailmanager_rule_set.this.rule[0].action[5].publish_to_sns[0].encoding == "BASE64" && aws_mailmanager_rule_set.this.rule[0].action[4].publish_to_sns[0].role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "S3 and SNS must reach AWS."
  }

  assert {
    condition     = aws_mailmanager_rule_set.this.rule[0].action[6].invoke_lambda[0].invocation_type == "EVENT" && aws_mailmanager_rule_set.this.rule[0].action[6].invoke_lambda[0].retry_time_minutes == null && aws_mailmanager_rule_set.this.rule[0].action[7].invoke_lambda[0].invocation_type == "REQUEST_RESPONSE" && aws_mailmanager_rule_set.this.rule[0].action[7].invoke_lambda[0].retry_time_minutes == 0 && aws_mailmanager_rule_set.this.rule[0].action[7].invoke_lambda[0].function_arn == "arn:aws:lambda:eu-central-1:111122223333:function:mails:live" && aws_mailmanager_rule_set.this.rule[0].action[6].invoke_lambda[0].role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "Both ways to call a function must reach AWS."
  }

  assert {
    condition     = aws_mailmanager_rule_set.this.rule[1].action[0].replace_recipient[0].replace_with == tolist(["office@example.com"]) && aws_mailmanager_rule_set.this.rule[1].action[1].relay[0].relay == "rl-0123456789abcdef" && aws_mailmanager_rule_set.this.rule[1].action[1].relay[0].mail_from == "PRESERVE" && aws_mailmanager_rule_set.this.rule[1].action[1].relay[0].action_failure_policy == "DROP" && aws_mailmanager_rule_set.this.rule[1].action[2].relay[0].mail_from == "REPLACE" && aws_mailmanager_rule_set.this.rule[1].action[3].send[0].role_arn == "arn:aws:iam::111122223333:role/mocked" && length(aws_mailmanager_rule_set.this.rule[1].action[5].drop) == 1
    error_message = "Relay, new recipients, send and drop must reach AWS."
  }

  assert {
    condition     = aws_mailmanager_rule_set.this.rule[1].action[4].bounce[0].sender == "postmaster@example.com" && aws_mailmanager_rule_set.this.rule[1].action[4].bounce[0].diagnostic_message == "No such address" && aws_mailmanager_rule_set.this.rule[1].action[4].bounce[0].message == "Please check the address." && aws_mailmanager_rule_set.this.rule[1].action[4].bounce[0].smtp_reply_code == "550" && aws_mailmanager_rule_set.this.rule[1].action[4].bounce[0].status_code == "5.7.1" && aws_mailmanager_rule_set.this.rule[1].action[4].bounce[0].role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The bounce must reach AWS."
  }

  assert {
    condition     = aws_mailmanager_archive.this[0].name == "shop-prod-inbox-${substr(sha1("shop-prod-inbox/arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"), 0, 6)}" && aws_mailmanager_archive.this[0].retention[0].retention_period == "PERMANENT" && aws_mailmanager_archive.this[0].kms_key_arn == var.kms_key_arn && output.archive_arn == "arn:aws:ses:eu-central-1:111122223333:mailmanager-archive/a-0123456789abcdef"
    error_message = "The archive must use your key."
  }

  assert {
    condition     = aws_mailmanager_relay.this["workspace"].name == "shop-prod-inbox-workspace" && aws_mailmanager_relay.this["workspace"].server_name == "aspmx.l.google.com" && aws_mailmanager_relay.this["workspace"].server_port == 25 && length(aws_mailmanager_relay.this["workspace"].authentication[0].no_authentication) == 1 && aws_mailmanager_relay.this["gateway"].server_port == 587 && aws_mailmanager_relay.this["gateway"].authentication[0].secret_arn == "arn:aws:secretsmanager:eu-central-1:111122223333:secret:relay-AbCdEf" && length(aws_mailmanager_relay.this["gateway"].authentication[0].no_authentication) == 0 && aws_mailmanager_relay.this["gateway"].tags["Name"] == "shop-prod-inbox-gateway"
    error_message = "Each relay must have its server and login."
  }

  assert {
    condition     = toset(keys(local.role_statements)) == toset(["CallFunctions", "EncryptMails", "EncryptMessages", "FindBuckets", "PublishMails", "SendBounces", "SendMails", "WriteMails"]) && tolist(local.role_statements["WriteMails"].resources) == tolist(["arn:aws:s3:::inbox/orders/*"]) && tolist(local.role_statements["EncryptMails"].actions) == tolist(["kms:GenerateDataKey"]) && local.role_statements["EncryptMails"].conditions[0].values[0] == "s3.*.amazonaws.com" && tolist(local.role_statements["EncryptMessages"].actions) == tolist(["kms:Decrypt", "kms:GenerateDataKey"]) && local.role_statements["EncryptMessages"].conditions[0].values[0] == "sns.eu-central-1.amazonaws.com" && tolist(local.role_statements["PublishMails"].resources) == tolist(["arn:aws:sns:eu-central-1:111122223333:mails"])
    error_message = "The role must write, encrypt and publish only for these targets."
  }

  assert {
    condition     = toset(local.role_statements["CallFunctions"].resources) == toset(["arn:aws:lambda:eu-central-1:111122223333:function:mails", "arn:aws:lambda:eu-central-1:111122223333:function:mails:live"]) && toset(local.role_statements["SendMails"].resources) == toset(["arn:aws:ses:eu-central-1:111122223333:identity/example.com", "arn:aws:ses:eu-central-1:111122223333:configuration-set/main"]) && tolist(local.role_statements["SendBounces"].resources) == tolist(["arn:aws:ses:eu-central-1:111122223333:identity/*"]) && local.role_statements["SendBounces"].conditions[0].variable == "ses:FromAddress" && tolist(local.role_statements["SendBounces"].conditions[0].values) == tolist(["postmaster@example.com"])
    error_message = "The role must call, send and bounce only as the rules say."
  }
}

run "actions_off_again" {
  command   = apply
  state_key = "actions"

  assert {
    condition     = length(aws_mailmanager_archive.this) == 0 && length(aws_mailmanager_relay.this) == 0 && length(module.log_group) == 0 && length(aws_cloudwatch_log_delivery.this) == 0 && length(output.alarm_arns) == 0 && length(aws_mailmanager_rule_set.this.rule) == 1
    error_message = "Archive and relays must go."
  }
}

run "own_role" {
  command = apply

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/own" }
  }

  assert {
    condition     = length(module.role) == 0 && aws_mailmanager_rule_set.this.rule[0].action[0].write_to_s3[0].role_arn == "arn:aws:iam::111122223333:role/own" && output.role_arn == null
    error_message = "With an own role the module must make none."
  }
}

run "logs" {
  command   = apply
  state_key = "logs"

  variables {
    mail_logs = { create = true, retention_in_days = 14 }
  }

  assert {
    condition     = toset(keys(module.log_group)) == toset(["messages", "policy", "rules"]) && aws_cloudwatch_log_delivery_source.this["messages"].log_type == "APPLICATION_LOGS" && aws_cloudwatch_log_delivery_source.this["messages"].resource_arn == output.arn && aws_cloudwatch_log_delivery_source.this["policy"].log_type == "TRAFFIC_POLICY_DEBUG_LOGS" && aws_cloudwatch_log_delivery_source.this["policy"].resource_arn == output.arn && aws_cloudwatch_log_delivery_source.this["rules"].log_type == "APPLICATION_LOGS" && aws_cloudwatch_log_delivery_source.this["rules"].resource_arn == "arn:aws:ses:eu-central-1:111122223333:mailmanager-rule-set/rs-0123456789abcdef"
    error_message = "All three logs must come from the endpoint and the rules."
  }

  assert {
    condition     = module.log_group["policy"].name == "/aws/vendedlogs/ses/shop-prod-inbox/policy" && module.log_group["policy"].kms_key_arn == var.kms_key_arn && aws_cloudwatch_log_delivery_source.this["policy"].name == "shop-prod-inbox-ses-policy" && aws_cloudwatch_log_delivery_destination.this["policy"].output_format == "json" && aws_cloudwatch_log_delivery.this["policy"].delivery_source_name == "shop-prod-inbox-ses-policy"
    error_message = "Each log must have its own encrypted group and delivery."
  }
}

run "one_log" {
  command   = apply
  state_key = "logs"

  variables {
    name      = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    archive   = {}
    mail_logs = { create = true, types = ["messages"] }
  }

  assert {
    condition     = toset(keys(module.log_group)) == toset(["messages"]) && length(aws_cloudwatch_log_delivery_source.this["messages"].name) == 60 && length(aws_mailmanager_ingress_point.this.name) == 63 && length(aws_mailmanager_archive.this[0].name) == 64
    error_message = "One log, with the longest name, must work."
  }
}

run "logs_off_again" {
  command   = apply
  state_key = "logs"

  assert {
    condition     = length(module.log_group) == 0 && length(aws_cloudwatch_log_delivery_source.this) == 0 && length(aws_cloudwatch_log_delivery_destination.this) == 0 && length(aws_cloudwatch_log_delivery.this) == 0
    error_message = "All logs must go."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    relays = { office = { server = "mail.example.net" } }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:alerts", thresholds = { failed_actions = 5 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["failed_actions", "office_rejected"]) && local.possible_alarms["failed_actions"].threshold == 5 && local.possible_alarms["office_rejected"].threshold == 0
    error_message = "Both alarms must exist with their thresholds."
  }

  assert {
    condition     = local.possible_alarms["failed_actions"].metric_queries["total"].dimensions == { RuleSetId = "rs-0123456789abcdef" } && local.possible_alarms["failed_actions"].metric_queries["failed"].expression == "total - good" && local.possible_alarms["office_rejected"].metric_queries["rejected"].dimensions == { RelayId = "rl-0123456789abcdef" }
    error_message = "The alarms must watch only the rules and relay of this module."
  }
}

run "one_alarm" {
  command   = apply
  state_key = "alarms"

  variables {
    relays = { office = { server = "mail.example.net" } }
    alarms = { create = true, disabled = ["failed_actions"], thresholds = { failed_actions = 5 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["office_rejected"])
    error_message = "disabled must win over thresholds."
  }
}

run "alarms_off_again" {
  command   = apply
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "All alarms must go."
  }
}

run "other_partition" {
  command = apply

  providers = {
    aws = aws.govcloud
  }

  variables {
    kms_key_arn = "arn:aws-us-gov:kms:us-gov-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    rules       = [{ name = "all", actions = [{ bounce = { sender = "postmaster@example.com", reason = "Closed" } }] }]
  }

  assert {
    condition     = tolist(local.role_statements["SendBounces"].resources) == tolist(["arn:aws-us-gov:ses:us-gov-west-1:111122223333:identity/*"])
    error_message = "ARNs must have the partition and Region of the provider."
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
    name = "inbox-"
  }

  expect_failures = [var.name]
}

run "long_name" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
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

run "wrong_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "key_not_allowed" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/mail"
  }

  expect_failures = [var.kms_key_arn]
}

run "no_recipient" {
  command = plan

  variables {
    allowed_recipients = []
  }

  expect_failures = [var.allowed_recipients]
}

run "wrong_recipient" {
  command = plan

  variables {
    allowed_recipients = ["example.com"]
  }

  expect_failures = [var.allowed_recipients]
}

run "open_for_all" {
  command = plan

  variables {
    allowed_recipients = ["*"]
  }

  expect_failures = [var.allowed_recipients]
}

run "wrong_source" {
  command = plan

  variables {
    allowed_sources = ["192.0.2.1"]
  }

  expect_failures = [var.allowed_sources]
}

run "source_not_first" {
  command = plan

  variables {
    allowed_sources = ["192.0.2.1/24"]
  }

  expect_failures = [var.allowed_sources]
}

run "blocked_not_first" {
  command = plan

  variables {
    blocked_sources = ["2001:db8::1/32"]
  }

  expect_failures = [var.blocked_sources]
}

run "wrong_blocked_source" {
  command = plan

  variables {
    blocked_sources = ["example.com"]
  }

  expect_failures = [var.blocked_sources]
}

run "wrong_blocked_recipient" {
  command = plan

  variables {
    blocked_recipients = ["*"]
  }

  expect_failures = [var.blocked_recipients]
}

run "small_size" {
  command = plan

  variables {
    max_message_size_mb = 0
  }

  expect_failures = [var.max_message_size_mb]
}

run "large_size" {
  command = plan

  variables {
    max_message_size_mb = 41
  }

  expect_failures = [var.max_message_size_mb]
}

run "wrong_type" {
  command = plan

  variables {
    connection = { type = "public" }
  }

  expect_failures = [var.connection]
}

run "no_type" {
  command = plan

  variables {
    connection = { type = null }
  }

  expect_failures = [var.connection]
}

run "wrong_ip_type" {
  command = plan

  variables {
    connection = { type = "open", ip_type = "ipv6" }
  }

  expect_failures = [var.connection]
}

run "password_missing" {
  command = plan

  variables {
    connection = { type = "password" }
  }

  expect_failures = [var.connection]
}

run "password_not_needed" {
  command = plan

  variables {
    connection = { type = "open", password_secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:x-AbCdEf" }
  }

  expect_failures = [var.connection]
}

run "password_as_value" {
  command = plan

  variables {
    connection = { type = "password", password_secret_arn = "x" }
  }

  expect_failures = [var.connection]
}

run "certificate_missing" {
  command = plan

  variables {
    connection = { type = "certificate" }
  }

  expect_failures = [var.connection]
}

run "revocation_not_needed" {
  command = plan

  variables {
    connection = { type = "open", revocation_lists = "-----BEGIN X509 CRL-----" }
  }

  expect_failures = [var.connection]
}

run "certificate_no_pem" {
  command = plan

  variables {
    connection = { type = "certificate", ca_certificates = "x" }
  }

  expect_failures = [var.connection]
}

run "private_key" {
  command = plan

  variables {
    connection = { type = "certificate", ca_certificates = "-----BEGIN PRIVATE KEY-----" }
  }

  expect_failures = [var.connection]
}

run "wrong_vpc_endpoint" {
  command = plan

  variables {
    connection = { type = "open", vpc_endpoint = { id = "vpc-0123456789abcdef0" } }
  }

  expect_failures = [var.connection]
}

run "private_dual_stack" {
  command = plan

  variables {
    connection = { type = "open", ip_type = "dual_stack", vpc_endpoint = { id = "vpce-0123456789abcdef0" } }
  }

  expect_failures = [var.connection]
}

run "wrong_tls" {
  command = plan

  variables {
    tls = "1.1"
  }

  expect_failures = [var.tls]
}

run "optional_tls_with_password" {
  command = plan

  variables {
    tls        = "optional"
    connection = { type = "password", password_secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:x-AbCdEf" }
  }

  expect_failures = [var.tls]
}

run "optional_tls_with_fips" {
  command = plan

  variables {
    tls  = "optional"
    fips = true
  }

  expect_failures = [var.fips]
}

run "no_rule" {
  command = plan

  variables {
    rules = []
  }

  expect_failures = [var.rules]
}

run "too_many_rules" {
  command = plan

  variables {
    rules = [for number in range(41) : { name = "r${number}", actions = [{ drop = true }] }]
  }

  expect_failures = [var.rules]
}

run "wrong_rule_name" {
  command = plan

  variables {
    rules = [{ name = "a b", actions = [{ drop = true }] }]
  }

  expect_failures = [var.rules]
}

run "same_rule_name" {
  command = plan

  variables {
    rules = [{ name = "a", actions = [{ drop = true }] }, { name = "a", actions = [{ drop = true }] }]
  }

  expect_failures = [var.rules]
}

run "no_action" {
  command = plan

  variables {
    rules = [{ name = "a", actions = [] }]
  }

  expect_failures = [var.rules]
}

run "too_many_actions" {
  command = plan

  variables {
    rules = [{ name = "a", actions = [for number in range(11) : { drop = true }] }]
  }

  expect_failures = [var.rules]
}

run "too_many_conditions" {
  command = plan

  variables {
    rules = [{ name = "a", conditions = [for number in range(11) : { property = "SUBJECT", values = ["${number}"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [var.rules]
}

run "empty_action" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{}] }]
  }

  expect_failures = [var.rules]
}

run "two_actions_in_one" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ drop = true, add_header = { name = "X-A", value = "a" } }] }]
  }

  expect_failures = [var.rules]
}

run "wrong_on_failure" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ drop = true, on_failure = "stop" }] }]
  }

  expect_failures = [var.rules]
}

run "wrong_header" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ add_header = { name = "Route", value = "a" } }] }]
  }

  expect_failures = [var.rules]
}

run "archive_missing" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ archive = {} }] }]
  }

  expect_failures = [var.rules]
}

run "wrong_archive" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ archive = { id = "mail" } }] }]
  }

  expect_failures = [var.rules]
}

run "wrong_bucket" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ s3 = { bucket_arn = "inbox" } }] }]
  }

  expect_failures = [var.rules]
}

run "wrong_prefix" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ s3 = { bucket_arn = "arn:aws:s3:::inbox", prefix = "a b" } }] }]
  }

  expect_failures = [var.rules]
}

run "wrong_bucket_key" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ s3 = { bucket_arn = "arn:aws:s3:::inbox", encrypted_bucket = { kms_key_arn = "alias/x" } } }] }]
  }

  expect_failures = [var.rules]
}

run "fifo_topic" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ sns = { topic_arn = "arn:aws:sns:eu-central-1:111122223333:mails.fifo" } }] }]
  }

  expect_failures = [var.rules]
}

run "base64_headers" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ sns = { topic_arn = "arn:aws:sns:eu-central-1:111122223333:mails", headers_only = true, base64 = true } }] }]
  }

  expect_failures = [var.rules]
}

run "wrong_function" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ lambda = { function_arn = "mails" } }] }]
  }

  expect_failures = [var.rules]
}

run "retry_without_wait" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ lambda = { function_arn = "arn:aws:lambda:eu-central-1:111122223333:function:mails", retry_minutes = 5 } }] }]
  }

  expect_failures = [var.rules]
}

run "unknown_relay" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ relay = { to = "office" } }] }]
  }

  expect_failures = [var.rules]
}

run "no_new_recipient" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ replace_recipients = [] }] }]
  }

  expect_failures = [var.rules]
}

run "named_recipient" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ replace_recipients = ["Office <office@example.com>"] }] }]
  }

  expect_failures = [var.rules]
}

run "send_without_identity" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ send = { identity_arns = [], configuration_set_arns = [] } }] }]
  }

  expect_failures = [var.rules]
}

run "send_null_configuration_set" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ send = { identity_arns = ["arn:aws:ses:eu-central-1:111122223333:identity/example.com"], configuration_set_arns = null } }] }]
  }

  expect_failures = [var.rules]
}

run "wrong_bounce_sender" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ bounce = { sender = "example.com", reason = "x" } }] }]
  }

  expect_failures = [var.rules]
}

run "mixed_bounce_codes" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ bounce = { sender = "a@example.com", reason = "x", smtp_code = "450" } }] }]
  }

  expect_failures = [var.rules]
}

run "wrong_relay_label" {
  command = plan

  variables {
    relays = { "My Relay" = { server = "mail.example.net" } }
  }

  expect_failures = [var.relays]
}

run "wrong_relay_server" {
  command = plan

  variables {
    relays = { office = { server = "smtp://mail.example.net" } }
  }

  expect_failures = [var.relays]
}

run "wrong_relay_port" {
  command = plan

  variables {
    relays = { office = { server = "mail.example.net", port = 0 } }
  }

  expect_failures = [var.relays]
}

run "relay_password_as_value" {
  command = plan

  variables {
    relays = { office = { server = "mail.example.net", login = { secret_arn = "secret" } } }
  }

  expect_failures = [var.relays]
}

run "wrong_retention" {
  command = plan

  variables {
    archive = { retention = "FOREVER" }
  }

  expect_failures = [var.archive]
}

run "wrong_role" {
  command = plan

  variables {
    role = { arn = "own" }
  }

  expect_failures = [var.role]
}

run "role_not_used" {
  command = plan

  variables {
    role  = { arn = "arn:aws:iam::111122223333:role/own" }
    rules = [{ name = "x", actions = [{ drop = true }] }]
  }

  expect_failures = [var.role]
}

run "policies_for_own_role" {
  command = plan

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/own" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/x"]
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

run "wrong_log_type" {
  command = plan

  variables {
    mail_logs = { types = ["all"] }
  }

  expect_failures = [var.mail_logs]
}

run "wrong_log_retention" {
  command = plan

  variables {
    mail_logs = { retention_in_days = 4 }
  }

  expect_failures = [var.mail_logs]
}

run "wrong_alarm_key" {
  command = plan

  variables {
    alarms = { disabled = ["office_rejected"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { failed_actions = -1 } }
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

run "unknown_property" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "BODY", values = ["x"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "wrong_operator" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "SPF", operator = "CONTAINS", values = ["PASS"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "wrong_verdict" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "SPF", values = ["OK"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "wrong_dmarc" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "DMARC_POLICY", values = ["ALLOW"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "wrong_range" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "SOURCE_IP", values = ["192.0.2.0/33"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "range_not_first" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "SOURCE_IP", values = ["192.0.2.1/24"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "range_ipv6" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "SOURCE_IP", values = ["2001:db8::/32"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "wrong_number" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "MESSAGE_SIZE", values = ["1 MB"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "two_numbers" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "MESSAGE_SIZE", values = ["1", "2"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "wrong_boolean" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "TLS", values = ["yes"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "no_value" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "SUBJECT", values = [] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "too_many_values" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "SUBJECT", values = [for number in range(11) : tostring(number)] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "wrong_header_name" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "X-a b", values = ["x"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "wrong_list" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "RECIPIENT", operator = "IN_ADDRESS_LIST", values = ["list"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "list_of_subjects" {
  command = plan

  variables {
    rules = [{ name = "x", conditions = [{ property = "SUBJECT", operator = "IN_ADDRESS_LIST", values = ["arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-0"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "wrong_unless" {
  command = plan

  variables {
    rules = [{ name = "x", unless = [{ property = "BODY", values = ["x"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "topic_elsewhere" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ sns = { topic_arn = "arn:aws:sns:us-east-1:111122223333:mails" } }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "function_of_other_account" {
  command = plan

  variables {
    rules = [{ name = "x", actions = [{ lambda = { function_arn = "arn:aws:lambda:eu-central-1:444455556666:function:mails" } }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "too_many_relays" {
  command = plan

  variables {
    relays = { office = { server = "mail.example.net" } }
    rules  = [for number in range(2) : { name = "r${number}", actions = [for index in range(6) : { relay = { to = "office" } }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}

run "fips_in_europe" {
  command = plan

  variables {
    fips = true
  }

  expect_failures = [aws_mailmanager_ingress_point.this]
}

run "secret_elsewhere" {
  command = plan

  variables {
    connection = { type = "password", password_secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:x-AbCdEf" }
  }

  expect_failures = [aws_mailmanager_ingress_point.this]
}

run "key_elsewhere" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      key_state      = "Disabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      origin         = "AWS_KMS"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_aws" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      origin         = "AWS_KMS"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_asymmetric" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      origin         = "AWS_KMS"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_for_signing" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      origin         = "AWS_KMS"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_imported" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      origin         = "EXTERNAL"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_other_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      origin         = "AWS_KMS"
      aws_account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "address_lists" {
  command   = apply
  state_key = "lists"

  variables {
    tags               = { Team = "shop" }
    allowed_recipients = ["arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-x1", "arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-x2"]
    address_lists = {
      staff     = { recipients = "allowed" }
      closed    = { recipients = "blocked" }
      customers = {}
    }
    rules = [{
      name       = "customers"
      conditions = [{ property = "MAIL_FROM", operator = "IN_ADDRESS_LIST", values = ["customers"] }, { property = "SUBJECT", values = ["customers"] }]
      unless     = [{ property = "RECIPIENT", operator = "NOT_IN_ADDRESS_LIST", values = ["staff"] }]
      actions    = [{ drop = true }]
    }]
  }

  override_resource {
    target = aws_cloudcontrolapi_resource.address_list["staff"]
    values = { id = "al-staff" }
  }

  override_resource {
    target = aws_cloudcontrolapi_resource.address_list["closed"]
    values = { id = "al-closed" }
  }

  override_resource {
    target = aws_cloudcontrolapi_resource.address_list["customers"]
    values = { id = "al-customers" }
  }

  assert {
    condition = jsondecode(aws_cloudcontrolapi_resource.address_list["staff"].desired_state) == {
      AddressListName = "shop-prod-inbox-staff"
      Tags            = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "prod" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-prod-inbox-staff" }, { Key = "Team", Value = "shop" }]
    }
    error_message = "A list must have only a name and tags, and never an address."
  }

  assert {
    condition     = [for statement in aws_mailmanager_traffic_policy.this.policy_statement : "${statement.action} ${one(statement.condition[0].boolean_expression[0].evaluate[0].is_in_address_list[0].address_lists)}"] == ["DENY arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-closed", "ALLOW arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-x1", "ALLOW arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-x2", "ALLOW arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-staff"]
    error_message = "Each list needs its own statement, because AWS takes one list in a condition."
  }

  assert {
    condition     = aws_mailmanager_rule_set.this.rule[0].condition[0].boolean_expression[0].evaluate[0].is_in_address_list[0].address_lists == tolist(["arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-customers"]) && aws_mailmanager_rule_set.this.rule[0].condition[1].string_expression[0].values == tolist(["customers"]) && aws_mailmanager_rule_set.this.rule[0].unless[0].boolean_expression[0].operator == "IS_FALSE" && aws_mailmanager_rule_set.this.rule[0].unless[0].boolean_expression[0].evaluate[0].is_in_address_list[0].address_lists == tolist(["arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-staff"])
    error_message = "A label must become the ARN only where a list is asked for."
  }

  assert {
    condition     = output.address_list_arns["customers"] == "arn:aws:ses:eu-central-1:111122223333:mailmanager-address-list/al-customers" && length(output.dns_records) == 0
    error_message = "Other calls need the ARN, and a list gives no domain for an MX record."
  }
}

run "address_list_cannot_be_renamed" {
  command   = plan
  state_key = "lists"

  variables {
    name          = "other"
    address_lists = { staff = { recipients = "allowed" } }
  }

  expect_failures = [aws_cloudcontrolapi_resource.address_list]
}

run "address_lists_off_again" {
  command   = apply
  state_key = "lists"

  assert {
    condition     = length(aws_cloudcontrolapi_resource.address_list) + length(terraform_data.address_list) + length(output.address_list_arns) == 0 && length(aws_mailmanager_rule_set.this.rule) == 1
    error_message = "Without the input the lists must go."
  }
}

run "only_an_address_list" {
  command   = plan
  state_key = "only_list"

  variables {
    allowed_recipients = []
    address_lists      = { staff = { recipients = "allowed" } }
  }

  assert {
    condition     = length(aws_mailmanager_traffic_policy.this.policy_statement) == 1
    error_message = "A list alone is enough to say who gets mail."
  }
}

run "nobody_allowed" {
  command = plan

  variables {
    allowed_recipients = []
    address_lists      = { staff = { recipients = "blocked" } }
  }

  expect_failures = [var.allowed_recipients]
}

run "wrong_address_list_label" {
  command = plan

  variables {
    address_lists = { Staff = {} }
  }

  expect_failures = [var.address_lists]
}

run "wrong_address_list_recipients" {
  command = plan

  variables {
    address_lists = { staff = { recipients = "all" } }
  }

  expect_failures = [var.address_lists]
}

run "too_many_address_lists" {
  command = plan

  variables {
    address_lists = { for number in range(101) : "list-${number}" => {} }
  }

  expect_failures = [var.address_lists]
}

run "too_many_policy_statements" {
  command = plan

  variables {
    allowed_sources = ["192.0.2.0/24", "2001:db8::/32"]
    address_lists   = { for number in range(10) : "list-${number}" => { recipients = "allowed" } }
  }

  expect_failures = [aws_mailmanager_traffic_policy.this]
}

run "two_lists_in_one_condition" {
  command = plan

  variables {
    address_lists = { a = {}, b = {} }
    rules         = [{ name = "x", conditions = [{ property = "RECIPIENT", operator = "IN_ADDRESS_LIST", values = ["a", "b"] }], actions = [{ drop = true }] }]
  }

  expect_failures = [aws_mailmanager_rule_set.this]
}
