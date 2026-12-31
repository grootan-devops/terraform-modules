variables {
  application = "shop"
  environment = "dev"
  name        = "dns"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_route53_resolver_rule" {
    defaults = {
      id  = "rslvr-rr-mock"
      arn = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-rule/rslvr-rr-mock"
    }
  }

  mock_resource "aws_route53_resolver_query_log_config" {
    defaults = {
      id  = "rqlc-mock"
      arn = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-query-log-config/rqlc-mock"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = length(aws_route53_resolver_endpoint.this) + length(aws_route53_resolver_rule.this) + length(aws_route53_resolver_rule_association.this) + length(aws_route53_resolver_dnssec_config.this) + length(aws_route53_resolver_config.this) + length(aws_route53_resolver_query_log_config.this) + length(aws_route53_resolver_query_log_config_association.this) + length(module.query_log_group) + length(output.alarm_arns) == 0
    error_message = "Nothing may be created by default."
  }

  assert {
    condition     = output.query_log_config_id == null && output.query_log_config_arn == null && output.query_log_group_name == null && length(output.endpoint_ids) == 0
    error_message = "Every output must be empty by default."
  }
}

run "endpoints_and_rules" {
  command   = apply
  state_key = "all"

  variables {
    endpoints = {
      inbound    = { direction = "INBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"], protocols = ["Do53", "DoH-FIPS"], address_metrics = true }
      outbound   = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"], protocols = ["Do53", "DoH"], target_metrics = true, fixed_ips = [{ ip = "10.0.0.10" }, { ip = "10.0.1.10" }] }
      delegation = { direction = "INBOUND_DELEGATION", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"], ip_type = "DUALSTACK", fixed_ips = [{ ip = "10.0.0.11", ipv6 = "2001:db8::11" }, { ip = "10.0.1.11", ipv6 = "2001:db8:1::11" }] }
    }
    rules = {
      corp    = { domain_name = "corp.example.com", endpoint = "outbound", targets = [{ ip = "192.168.0.2" }, { ipv6 = "2001:db8::2", port = 5353 }, { ip = "192.168.0.3", protocol = "DoH" }], vpc_ids = { hub = "vpc-0123456789abcdef0", app = "vpc-0123456789abcdef1" } }
      aws     = { domain_name = "aws.corp.example.com", type = "SYSTEM", vpc_ids = { hub = "vpc-0123456789abcdef0" } }
      foreign = { domain_name = "partner.example.com", endpoint_id = "rslvr-out-0123456789abcdef0", targets = [{ ip = "192.168.0.4" }] }
    }
    shared_rules = { central = { rule_id = "rslvr-rr-0123456789abcdef0", vpc_ids = { app = "vpc-0123456789abcdef1" } } }
    tags         = { Team = "network", Name = "ignored" }
    alarms       = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", disabled = ["inbound_capacity"], thresholds = { outbound_capacity = 2 } }
  }

  assert {
    condition     = aws_route53_resolver_endpoint.this["inbound"].direction == "INBOUND" && aws_route53_resolver_endpoint.this["inbound"].rni_enhanced_metrics_enabled && aws_route53_resolver_endpoint.this["inbound"].target_name_server_metrics_enabled != true && aws_route53_resolver_endpoint.this["inbound"].protocols == toset(["Do53", "DoH-FIPS"])
    error_message = "The inbound endpoint must have its settings."
  }

  assert {
    condition     = aws_route53_resolver_endpoint.this["outbound"].target_name_server_metrics_enabled && toset(aws_route53_resolver_endpoint.this["outbound"].ip_address[*].ip) == toset(["10.0.0.10", "10.0.1.10"])
    error_message = "The outbound endpoint must have its addresses."
  }

  assert {
    condition     = aws_route53_resolver_endpoint.this["delegation"].resolver_endpoint_type == "DUALSTACK" && length(aws_route53_resolver_endpoint.this["delegation"].ip_address) == 2
    error_message = "The delegation endpoint must have both kinds of address."
  }

  assert {
    condition     = aws_route53_resolver_endpoint.this["inbound"].tags["Name"] == "shop-dev-dns-inbound" && aws_route53_resolver_endpoint.this["inbound"].tags["Team"] == "network"
    error_message = "Names and tags must be set."
  }

  assert {
    condition     = toset([for target in aws_route53_resolver_rule.this["corp"].target_ip : target.port]) == toset([53, 5353, 443]) && aws_route53_resolver_rule.this["corp"].resolver_endpoint_id == output.endpoint_ids["outbound"]
    error_message = "A target has port 53, 443 with DoH, or its own."
  }

  assert {
    condition     = aws_route53_resolver_rule.this["aws"].rule_type == "SYSTEM" && aws_route53_resolver_rule.this["aws"].resolver_endpoint_id == null && aws_route53_resolver_rule.this["foreign"].resolver_endpoint_id == "rslvr-out-0123456789abcdef0"
    error_message = "SYSTEM rules and foreign endpoints must work."
  }

  assert {
    condition     = toset(keys(aws_route53_resolver_rule_association.this)) == toset(["corp/hub", "corp/app", "aws/hub", "central/app"]) && aws_route53_resolver_rule_association.this["central/app"].resolver_rule_id == "rslvr-rr-0123456789abcdef0"
    error_message = "Each VPC must be joined to its rules."
  }

  assert {
    condition     = length(output.alarm_arns) == 8 && !contains(keys(output.alarm_arns), "inbound_capacity") && local.alarms["outbound_capacity"].threshold == 2 && local.alarms["inbound_healthy_addresses"].threshold == 2
    error_message = "Three alarms for each endpoint, without the disabled one."
  }

  assert {
    condition     = length(output.rule_arns) == 3 && length(output.rule_ids) == 3 && length(setsubtract(["10.0.0.10", "10.0.1.10"], output.endpoint_ip_addresses["outbound"])) == 0
    error_message = "Rules and addresses must be outputs."
  }
}

run "endpoints_and_rules_off" {
  command   = apply
  state_key = "all"

  assert {
    condition     = length(aws_route53_resolver_endpoint.this) + length(aws_route53_resolver_rule.this) + length(aws_route53_resolver_rule_association.this) + length(output.alarm_arns) == 0
    error_message = "Everything must go again."
  }
}

run "query_logs_and_vpc_settings" {
  command = apply

  variables {
    query_logs        = { create = true, vpc_ids = { hub = "vpc-0123456789abcdef0" }, retention_in_days = 7 }
    shared_query_logs = { central = { config_id = "rqlc-0123456789abcdef", vpc_ids = { app = "vpc-0123456789abcdef1" } } }
    kms_key_arn       = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    vpc_settings = {
      hub = { vpc_id = "vpc-0123456789abcdef0", dnssec_validation = true, reverse_dns = false }
      app = { vpc_id = "vpc-0123456789abcdef1", reverse_dns = true }
      old = { vpc_id = "vpc-0123456789abcdef2" }
    }
  }

  assert {
    condition     = output.query_log_group_name == "/aws/vendedlogs/route53resolver/shop-dev-dns/query-logs" && length(aws_route53_resolver_endpoint.this) == 0
    error_message = "Logs must work without an endpoint."
  }

  assert {
    condition     = aws_route53_resolver_query_log_config_association.this["own/hub"].resolver_query_log_config_id == "rqlc-mock" && aws_route53_resolver_query_log_config_association.this["central/app"].resolver_query_log_config_id == "rqlc-0123456789abcdef"
    error_message = "Own and shared logs must have their VPCs."
  }

  assert {
    condition     = keys(aws_route53_resolver_dnssec_config.this) == ["hub"] && aws_route53_resolver_config.this["hub"].autodefined_reverse_flag == "DISABLE" && aws_route53_resolver_config.this["app"].autodefined_reverse_flag == "ENABLE" && length(aws_route53_resolver_config.this) == 2
    error_message = "Only settings that are given may be managed."
  }
}

run "query_logs_to_bucket" {
  command = apply

  variables {
    query_logs = { create = true, vpc_ids = { hub = "vpc-0123456789abcdef0" }, destination = { arn = "arn:aws:s3:::dns-logs/hub" } }
  }

  assert {
    condition     = length(module.query_log_group) == 0 && aws_route53_resolver_query_log_config.this[0].destination_arn == "arn:aws:s3:::dns-logs/hub"
    error_message = "A bucket needs no log group and no key."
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
    name = join("", [for index in range(50) : "a"])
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

run "endpoint_key_fails" {
  command = plan

  variables {
    endpoints = { A = { direction = "INBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoint_direction_fails" {
  command = plan

  variables {
    endpoints = { a = { direction = "BOTH", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoint_one_subnet_fails" {
  command = plan

  variables {
    endpoints = { a = { direction = "INBOUND", subnet_ids = ["subnet-0123456789abcdef0"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoint_same_subnet_fails" {
  command = plan

  variables {
    endpoints = { a = { direction = "INBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef0"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoint_subnet_id_fails" {
  command = plan

  variables {
    endpoints = { a = { direction = "INBOUND", subnet_ids = ["a", "b"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoint_no_security_group_fails" {
  command = plan

  variables {
    endpoints = { a = { direction = "INBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = [] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoint_ip_type_fails" {
  command = plan

  variables {
    endpoints = { a = { direction = "INBOUND", ip_type = "IPV5", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoint_fips_outbound_fails" {
  command = plan

  variables {
    endpoints = { a = { direction = "OUTBOUND", protocols = ["DoH-FIPS"], subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoint_both_https_fails" {
  command = plan

  variables {
    endpoints = { a = { direction = "INBOUND", protocols = ["DoH", "DoH-FIPS"], subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoint_delegation_https_fails" {
  command = plan

  variables {
    endpoints = { a = { direction = "INBOUND_DELEGATION", protocols = ["DoH"], subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoint_target_metrics_fails" {
  command = plan

  variables {
    endpoints = { a = { direction = "INBOUND", target_metrics = true, subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoint_fixed_ips_count_fails" {
  command = plan

  variables {
    endpoints = { a = { direction = "INBOUND", fixed_ips = [{ ip = "10.0.0.1" }], subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.endpoints]
}

run "endpoint_fixed_ips_value_fails" {
  command = plan

  variables {
    endpoints = { a = { direction = "INBOUND", fixed_ips = [{ ip = "x" }, { ip = "y" }], subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  expect_failures = [var.endpoints]
}

run "rule_key_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    rules     = { A = { domain_name = "a.example.com", endpoint = "out", targets = [{ ip = "192.168.0.2" }] } }
  }

  expect_failures = [var.rules]
}

run "rule_domain_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    rules     = { a = { domain_name = "a b", endpoint = "out", targets = [{ ip = "192.168.0.2" }] } }
  }

  expect_failures = [var.rules]
}

run "rule_type_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    rules     = { a = { domain_name = "a.example.com", type = "DELEGATE", endpoint = "out", targets = [{ ip = "192.168.0.2" }] } }
  }

  expect_failures = [var.rules]
}

run "rule_without_targets_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    rules     = { a = { domain_name = "a.example.com", endpoint = "out" } }
  }

  expect_failures = [var.rules]
}

run "rule_system_with_targets_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    rules     = { a = { domain_name = "a.example.com", type = "SYSTEM", targets = [{ ip = "192.168.0.2" }] } }
  }

  expect_failures = [var.rules]
}

run "rule_unknown_endpoint_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    rules     = { a = { domain_name = "a.example.com", endpoint = "x", targets = [{ ip = "192.168.0.2" }] } }
  }

  expect_failures = [var.rules]
}

run "rule_endpoint_id_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    rules     = { a = { domain_name = "a.example.com", endpoint_id = "x", targets = [{ ip = "192.168.0.2" }] } }
  }

  expect_failures = [var.rules]
}

run "rule_target_port_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    rules     = { a = { domain_name = "a.example.com", endpoint = "out", targets = [{ ip = "192.168.0.2", port = 0 }] } }
  }

  expect_failures = [var.rules]
}

run "rule_target_address_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    rules     = { a = { domain_name = "a.example.com", endpoint = "out", targets = [{ ip = "dns" }] } }
  }

  expect_failures = [var.rules]
}

run "rule_target_protocol_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    rules     = { a = { domain_name = "a.example.com", endpoint = "out", targets = [{ ip = "192.168.0.2", protocol = "DoH" }] } }
  }

  expect_failures = [var.rules]
}

run "rule_vpc_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    rules     = { a = { domain_name = "a.example.com", endpoint = "out", targets = [{ ip = "192.168.0.2" }], vpc_ids = { a = "x" } } }
  }

  expect_failures = [var.rules]
}

run "rule_vpc_label_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    rules     = { a = { domain_name = "a.example.com", endpoint = "out", targets = [{ ip = "192.168.0.2" }], vpc_ids = { A = "vpc-0123456789abcdef0" } } }
  }

  expect_failures = [var.rules]
}

run "shared_rule_key_fails" {
  command = plan

  variables {
    shared_rules = { A = { rule_id = "rslvr-rr-0123", vpc_ids = { a = "vpc-0123456789abcdef0" } } }
  }

  expect_failures = [var.shared_rules]
}

run "shared_rule_id_fails" {
  command = plan

  variables {
    shared_rules = { a = { rule_id = "x", vpc_ids = { a = "vpc-0123456789abcdef0" } } }
  }

  expect_failures = [var.shared_rules]
}

run "shared_rule_no_vpc_fails" {
  command = plan

  variables {
    shared_rules = { a = { rule_id = "rslvr-rr-0123", vpc_ids = {} } }
  }

  expect_failures = [var.shared_rules]
}

run "shared_rule_vpc_label_fails" {
  command = plan

  variables {
    shared_rules = { a = { rule_id = "rslvr-rr-0123", vpc_ids = { A = "vpc-0123456789abcdef0" } } }
  }

  expect_failures = [var.shared_rules]
}

run "vpc_settings_id_fails" {
  command = plan

  variables {
    vpc_settings = { a = { vpc_id = "x" } }
  }

  expect_failures = [var.vpc_settings]
}

run "vpc_settings_twice_fails" {
  command = plan

  variables {
    vpc_settings = { a = { vpc_id = "vpc-0123456789abcdef0" }, b = { vpc_id = "vpc-0123456789abcdef0" } }
  }

  expect_failures = [var.vpc_settings]
}

run "query_logs_vpc_fails" {
  command = plan

  variables {
    query_logs = { vpc_ids = { a = "x" } }
  }

  expect_failures = [var.query_logs]
}

run "query_logs_retention_fails" {
  command = plan

  variables {
    query_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.query_logs]
}

run "query_logs_destination_fails" {
  command = plan

  variables {
    query_logs = { destination = { arn = "x" } }
  }

  expect_failures = [var.query_logs]
}

run "shared_query_logs_id_fails" {
  command = plan

  variables {
    shared_query_logs = { a = { config_id = "x", vpc_ids = { a = "vpc-0123456789abcdef0" } } }
  }

  expect_failures = [var.shared_query_logs]
}

run "shared_query_logs_no_vpc_fails" {
  command = plan

  variables {
    shared_query_logs = { a = { config_id = "rqlc-0123", vpc_ids = {} } }
  }

  expect_failures = [var.shared_query_logs]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "kms_key_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    query_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    endpoints = { out = { direction = "OUTBOUND", subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], security_group_ids = ["sg-0123456789abcdef0"] } }
    alarms    = { thresholds = { out_capacity = 0 } }
  }

  expect_failures = [var.alarms]
}

run "disabled_key_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    query_logs  = { create = true, vpc_ids = { hub = "vpc-0123456789abcdef0" } }
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Disabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_aws_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    query_logs  = { create = true, vpc_ids = { hub = "vpc-0123456789abcdef0" } }
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_spec_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    query_logs  = { create = true, vpc_ids = { hub = "vpc-0123456789abcdef0" } }
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_usage_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    query_logs  = { create = true, vpc_ids = { hub = "vpc-0123456789abcdef0" } }
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "SIGN_VERIFY" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_another_account_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    query_logs  = { create = true, vpc_ids = { hub = "vpc-0123456789abcdef0" } }
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "444455556666", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_another_region_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    query_logs  = { create = true, vpc_ids = { hub = "vpc-0123456789abcdef0" } }
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this]
}
