mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d7ad3d5-8f4c-4a1e-9c7a-3e2f5b6c7d8e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "eu-west-1a"
      ipv6_cidr_block   = ""
    }
  }

  mock_resource "aws_networkfirewall_rule_group" {
    defaults = {
      arn = "arn:aws:network-firewall:eu-west-1:111122223333:stateful-rulegroup/mock"
    }
  }

  mock_resource "aws_networkfirewall_firewall_policy" {
    defaults = {
      arn = "arn:aws:network-firewall:eu-west-1:111122223333:firewall-policy/mock"
    }
  }

  mock_resource "aws_networkfirewall_firewall" {
    defaults = {
      arn = "arn:aws:network-firewall:eu-west-1:111122223333:firewall/mock"
      id  = "arn:aws:network-firewall:eu-west-1:111122223333:firewall/mock"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mock"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mock"
    }
  }
}

override_data {
  target = data.aws_subnet.this["b"]
  values = {
    vpc_id            = "vpc-0123456789abcdef0"
    availability_zone = "eu-west-1b"
    ipv6_cidr_block   = ""
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "egress"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d7ad3d5-8f4c-4a1e-9c7a-3e2f5b6c7d8e"
  firewall = {
    vpc_id = "vpc-0123456789abcdef0"
    subnet_mappings = {
      a = { subnet_id = "subnet-0123456789abcdef0" }
      b = { subnet_id = "subnet-0123456789abcdef1" }
    }
  }
}

# ---------------------------------------------------------------------------
# Positive cases
# ---------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = aws_networkfirewall_firewall.this.name == "shop-dev-egress"
    error_message = "Firewall name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_networkfirewall_firewall_policy.this.name == "shop-dev-egress-policy"
    error_message = "Policy name must be the rendered name with -policy."
  }

  assert {
    condition     = aws_networkfirewall_firewall.this.delete_protection && aws_networkfirewall_firewall.this.subnet_change_protection && !aws_networkfirewall_firewall.this.firewall_policy_change_protection
    error_message = "Delete and subnet change protection must default on; policy change protection off."
  }

  assert {
    condition     = length(aws_networkfirewall_firewall.this.subnet_mapping) == 2
    error_message = "Both subnet mappings must be on the firewall."
  }

  assert {
    condition = alltrue([
      one(aws_networkfirewall_firewall.this.encryption_configuration).type == "CUSTOMER_KMS",
      one(aws_networkfirewall_firewall.this.encryption_configuration).key_id == var.kms_key_arn,
      one(aws_networkfirewall_firewall_policy.this.encryption_configuration).type == "CUSTOMER_KMS",
      one(aws_networkfirewall_firewall_policy.this.encryption_configuration).key_id == var.kms_key_arn,
    ])
    error_message = "Firewall and policy must be encrypted with the caller's key."
  }

  assert {
    condition = alltrue([
      one(one(aws_networkfirewall_firewall_policy.this.firewall_policy).stateful_engine_options).rule_order == "STRICT_ORDER",
      toset(one(aws_networkfirewall_firewall_policy.this.firewall_policy).stateful_default_actions) == toset(["aws:drop_established", "aws:alert_established"]),
      toset(one(aws_networkfirewall_firewall_policy.this.firewall_policy).stateless_default_actions) == toset(["aws:forward_to_sfe"]),
      toset(one(aws_networkfirewall_firewall_policy.this.firewall_policy).stateless_fragment_default_actions) == toset(["aws:forward_to_sfe"]),
    ])
    error_message = "Policy defaults must be strict order, drop and alert established, forward to the stateful engine."
  }

  assert {
    condition     = length(aws_cloudwatch_log_group.this) == 2 && aws_cloudwatch_log_group.this["ALERT"].name == "/aws/network-firewall/shop-dev-egress/alert"
    error_message = "Logging must default to ALERT and FLOW log groups."
  }

  assert {
    condition     = alltrue([for lg in values(aws_cloudwatch_log_group.this) : lg.kms_key_id == var.kms_key_arn && lg.retention_in_days == 365])
    error_message = "Log groups must be encrypted with the caller's key and keep 365 days."
  }

  assert {
    condition     = length(aws_networkfirewall_logging_configuration.this) == 1
    error_message = "Logging configuration must be created by default."
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this) == 0
    error_message = "Alarms must be off by default."
  }

  assert {
    condition     = length(aws_networkfirewall_rule_group.this) == 0
    error_message = "No rule groups by default."
  }

  assert {
    condition     = aws_networkfirewall_firewall.this.tags["ManagedBy"] == "Terraform" && aws_networkfirewall_firewall.this.tags["Environment"] == "dev"
    error_message = "Mandatory tags must be present."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "kms_key_arn output must echo the caller's key."
  }
}

run "governance_tags_win" {
  command = plan

  variables {
    tags = {
      ManagedBy  = "someone"
      Name       = "override"
      CostCentre = "1234"
    }
  }

  assert {
    condition     = aws_networkfirewall_firewall.this.tags["ManagedBy"] == "Terraform" && aws_networkfirewall_firewall.this.tags["Name"] == "shop-dev-egress" && aws_networkfirewall_firewall.this.tags["CostCentre"] == "1234"
    error_message = "Caller tags must merge first and mandatory tags must win."
  }
}

run "rule_groups_all_sources" {
  command = apply

  variables {
    policy = {
      home_net_cidrs = ["10.0.0.0/8"]
      stateful_rule_group_references = {
        botnet = {
          arn      = "arn:aws:network-firewall:eu-west-1:aws-managed:stateful-rulegroup/ThreatSignaturesBotnetStrictOrder"
          priority = 1
        }
      }
    }
    rule_groups = {
      suricata = {
        type         = "STATEFUL"
        capacity     = 100
        priority     = 10
        rules_string = "pass tls $HOME_NET any -> $EXTERNAL_NET 443 (tls.sni; content:\"example.com\"; endswith; msg:\"allow\"; sid:1; rev:1;)"
        ip_sets      = { HOME_NET = ["10.0.0.0/8"] }
        port_sets    = { WEB_PORTS = ["443", "8443"] }
      }
      domains = {
        type     = "STATEFUL"
        capacity = 100
        priority = 20
        domain_list = {
          generated_rules_type = "ALLOWLIST"
          target_types         = ["TLS_SNI", "HTTP_HOST"]
          targets              = [".amazonaws.com", "example.com"]
        }
      }
      five-tuple = {
        type     = "STATEFUL"
        capacity = 10
        priority = 30
        stateful_rules = [
          {
            action           = "PASS"
            protocol         = "TCP"
            source           = "$HOME_NET"
            destination      = "192.0.2.0/24"
            destination_port = "443"
            sid              = 100
          },
          {
            action       = "DROP"
            protocol     = "IP"
            sid          = 101
            rule_options = { msg = ["\"drop everything else\""] }
          },
        ]
      }
      stateless = {
        type     = "STATELESS"
        capacity = 10
        priority = 5
        stateless_rules = [
          {
            priority          = 1
            action            = "aws:drop"
            protocols         = [6]
            sources           = ["198.51.100.0/24"]
            destination_ports = [{ from_port = 22, to_port = 22 }]
          },
        ]
      }
    }
  }

  assert {
    condition     = length(aws_networkfirewall_rule_group.this) == 4
    error_message = "All four rule groups must be created."
  }

  assert {
    condition     = startswith(aws_networkfirewall_rule_group.this["suricata"].name, "shop-dev-egress-suricata-") && length(aws_networkfirewall_rule_group.this["suricata"].name) == length("shop-dev-egress-suricata-") + 6
    error_message = "Rule group names must be <rendered>-<key>-<6-char hash>."
  }

  assert {
    condition     = alltrue([for g in values(aws_networkfirewall_rule_group.this) : one(g.encryption_configuration).key_id == var.kms_key_arn])
    error_message = "Every rule group must use the caller's key."
  }

  assert {
    condition     = one(one(aws_networkfirewall_rule_group.this["domains"].rule_group).stateful_rule_options).rule_order == "STRICT_ORDER"
    error_message = "Stateful rule groups must follow the policy rule order."
  }

  assert {
    condition     = length(one(aws_networkfirewall_rule_group.this["stateless"].rule_group).stateful_rule_options) == 0
    error_message = "Stateless rule groups take no stateful rule options."
  }

  assert {
    condition     = length(one(one(aws_networkfirewall_rule_group.this["five-tuple"].rule_group).rules_source).stateful_rule) == 2
    error_message = "Both 5-tuple rules must be rendered."
  }

  assert {
    condition     = length(one(aws_networkfirewall_firewall_policy.this.firewall_policy).stateful_rule_group_reference) == 4 && length(one(aws_networkfirewall_firewall_policy.this.firewall_policy).stateless_rule_group_reference) == 1
    error_message = "Policy must reference three module stateful groups, one managed group and one stateless group."
  }

  assert {
    condition     = length(one(aws_networkfirewall_firewall_policy.this.firewall_policy).policy_variables) == 1
    error_message = "HOME_NET must be set on the policy."
  }
}

run "default_action_order" {
  command = plan

  variables {
    policy = {
      stateful_rule_order      = "DEFAULT_ACTION_ORDER"
      stateful_default_actions = []
    }
    rule_groups = {
      deny = {
        type     = "STATEFUL"
        capacity = 10
        domain_list = {
          generated_rules_type = "DENYLIST"
          target_types         = ["TLS_SNI"]
          targets              = ["bad.example.com"]
        }
      }
    }
  }

  assert {
    condition     = one(aws_networkfirewall_firewall_policy.this.firewall_policy).stateful_default_actions == null
    error_message = "Default action order sets no stateful default actions."
  }

  assert {
    condition     = one(one(aws_networkfirewall_rule_group.this["deny"].rule_group).stateful_rule_options).rule_order == "DEFAULT_ACTION_ORDER"
    error_message = "Rule group must follow the policy rule order."
  }
}

run "logging_s3_and_firehose" {
  command = plan

  variables {
    logging = {
      destinations = {
        ALERT = { type = "KinesisDataFirehose", delivery_stream_name = "nfw-alerts" }
        FLOW  = { type = "S3", bucket_name = "shop-dev-nfw-logs", prefix = "flow" }
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_log_group.this) == 0
    error_message = "No log group for S3 or Firehose destinations."
  }

  assert {
    condition     = length(one(aws_networkfirewall_logging_configuration.this["this"].logging_configuration).log_destination_config) == 2
    error_message = "Both destinations must be configured."
  }
}

run "logging_off" {
  command = plan

  variables {
    logging = { create = false }
  }

  assert {
    condition     = length(aws_networkfirewall_logging_configuration.this) == 0 && length(aws_cloudwatch_log_group.this) == 0
    error_message = "logging.create = false must create no logging resources."
  }
}

run "alarms_on" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:ops"
      disabled      = ["stream_exception_policy_packets"]
      thresholds    = { invalid_dropped_packets = 500 }
    }
  }

  assert {
    condition     = toset(keys(aws_cloudwatch_metric_alarm.this)) == toset(["other_dropped_packets", "invalid_dropped_packets"])
    error_message = "Alarms must be created per key, skipping disabled keys."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["invalid_dropped_packets"].threshold == 500 && aws_cloudwatch_metric_alarm.this["other_dropped_packets"].threshold == 0
    error_message = "Threshold overrides must apply by key."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["other_dropped_packets"].alarm_name == "shop-dev-egress-other_dropped_packets" && toset(aws_cloudwatch_metric_alarm.this["other_dropped_packets"].alarm_actions) == toset(["arn:aws:sns:eu-west-1:111122223333:ops"])
    error_message = "Alarm name and actions are wrong."
  }

  assert {
    condition     = strcontains(one(aws_cloudwatch_metric_alarm.this["other_dropped_packets"].metric_query).expression, "FirewallName = 'shop-dev-egress'")
    error_message = "Alarm query must filter on the firewall name."
  }
}

run "endpoint_ids_output" {
  # Own state, so the firewall is created here and the computed overrides apply.
  state_key = "endpoint_ids"

  override_resource {
    target = aws_networkfirewall_firewall.this
    values = {
      arn = "arn:aws:network-firewall:eu-west-1:111122223333:firewall/shop-dev-egress"
      firewall_status = [{
        sync_states = [
          { availability_zone = "eu-west-1a", attachment = [{ endpoint_id = "vpce-0aaaaaaaaaaaaaaa1", subnet_id = "subnet-0123456789abcdef0" }] },
          { availability_zone = "eu-west-1b", attachment = [{ endpoint_id = "vpce-0bbbbbbbbbbbbbbb2", subnet_id = "subnet-0123456789abcdef1" }] },
        ]
        transit_gateway_attachment_sync_states = []
      }]
    }
  }

  variables {
    firewall = {
      vpc_id            = "vpc-0123456789abcdef0"
      delete_protection = false
      subnet_mappings = {
        a = { subnet_id = "subnet-0123456789abcdef0" }
        b = { subnet_id = "subnet-0123456789abcdef1" }
      }
    }
  }

  assert {
    condition     = output.endpoint_ids == { "eu-west-1a" = "vpce-0aaaaaaaaaaaaaaa1", "eu-west-1b" = "vpce-0bbbbbbbbbbbbbbb2" }
    error_message = "endpoint_ids must map each AZ to its firewall endpoint."
  }

  assert {
    condition     = output.policy_arn == "arn:aws:network-firewall:eu-west-1:111122223333:firewall-policy/mock"
    error_message = "policy_arn output must be the policy ARN."
  }
}

run "single_az_when_allowed" {
  command = plan

  variables {
    ha = { min_availability_zones = 1 }
    firewall = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_mappings = { a = { subnet_id = "subnet-0123456789abcdef0" } }
    }
  }

  assert {
    condition     = length(aws_networkfirewall_firewall.this.subnet_mapping) == 1
    error_message = "A single subnet is accepted when ha.min_availability_zones = 1."
  }
}

# ---------------------------------------------------------------------------
# Inline key check and contract postconditions
# ---------------------------------------------------------------------------

run "kms_key_aws_managed_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d7ad3d5-8f4c-4a1e-9c7a-3e2f5b6c7d8e"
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

run "kms_key_other_account_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:444455556666:key/0d7ad3d5-8f4c-4a1e-9c7a-3e2f5b6c7d8e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_key_asymmetric_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d7ad3d5-8f4c-4a1e-9c7a-3e2f5b6c7d8e"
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

run "kms_key_disabled_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d7ad3d5-8f4c-4a1e-9c7a-3e2f5b6c7d8e"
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

run "kms_key_wrong_usage_rejected" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d7ad3d5-8f4c-4a1e-9c7a-3e2f5b6c7d8e"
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

run "subnet_outside_vpc_rejected" {
  command = plan

  override_data {
    target = data.aws_subnet.this["b"]
    values = {
      vpc_id            = "vpc-0fedcba9876543210"
      availability_zone = "eu-west-1b"
      ipv6_cidr_block   = ""
    }
  }

  expect_failures = [data.aws_subnet.this["b"]]
}

run "dualstack_on_ipv4_subnet_rejected" {
  command = plan

  variables {
    firewall = {
      vpc_id = "vpc-0123456789abcdef0"
      subnet_mappings = {
        a = { subnet_id = "subnet-0123456789abcdef0", ip_address_type = "DUALSTACK" }
        b = { subnet_id = "subnet-0123456789abcdef1" }
      }
    }
  }

  expect_failures = [data.aws_subnet.this["a"]]
}

run "two_subnets_in_one_az_rejected" {
  command = plan

  override_data {
    target = data.aws_subnet.this["b"]
    values = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "eu-west-1a"
      ipv6_cidr_block   = ""
    }
  }

  expect_failures = [aws_networkfirewall_firewall.this]
}

# ---------------------------------------------------------------------------
# Identity, key and tag validations
# ---------------------------------------------------------------------------

run "invalid_application" {
  command = plan
  variables {
    application = "Shop_App"
  }
  expect_failures = [var.application]
}

run "invalid_environment" {
  command = plan
  variables {
    environment = "production"
  }
  expect_failures = [var.environment]
}

run "invalid_name" {
  command = plan
  variables {
    name = "-egress"
  }
  expect_failures = [var.name]
}

run "invalid_kms_key_alias" {
  command = plan
  variables {
    kms_key_arn = "alias/aws/network-firewall"
  }
  expect_failures = [var.kms_key_arn]
}

run "too_many_tags" {
  command = plan
  variables {
    tags = { for i in range(43) : "Tag${i}" => "v" }
  }
  expect_failures = [var.tags]
}

run "invalid_tag_key" {
  command = plan
  variables {
    tags = { "aws:reserved" = "x" }
  }
  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------
# firewall and ha validations
# ---------------------------------------------------------------------------

run "invalid_vpc_id" {
  command = plan
  variables {
    firewall = {
      vpc_id          = "vpc-123"
      subnet_mappings = { a = { subnet_id = "subnet-0123456789abcdef0" }, b = { subnet_id = "subnet-0123456789abcdef1" } }
    }
  }
  expect_failures = [var.firewall]
}

run "empty_subnet_mappings" {
  command = plan
  variables {
    ha = { min_availability_zones = 1 }
    firewall = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_mappings = {}
    }
  }
  expect_failures = [var.firewall]
}

run "invalid_subnet_id" {
  command = plan
  variables {
    firewall = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_mappings = { a = { subnet_id = "subnet-xyz" }, b = { subnet_id = "subnet-0123456789abcdef1" } }
    }
  }
  expect_failures = [var.firewall]
}

run "duplicate_subnet_id" {
  command = plan
  variables {
    firewall = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_mappings = { a = { subnet_id = "subnet-0123456789abcdef0" }, b = { subnet_id = "subnet-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.firewall]
}

run "invalid_ip_address_type" {
  command = plan
  variables {
    firewall = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_mappings = { a = { subnet_id = "subnet-0123456789abcdef0", ip_address_type = "IPV6" }, b = { subnet_id = "subnet-0123456789abcdef1" } }
    }
  }
  expect_failures = [var.firewall]
}

run "invalid_analysis_type" {
  command = plan
  variables {
    firewall = {
      vpc_id                 = "vpc-0123456789abcdef0"
      subnet_mappings        = { a = { subnet_id = "subnet-0123456789abcdef0" }, b = { subnet_id = "subnet-0123456789abcdef1" } }
      enabled_analysis_types = ["DNS"]
    }
  }
  expect_failures = [var.firewall]
}

run "firewall_description_too_long" {
  command = plan
  variables {
    firewall = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_mappings = { a = { subnet_id = "subnet-0123456789abcdef0" }, b = { subnet_id = "subnet-0123456789abcdef1" } }
      description     = join("", [for i in range(513) : "x"])
    }
  }
  expect_failures = [var.firewall]
}

run "ha_invalid_minimum" {
  command = plan
  variables {
    ha = { min_availability_zones = 0 }
  }
  expect_failures = [var.ha]
}

run "ha_too_few_subnets" {
  command = plan
  variables {
    firewall = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_mappings = { a = { subnet_id = "subnet-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.ha]
}

# ---------------------------------------------------------------------------
# policy validations
# ---------------------------------------------------------------------------

run "invalid_stateless_default_action" {
  command = plan
  variables {
    policy = { stateless_default_action = "aws:alert" }
  }
  expect_failures = [var.policy]
}

run "invalid_rule_order" {
  command = plan
  variables {
    policy = { stateful_rule_order = "FIRST_MATCH" }
  }
  expect_failures = [var.policy]
}

run "invalid_stateful_default_action" {
  command = plan
  variables {
    policy = { stateful_default_actions = ["aws:pass"] }
  }
  expect_failures = [var.policy]
}

run "stateful_default_actions_need_strict_order" {
  command = plan
  variables {
    policy = { stateful_rule_order = "DEFAULT_ACTION_ORDER" }
  }
  expect_failures = [var.policy]
}

run "two_drop_default_actions" {
  command = plan
  variables {
    policy = { stateful_default_actions = ["aws:drop_strict", "aws:drop_established"] }
  }
  expect_failures = [var.policy]
}

run "mixed_established_and_app_layer" {
  command = plan
  variables {
    policy = { stateful_default_actions = ["aws:drop_established", "aws:alert_established_app_layer"] }
  }
  expect_failures = [var.policy]
}

run "invalid_stream_exception_policy" {
  command = plan
  variables {
    policy = { stream_exception_policy = "ALLOW" }
  }
  expect_failures = [var.policy]
}

run "invalid_tcp_idle_timeout" {
  command = plan
  variables {
    policy = { tcp_idle_timeout_seconds = 30 }
  }
  expect_failures = [var.policy]
}

run "invalid_home_net" {
  command = plan
  variables {
    policy = { home_net_cidrs = ["10.0.0.0/33"] }
  }
  expect_failures = [var.policy]
}

run "invalid_tls_inspection_arn" {
  command = plan
  variables {
    policy = { tls_inspection_configuration_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/abc" }
  }
  expect_failures = [var.policy]
}

run "invalid_stateful_reference_arn" {
  command = plan
  variables {
    policy = {
      stateful_rule_group_references = {
        wrong = { arn = "arn:aws:network-firewall:eu-west-1:111122223333:stateless-rulegroup/x", priority = 1 }
      }
    }
  }
  expect_failures = [var.policy]
}

run "invalid_stateless_reference_arn" {
  command = plan
  variables {
    policy = {
      stateless_rule_group_references = {
        wrong = { arn = "arn:aws:network-firewall:eu-west-1:111122223333:stateful-rulegroup/x", priority = 1 }
      }
    }
  }
  expect_failures = [var.policy]
}

run "invalid_override_action" {
  command = plan
  variables {
    policy = {
      stateful_rule_group_references = {
        managed = { arn = "arn:aws:network-firewall:eu-west-1:aws-managed:stateful-rulegroup/MalwareDomainsStrictOrder", priority = 1, override_action = "ALERT_TO_DROP" }
      }
    }
  }
  expect_failures = [var.policy]
}

run "strict_order_reference_without_priority" {
  command = plan
  variables {
    policy = {
      stateful_rule_group_references = {
        managed = { arn = "arn:aws:network-firewall:eu-west-1:aws-managed:stateful-rulegroup/MalwareDomainsStrictOrder" }
      }
    }
  }
  expect_failures = [var.policy]
}

run "invalid_stateless_reference_priority" {
  command = plan
  variables {
    policy = {
      stateless_rule_group_references = {
        shared = { arn = "arn:aws:network-firewall:eu-west-1:111122223333:stateless-rulegroup/shared", priority = 0 }
      }
    }
  }
  expect_failures = [var.policy]
}

run "policy_description_too_long" {
  command = plan
  variables {
    policy = { description = join("", [for i in range(513) : "x"]) }
  }
  expect_failures = [var.policy]
}

# ---------------------------------------------------------------------------
# rule_groups validations
# ---------------------------------------------------------------------------

run "invalid_rule_group_key" {
  command = plan
  variables {
    rule_groups = {
      "Bad_Key" = { type = "STATEFUL", capacity = 10, priority = 1, rules_string = "pass ip any any -> any any (sid:1;)" }
    }
  }
  expect_failures = [var.rule_groups]
}

run "invalid_rule_group_type" {
  command = plan
  variables {
    rule_groups = {
      x = { type = "STATELESSS", capacity = 10, priority = 1, rules_string = "pass ip any any -> any any (sid:1;)" }
    }
  }
  expect_failures = [var.rule_groups]
}

run "capacity_out_of_bounds" {
  command = plan
  variables {
    rule_groups = {
      x = { type = "STATEFUL", capacity = 30001, priority = 1, rules_string = "pass ip any any -> any any (sid:1;)" }
    }
  }
  expect_failures = [var.rule_groups]
}

run "two_rules_sources" {
  command = plan
  variables {
    rule_groups = {
      x = {
        type         = "STATEFUL"
        capacity     = 10
        priority     = 1
        rules_string = "pass ip any any -> any any (sid:1;)"
        domain_list  = { generated_rules_type = "DENYLIST", target_types = ["TLS_SNI"], targets = ["bad.example.com"] }
      }
    }
  }
  expect_failures = [var.rule_groups]
}

run "rule_variables_on_stateless" {
  command = plan
  variables {
    rule_groups = {
      x = {
        type            = "STATELESS"
        capacity        = 10
        priority        = 1
        stateless_rules = [{ priority = 1, action = "aws:pass" }]
        ip_sets         = { HOME_NET = ["10.0.0.0/8"] }
      }
    }
  }
  expect_failures = [var.rule_groups]
}

run "invalid_rule_variable_name" {
  command = plan
  variables {
    rule_groups = {
      x = { type = "STATEFUL", capacity = 10, priority = 1, rules_string = "pass ip any any -> any any (sid:1;)", ip_sets = { "1NET" = ["10.0.0.0/8"] } }
    }
  }
  expect_failures = [var.rule_groups]
}

run "invalid_ip_set_cidr" {
  command = plan
  variables {
    rule_groups = {
      x = { type = "STATEFUL", capacity = 10, priority = 1, rules_string = "pass ip any any -> any any (sid:1;)", ip_sets = { HOME_NET = ["10.0.0.300/8"] } }
    }
  }
  expect_failures = [var.rule_groups]
}

run "invalid_port_set" {
  command = plan
  variables {
    rule_groups = {
      x = { type = "STATEFUL", capacity = 10, priority = 1, rules_string = "pass ip any any -> any any (sid:1;)", port_sets = { WEB = ["70000"] } }
    }
  }
  expect_failures = [var.rule_groups]
}

run "rule_line_too_long" {
  command = plan
  variables {
    rule_groups = {
      x = { type = "STATEFUL", capacity = 10, priority = 1, rules_string = format("%08193d", 1) }
    }
  }
  expect_failures = [var.rule_groups]
}

run "invalid_domain_list" {
  command = plan
  variables {
    rule_groups = {
      x = {
        type        = "STATEFUL"
        capacity    = 10
        priority    = 1
        domain_list = { generated_rules_type = "BLOCK", target_types = ["TLS_SNI"], targets = ["bad.example.com"] }
      }
    }
  }
  expect_failures = [var.rule_groups]
}

run "invalid_stateful_rule_protocol" {
  command = plan
  variables {
    rule_groups = {
      x = {
        type           = "STATEFUL"
        capacity       = 10
        priority       = 1
        stateful_rules = [{ action = "DROP", protocol = "SCTP", sid = 1 }]
      }
    }
  }
  expect_failures = [var.rule_groups]
}

run "invalid_stateful_rule_address" {
  command = plan
  variables {
    rule_groups = {
      x = {
        type           = "STATEFUL"
        capacity       = 10
        priority       = 1
        stateful_rules = [{ action = "DROP", protocol = "TCP", source = "10.0.0.0/40", sid = 1 }]
      }
    }
  }
  expect_failures = [var.rule_groups]
}

run "invalid_stateful_rule_port" {
  command = plan
  variables {
    rule_groups = {
      x = {
        type           = "STATEFUL"
        capacity       = 10
        priority       = 1
        stateful_rules = [{ action = "DROP", protocol = "TCP", destination_port = "https", sid = 1 }]
      }
    }
  }
  expect_failures = [var.rule_groups]
}

run "duplicate_sid" {
  command = plan
  variables {
    rule_groups = {
      x = {
        type     = "STATEFUL"
        capacity = 10
        priority = 1
        stateful_rules = [
          { action = "DROP", protocol = "TCP", sid = 1 },
          { action = "PASS", protocol = "UDP", sid = 1 },
        ]
      }
    }
  }
  expect_failures = [var.rule_groups]
}

run "invalid_stateless_rule_action" {
  command = plan
  variables {
    rule_groups = {
      x = {
        type            = "STATELESS"
        capacity        = 10
        priority        = 1
        stateless_rules = [{ priority = 1, action = "aws:alert" }]
      }
    }
  }
  expect_failures = [var.rule_groups]
}

run "invalid_stateless_match_attributes" {
  command = plan
  variables {
    rule_groups = {
      x = {
        type            = "STATELESS"
        capacity        = 10
        priority        = 1
        stateless_rules = [{ priority = 1, action = "aws:drop", destination_ports = [{ from_port = 443, to_port = 80 }] }]
      }
    }
  }
  expect_failures = [var.rule_groups]
}

run "capacity_below_rules" {
  command = plan
  variables {
    rule_groups = {
      x = {
        type     = "STATELESS"
        capacity = 5
        priority = 1
        stateless_rules = [{
          priority  = 1
          action    = "aws:drop"
          protocols = [6, 17]
          sources   = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"]
        }]
      }
    }
  }
  expect_failures = [var.rule_groups]
}

run "missing_rule_group_priority" {
  command = plan
  variables {
    rule_groups = {
      x = { type = "STATEFUL", capacity = 10, rules_string = "pass ip any any -> any any (sid:1;)" }
    }
  }
  expect_failures = [var.rule_groups]
}

run "duplicate_stateless_priority" {
  command = plan
  variables {
    policy = {
      stateless_rule_group_references = {
        shared = { arn = "arn:aws:network-firewall:eu-west-1:111122223333:stateless-rulegroup/shared", priority = 1 }
      }
    }
    rule_groups = {
      x = { type = "STATELESS", capacity = 10, priority = 1, stateless_rules = [{ priority = 1, action = "aws:pass" }] }
    }
  }
  expect_failures = [var.rule_groups]
}

run "duplicate_stateful_priority" {
  command = plan
  variables {
    rule_groups = {
      x = { type = "STATEFUL", capacity = 10, priority = 1, rules_string = "pass ip any any -> any any (sid:1;)" }
      y = { type = "STATEFUL", capacity = 10, priority = 1, rules_string = "drop ip any any -> any any (sid:2;)" }
    }
  }
  expect_failures = [var.rule_groups]
}

run "too_many_rule_groups" {
  command = plan
  variables {
    rule_groups = { for i in range(21) : "g${i}" => { type = "STATEFUL", capacity = 10, priority = i + 1, rules_string = "pass ip any any -> any any (sid:1;)" } }
  }
  expect_failures = [var.rule_groups]
}

run "total_capacity_too_high" {
  command = plan
  variables {
    rule_groups = {
      x = { type = "STATEFUL", capacity = 20000, priority = 1, rules_string = "pass ip any any -> any any (sid:1;)" }
      y = { type = "STATEFUL", capacity = 20000, priority = 2, rules_string = "drop ip any any -> any any (sid:2;)" }
    }
  }
  expect_failures = [var.rule_groups]
}

run "rule_group_description_too_long" {
  command = plan
  variables {
    rule_groups = {
      x = { type = "STATEFUL", capacity = 10, priority = 1, rules_string = "pass ip any any -> any any (sid:1;)", description = join("", [for i in range(513) : "x"]) }
    }
  }
  expect_failures = [var.rule_groups]
}

# ---------------------------------------------------------------------------
# logging validations
# ---------------------------------------------------------------------------

run "invalid_log_type" {
  command = plan
  variables {
    logging = { destinations = { DNS = {} } }
  }
  expect_failures = [var.logging]
}

run "logging_on_without_destinations" {
  command = plan
  variables {
    logging = { destinations = {} }
  }
  expect_failures = [var.logging]
}

run "invalid_log_destination_type" {
  command = plan
  variables {
    logging = { destinations = { FLOW = { type = "Kinesis" } } }
  }
  expect_failures = [var.logging]
}

run "s3_destination_without_bucket" {
  command = plan
  variables {
    logging = { destinations = { FLOW = { type = "S3" } } }
  }
  expect_failures = [var.logging]
}

run "invalid_bucket_prefix" {
  command = plan
  variables {
    logging = { destinations = { FLOW = { type = "S3", bucket_name = "shop-dev-nfw-logs", prefix = "/flow" } } }
  }
  expect_failures = [var.logging]
}

run "invalid_delivery_stream_name" {
  command = plan
  variables {
    logging = { destinations = { ALERT = { type = "KinesisDataFirehose", delivery_stream_name = "bad name" } } }
  }
  expect_failures = [var.logging]
}

run "invalid_log_retention" {
  command = plan
  variables {
    logging = { retention_in_days = 10 }
  }
  expect_failures = [var.logging]
}

# ---------------------------------------------------------------------------
# alarms validations
# ---------------------------------------------------------------------------

run "unknown_disabled_alarm_key" {
  command = plan
  variables {
    alarms = { create = true, disabled = ["dropped_packets"] }
  }
  expect_failures = [var.alarms]
}

run "unknown_threshold_alarm_key" {
  command = plan
  variables {
    alarms = { create = true, thresholds = { dropped_packets = 1 } }
  }
  expect_failures = [var.alarms]
}

run "negative_alarm_threshold" {
  command = plan
  variables {
    alarms = { create = true, thresholds = { other_dropped_packets = -1 } }
  }
  expect_failures = [var.alarms]
}

run "invalid_sns_topic_arn" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sqs:eu-west-1:111122223333:queue" }
  }
  expect_failures = [var.alarms]
}
