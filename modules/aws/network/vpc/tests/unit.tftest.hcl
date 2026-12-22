mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_availability_zones" {
    defaults = {
      names    = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d", "us-east-1e", "us-east-1f"]
      zone_ids = ["use1-az1", "use1-az2", "use1-az3", "use1-az4", "use1-az5", "use1-az6"]
    }
  }

  mock_data "aws_vpc_endpoint_service" {
    defaults = {
      service_name                  = "com.amazonaws.us-east-1.mock"
      availability_zones            = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d", "us-east-1e", "us-east-1f"]
      private_dns_name              = "mock.us-east-1.amazonaws.com"
      private_dns_names             = ["mock.us-east-1.amazonaws.com"]
      vpc_endpoint_policy_supported = true
    }
  }

  mock_resource "aws_vpc" {
    defaults = {
      id                        = "vpc-0123456789abcdef0"
      arn                       = "arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"
      default_security_group_id = "sg-0123456789abcdef0"
      default_network_acl_id    = "acl-0123456789abcdef0"
      default_route_table_id    = "rtb-0123456789abcdef0"
      main_route_table_id       = "rtb-0123456789abcdef0"
    }
  }

  mock_resource "aws_nat_gateway" {
    defaults = {
      id                           = "nat-0123456789abcdef0"
      public_ip                    = "203.0.113.10"
      regional_nat_gateway_address = []
    }
  }

  mock_resource "aws_eip" {
    defaults = {
      id            = "eipalloc-0123456789abcdef0"
      allocation_id = "eipalloc-0123456789abcdef0"
      public_ip     = "203.0.113.20"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/orders-dev-core-flow-logs"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/vpc/orders-dev-core/flow-logs"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-core-mock"
    }
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "core"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  cidr_block  = "10.0.0.0/16"
  subnets = {
    public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] }
    private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    intra   = { cidrs = ["10.0.64.0/24", "10.0.65.0/24", "10.0.66.0/24"] }
  }
}

# ---------------------------------------------------------------------------------------------
# Defaults
# ---------------------------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = length(aws_subnet.this) == 9 && length(aws_route_table.this) == 5 && length(aws_route_table_association.this) == 9
    error_message = "Three tiers over three AZs give 9 subnets, 5 route tables (public, 3 private, intra) and 9 associations."
  }

  assert {
    condition     = length(aws_internet_gateway.this) == 1 && length(aws_route.internet) == 1
    error_message = "A public tier creates one internet gateway and a public default route."
  }

  assert {
    condition     = keys(aws_nat_gateway.this) == ["regional"] && aws_nat_gateway.this["regional"].availability_mode == "regional" && length(aws_nat_gateway.this["regional"].availability_zone_address) == 0 && length(aws_eip.nat) == 0
    error_message = "The default NAT is one regional NAT gateway in auto mode with no module EIPs."
  }

  assert {
    condition     = length(aws_route.nat) == 3 && alltrue([for route in aws_route.nat : route.destination_cidr_block == "0.0.0.0/0"])
    error_message = "Each private route table gets a 0.0.0.0/0 route to the NAT gateway."
  }

  assert {
    condition     = length(aws_default_security_group.this.ingress) == 0 && length(aws_default_security_group.this.egress) == 0
    error_message = "The default security group is adopted with no rules."
  }

  assert {
    condition     = length(aws_default_route_table.this.route) == 0
    error_message = "The main route table is adopted with no routes."
  }

  assert {
    condition     = length(aws_default_network_acl.this.ingress) == 0 && length(aws_default_network_acl.this.egress) == 0
    error_message = "The default network ACL is adopted with no rules (deny all)."
  }

  assert {
    condition     = length(aws_flow_log.this) == 1 && aws_flow_log.this[0].traffic_type == "ALL" && aws_flow_log.this[0].max_aggregation_interval == 600 && aws_flow_log.this[0].log_destination_type == "cloud-watch-logs"
    error_message = "Flow logs are on by default with ALL traffic and a 600 second aggregation interval."
  }

  assert {
    condition     = module.flow_log_group[0].name == "/aws/vpc/orders-dev-core/flow-logs" && module.flow_log_group[0].kms_key_arn == var.kms_key_arn
    error_message = "The flow log group is /aws/vpc/<rendered_name>/flow-logs, encrypted with kms_key_arn."
  }

  assert {
    condition     = module.flow_log_role[0].name == "orders-dev-core-flow-logs"
    error_message = "The flow log role is named <rendered_name>-flow-logs."
  }

  # The role module does not export its trust policy, so the test checks the trust inputs this
  # module passes it; security/iam/role tests render them as StringEquals aws:SourceAccount and
  # ArnLike aws:SourceArn.
  assert {
    condition     = local.flow_log_trusted_services == ["vpc-flow-logs.amazonaws.com"] && keys(local.flow_log_trust_conditions) == ["vpc-flow-logs.amazonaws.com"]
    error_message = "The flow log role trusts vpc-flow-logs.amazonaws.com only, and that principal carries trust conditions."
  }

  assert {
    condition     = local.flow_log_trust_conditions["vpc-flow-logs.amazonaws.com"].source_accounts == ["111122223333"]
    error_message = "The flow log role trust has the aws:SourceAccount condition set to the caller's account."
  }

  assert {
    condition     = local.flow_log_trust_conditions["vpc-flow-logs.amazonaws.com"].source_arns == ["arn:aws:ec2:us-east-1:111122223333:vpc-flow-log/*"]
    error_message = "The flow log role trust has the aws:SourceArn condition scoped to this account's flow logs in this Region."
  }

  assert {
    condition     = length(aws_vpc_dhcp_options.this) == 0 && length(aws_vpc_endpoint.gateway) == 0 && length(aws_vpc_endpoint.interface) == 0 && length(aws_security_group.endpoints) == 0 && length(aws_vpc_encryption_control.this) == 0
    error_message = "DHCP options, endpoints and encryption controls are off by default."
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "Alarms are off by default."
  }

  assert {
    condition     = aws_vpc.this.enable_dns_support && aws_vpc.this.enable_dns_hostnames && aws_vpc.this.enable_network_address_usage_metrics
    error_message = "DNS support, DNS hostnames and NAU metrics are on."
  }

  assert {
    condition     = alltrue([for subnet in aws_subnet.this : subnet.map_public_ip_on_launch == false])
    error_message = "No subnet maps public IPs on launch."
  }

  assert {
    condition     = output.availability_zone_names == tolist(["us-east-1a", "us-east-1b", "us-east-1c"])
    error_message = "The first three sorted AZs are used."
  }

  assert {
    condition     = aws_subnet.this["private-1"].availability_zone == "us-east-1b" && aws_subnet.this["private-1"].cidr_block == "10.0.32.0/20"
    error_message = "Subnets are keyed <tier>-<az_index> and take the CIDR at that index."
  }

  assert {
    condition     = length(aws_network_acl.this) == 3 && length(aws_network_acl_association.this) == 9 && length(aws_network_acl_rule.default) == 10 && length(aws_network_acl_rule.custom) == 0
    error_message = "One ACL per tier, every subnet associated, 10 default rules (4 public, 4 private, 2 intra)."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "kms_key_arn echoes the caller's key."
  }
}

run "outputs_shape" {
  command = apply

  assert {
    condition     = keys(output.subnet_ids) == ["intra", "private", "public"] && length(output.subnet_ids["private"]) == 3
    error_message = "subnet_ids has all three tier keys and one ID per AZ."
  }

  assert {
    condition     = length(output.route_table_ids["private"]) == 3 && length(output.route_table_ids["public"]) == 1 && length(output.route_table_ids["intra"]) == 1
    error_message = "route_table_ids has one private table per AZ and one each for public and intra."
  }

  assert {
    condition     = output.id == "vpc-0123456789abcdef0" && output.name == "orders-dev-core" && output.cidr_block == "10.0.0.0/16"
    error_message = "id, name and cidr_block are exported."
  }

  assert {
    condition     = output.internet_gateway_id != null && keys(output.nat_gateway_ids) == ["regional"]
    error_message = "The internet gateway and regional NAT gateway IDs are exported."
  }

  assert {
    condition     = output.endpoint_security_group_id == null && output.dhcp_options_id == null && output.vpc_endpoint_ids == {}
    error_message = "Unused optional outputs are null or empty."
  }

  assert {
    condition     = output.flow_log_id != null && output.flow_log_group_arn != null && output.role_arn == "arn:aws:iam::111122223333:role/orders-dev-core-flow-logs"
    error_message = "Flow log outputs are set when logging is on."
  }
}

# ---------------------------------------------------------------------------------------------
# Naming and tags
# ---------------------------------------------------------------------------------------------

run "governance_tags_win" {
  command = plan

  variables {
    tags = {
      Name      = "caller-name"
      ManagedBy = "someone"
      Team      = "payments"
    }
    subnets = {
      public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"], tags = { "kubernetes.io/role/elb" = "1" } }
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    }
  }

  assert {
    condition     = aws_vpc.this.tags["Name"] == "orders-dev-core" && aws_vpc.this.tags["ManagedBy"] == "Terraform" && aws_vpc.this.tags["Team"] == "payments" && aws_vpc.this.tags["Application"] == "orders" && aws_vpc.this.tags["Environment"] == "dev"
    error_message = "Governance tags win over caller tags; caller tags are kept."
  }

  assert {
    condition     = aws_subnet.this["public-0"].tags["Name"] == "orders-dev-core-public-us-east-1a" && aws_subnet.this["public-0"].tags["kubernetes.io/role/elb"] == "1" && !contains(keys(aws_subnet.this["private-0"].tags), "kubernetes.io/role/elb")
    error_message = "Subnets are named <rendered>-<tier>-<az> and carry their tier tags only."
  }

  assert {
    condition     = aws_route_table.this["private-2"].tags["Name"] == "orders-dev-core-private-us-east-1c" && aws_network_acl.this["public"].tags["Name"] == "orders-dev-core-public" && aws_default_security_group.this.tags["Name"] == "orders-dev-core-default"
    error_message = "Sub-resources override only Name."
  }
}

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

run "application_sg_prefix_fails" {
  command = plan
  variables {
    application = "sg-orders"
  }
  expect_failures = [var.application]
}

run "name_invalid_fails" {
  command = plan
  variables {
    name = "core/net"
  }
  expect_failures = [var.name]
}

run "rendered_name_too_long_fails" {
  command = plan
  variables {
    name = format("%0200d", 0)
  }
  expect_failures = [var.name]
}

# V10: 42 caller keys plus the 4 governance tags fill the 46-key cap.
run "tags_42_pass" {
  command = plan
  variables {
    tags = { for index in range(42) : "key${index}" => "value" }
  }
  assert {
    condition     = length(aws_vpc.this.tags) == 46
    error_message = "42 caller tags plus the 4 governance tags fit the 46-tag cap."
  }
}

# V10: 43 distinct caller keys plus the 4 governance tags are 47 keys. Every key and value is
# valid, so only the cap fails.
run "tags_too_many_fails" {
  command = plan
  variables {
    tags = { for index in range(43) : "key${index}" => "value" }
  }
  expect_failures = [var.tags]
}

# V10
run "tags_aws_prefix_fails" {
  command = plan
  variables {
    tags = { "aws:owner" = "x" }
  }
  expect_failures = [var.tags]
}

# V10: 36 caller keys, 6 tier keys and the 4 governance tags fill the 46-key cap on a subnet.
run "tier_tags_46_pass" {
  command = plan
  variables {
    tags = { for index in range(36) : "key${index}" => "value" }
    subnets = {
      public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"], tags = { for index in range(6) : "tier${index}" => "value" } }
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    }
  }
  assert {
    condition     = length(aws_subnet.this["public-0"].tags) == 46
    error_message = "Caller, tier and governance tags together fit the 46-tag cap."
  }
}

# V10: 36 caller keys (valid on their own), 7 tier keys and the 4 governance tags are 47 keys, so
# only the tier cap fails.
run "tier_tags_too_many_fails" {
  command = plan
  variables {
    tags = { for index in range(36) : "key${index}" => "value" }
    subnets = {
      public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"], tags = { for index in range(7) : "tier${index}" => "value" } }
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    }
  }
  expect_failures = [var.subnets]
}

# V10
run "tier_tags_aws_prefix_fails" {
  command = plan
  variables {
    subnets = {
      public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"], tags = { "AWS:role" = "x" } }
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    }
  }
  expect_failures = [var.subnets]
}

# ---------------------------------------------------------------------------------------------
# KMS
# ---------------------------------------------------------------------------------------------

# kms_key_arn = null is rejected by nullable = false before any validation runs ("required
# variable may not be set to null"). Terraform reports that as a hard error, not a checkable
# failure, so expect_failures cannot catch it and a null run would abort this file. The empty
# string is the checkable form of a missing key.
run "kms_empty_fails" {
  command = plan
  variables {
    kms_key_arn = ""
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_alias_fails" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/vpc"
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_key_id_not_arn_fails" {
  command = plan
  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
  expect_failures = [var.kms_key_arn]
}

run "kms_disabled_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_aws_managed_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_rsa_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_wrong_usage_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_account_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

run "kms_other_region_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_partition_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-us-gov:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "kms_checked_when_logging_off" {
  command = plan
  variables {
    logging = { create = false }
  }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "PendingDeletion"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

# ---------------------------------------------------------------------------------------------
# CIDR (V1, V2, V3, V8, V9)
# ---------------------------------------------------------------------------------------------

# V1
run "cidr_invalid_fails" {
  command = plan
  variables {
    cidr_block = "10.0.0.0/33"
  }
  expect_failures = [var.cidr_block]
}

# V1
run "cidr_not_network_form_fails" {
  command = plan
  variables {
    cidr_block = "10.0.1.0/16"
  }
  expect_failures = [var.cidr_block]
}

# V1
run "cidr_prefix_too_short_fails" {
  command = plan
  variables {
    cidr_block = "10.0.0.0/15"
  }
  expect_failures = [var.cidr_block]
}

# V1
run "cidr_prefix_too_long_fails" {
  command = plan
  variables {
    cidr_block = "10.0.0.0/29"
  }
  expect_failures = [var.cidr_block]
}

# V1
run "cidr_ipv6_fails" {
  command = plan
  variables {
    cidr_block = "2001:db8::/56"
  }
  expect_failures = [var.cidr_block]
}

# V2
run "cidr_loopback_fails" {
  command = plan
  variables {
    cidr_block = "127.0.0.0/16"
    subnets = {
      private = { cidrs = ["127.0.0.0/24", "127.0.1.0/24", "127.0.2.0/24"] }
    }
  }
  expect_failures = [var.cidr_block]
}

# V2
run "cidr_link_local_fails" {
  command = plan
  variables {
    cidr_block = "169.254.0.0/16"
    subnets = {
      private = { cidrs = ["169.254.0.0/24", "169.254.1.0/24", "169.254.2.0/24"] }
    }
  }
  expect_failures = [var.cidr_block]
}

# V2
run "cidr_multicast_fails" {
  command = plan
  variables {
    cidr_block = "224.1.0.0/16"
    subnets = {
      private = { cidrs = ["224.1.0.0/24", "224.1.1.0/24", "224.1.2.0/24"] }
    }
  }
  expect_failures = [var.cidr_block]
}

# V2
run "cidr_this_network_fails" {
  command = plan
  variables {
    cidr_block = "0.10.0.0/16"
    subnets = {
      private = { cidrs = ["0.10.0.0/24", "0.10.1.0/24", "0.10.2.0/24"] }
    }
  }
  expect_failures = [var.cidr_block]
}

# V3 (check block warning)
run "cidr_docker_bridge_warns" {
  command = plan
  variables {
    cidr_block = "172.17.0.0/16"
    subnets = {
      private = { cidrs = ["172.17.0.0/24", "172.17.1.0/24", "172.17.2.0/24"] }
    }
  }
  expect_failures = [check.docker_bridge_overlap]
}

# V9 (pinned cidrhost re-mask case)
# Terraform has no cidrcontains; containment uses the network address re-masked with cidrhost.
run "cidrhost_remask_pinned" {
  command = plan

  variables {
    subnets = {
      private = { cidrs = ["10.0.1.0/24", "10.0.2.0/24", "10.0.255.240/28"] }
    }
  }

  assert {
    condition     = cidrhost("10.0.1.0/16", 0) == "10.0.0.0" && cidrhost("10.1.0.0/16", 0) == "10.1.0.0" && cidrhost("${split("/", var.subnets.private.cidrs[2])[0]}/${split("/", var.cidr_block)[1]}", 0) == "10.0.0.0"
    error_message = "cidrhost on a re-masked prefix must return the network address; the V9 containment check depends on it."
  }

  assert {
    condition     = length(aws_subnet.this) == 3
    error_message = "Subnets inside cidr_block pass the re-mask containment check."
  }
}

# V9
run "subnet_outside_vpc_fails" {
  command = plan
  variables {
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.1.0.0/24", "10.0.48.0/20"] }
    }
  }
  expect_failures = [var.subnets]
}

# V9
run "subnet_larger_than_vpc_fails" {
  command = plan
  variables {
    cidr_block = "10.0.0.0/20"
    subnets = {
      private = { cidrs = ["10.0.0.0/16", "10.0.1.0/24", "10.0.2.0/24"] }
    }
  }
  expect_failures = [var.subnets]
}

# V9
run "subnet_overlap_fails" {
  command = plan
  variables {
    subnets = {
      public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] }
      private = { cidrs = ["10.0.0.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    }
  }
  expect_failures = [var.subnets]
}

# V9
run "subnet_duplicate_fails" {
  command = plan
  variables {
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.0.16.0/20", "10.0.48.0/20"] }
    }
  }
  expect_failures = [var.subnets]
}

# V8
run "subnet_count_mismatch_fails" {
  command = plan
  variables {
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20"] }
    }
  }
  expect_failures = [var.subnets]
}

# V8
run "subnet_prefix_too_long_fails" {
  command = plan
  variables {
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/29"] }
    }
  }
  expect_failures = [var.subnets]
}

# V8
run "subnet_not_network_form_fails" {
  command = plan
  variables {
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.0.32.1/20", "10.0.48.0/20"] }
    }
  }
  expect_failures = [var.subnets]
}

# V7
run "no_tier_fails" {
  command = plan
  variables {
    subnets = {}
  }
  expect_failures = [var.subnets]
}

# ---------------------------------------------------------------------------------------------
# High availability (V4, V5, V6)
# ---------------------------------------------------------------------------------------------

run "ha_single_az" {
  command = plan

  variables {
    ha  = { multi_az = false }
    nat = { mode = "single_az" }
    subnets = {
      public  = { cidrs = ["10.0.0.0/24"] }
      private = { cidrs = ["10.0.16.0/20"] }
      intra   = { cidrs = ["10.0.64.0/24"] }
    }
  }

  assert {
    condition     = length(aws_subnet.this) == 3 && length(aws_route_table.this) == 3 && keys(aws_nat_gateway.this) == ["0"] && length(aws_eip.nat) == 1
    error_message = "Single AZ: 3 subnets, 3 route tables, one zonal NAT gateway with one EIP."
  }

  assert {
    condition     = output.availability_zone_names == tolist(["us-east-1a"])
    error_message = "Single AZ uses the first sorted AZ."
  }
}

run "ha_two_azs" {
  command = plan

  variables {
    ha = { az_count = 2 }
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20"] }
    }
  }

  assert {
    condition     = length(aws_subnet.this) == 2 && length(aws_route_table.this) == 2
    error_message = "az_count = 2 gives two private subnets and two private route tables."
  }
}

run "ha_pinned_azs_keep_order" {
  command = plan

  variables {
    ha = { availability_zone_names = ["us-east-1d", "us-east-1b", "us-east-1f"] }
  }

  assert {
    condition     = output.availability_zone_names == tolist(["us-east-1d", "us-east-1b", "us-east-1f"]) && aws_subnet.this["private-0"].availability_zone == "us-east-1d"
    error_message = "Pinned AZs keep the caller's order; index 0 is the first."
  }
}

# V4
run "ha_multi_az_one_az_fails" {
  command = plan
  variables {
    ha = { az_count = 1 }
  }
  expect_failures = [var.ha]
}

# V4
run "ha_single_az_two_azs_fails" {
  command = plan
  variables {
    ha = { multi_az = false, az_count = 2 }
  }
  expect_failures = [var.ha]
}

# V4
run "ha_fractional_count_fails" {
  command = plan
  variables {
    ha = { az_count = 2.5 }
  }
  expect_failures = [var.ha]
}

# V5
run "ha_pinned_duplicate_fails" {
  command = plan
  variables {
    ha = { availability_zone_names = ["us-east-1a", "us-east-1a", "us-east-1b"] }
  }
  expect_failures = [var.ha]
}

# V5
run "ha_pinned_count_mismatch_fails" {
  command = plan
  variables {
    ha = { az_count = 3, availability_zone_names = ["us-east-1a", "us-east-1b"] }
  }
  expect_failures = [var.ha]
}

# V6 (data postcondition)
run "ha_more_azs_than_region_fails" {
  command = plan
  override_data {
    target = data.aws_availability_zones.this
    values = { names = ["us-east-1a", "us-east-1b"] }
  }
  expect_failures = [data.aws_availability_zones.this]
}

# V6 (data postcondition)
run "ha_pinned_unknown_az_fails" {
  command = plan
  variables {
    ha = { availability_zone_names = ["us-east-1a", "us-east-1b", "us-east-1z"] }
  }
  expect_failures = [data.aws_availability_zones.this]
}

# ---------------------------------------------------------------------------------------------
# NAT (V11 to V14)
# ---------------------------------------------------------------------------------------------

run "nat_per_az" {
  command = plan

  variables {
    nat = { mode = "per_az" }
  }

  assert {
    condition     = keys(aws_nat_gateway.this) == ["0", "1", "2"] && alltrue([for nat in aws_nat_gateway.this : nat.availability_mode == "zonal"]) && length(aws_eip.nat) == 3
    error_message = "per_az creates one zonal NAT gateway and EIP per AZ."
  }

  assert {
    condition     = aws_nat_gateway.this["1"].tags["Name"] == "orders-dev-core-nat-us-east-1b" && length(aws_route.nat) == 3
    error_message = "Zonal NAT gateways are named per AZ and each private route table routes to one."
  }
}

run "nat_single_az" {
  command = plan

  variables {
    nat = { mode = "single_az" }
  }

  assert {
    condition     = keys(aws_nat_gateway.this) == ["0"] && length(aws_eip.nat) == 1 && length(aws_route.nat) == 3
    error_message = "single_az creates one NAT gateway that all private route tables use."
  }
}

run "nat_none" {
  command = plan

  variables {
    nat = { mode = "none" }
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 0 && length(aws_route.nat) == 0 && length(aws_internet_gateway.this) == 1 && output.nat_gateway_ids == {}
    error_message = "nat none creates no NAT gateway or NAT routes; the public tier still gets an internet gateway."
  }
}

run "nat_none_private_only_has_no_igw" {
  command = plan

  variables {
    nat = { mode = "none" }
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
      intra   = { cidrs = ["10.0.64.0/24", "10.0.65.0/24", "10.0.66.0/24"] }
    }
  }

  assert {
    condition     = length(aws_internet_gateway.this) == 0 && output.internet_gateway_id == null && length(aws_route_table.this) == 4
    error_message = "Without a public tier and NAT there is no internet gateway; private and intra give 4 route tables."
  }
}

run "nat_regional_without_public_tier" {
  command = plan

  variables {
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    }
  }

  assert {
    condition     = length(aws_internet_gateway.this) == 1 && keys(aws_nat_gateway.this) == ["regional"] && length(aws_route.internet) == 0
    error_message = "Regional NAT needs no public tier but still gets an internet gateway."
  }
}

run "nat_regional_manual" {
  command = apply

  variables {
    nat = { address_mode = "manual", eip_allocation_ids = { "us-east-1b" = "eipalloc-0abc123def4567890" } }
  }

  assert {
    condition     = length(aws_nat_gateway.this["regional"].availability_zone_address) == 3 && keys(aws_eip.nat) == ["0", "2"]
    error_message = "Regional manual mode sets one address block per AZ and creates EIPs only where none is supplied."
  }
}

# V11
run "nat_mode_invalid_fails" {
  command = plan
  variables {
    nat = { mode = "gateway" }
  }
  expect_failures = [var.nat]
}

# V11
run "nat_address_mode_invalid_fails" {
  command = plan
  variables {
    nat = { address_mode = "static" }
  }
  expect_failures = [var.nat]
}

# V12
run "nat_per_az_without_public_fails" {
  command = plan
  variables {
    nat = { mode = "per_az" }
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    }
  }
  expect_failures = [var.nat]
}

# V12
run "nat_without_private_fails" {
  command = plan
  variables {
    subnets = {
      public = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] }
    }
  }
  expect_failures = [var.nat]
}

# V13
run "nat_eip_with_regional_auto_fails" {
  command = plan
  variables {
    nat = { eip_allocation_ids = { "us-east-1a" = "eipalloc-0abc123def4567890" } }
  }
  expect_failures = [var.nat]
}

# V13
run "nat_eip_bad_id_fails" {
  command = plan
  variables {
    nat = { mode = "per_az", eip_allocation_ids = { "us-east-1a" = "eip-123" } }
  }
  expect_failures = [var.nat]
}

# V14 (precondition)
run "nat_eip_unknown_az_fails" {
  command = plan
  variables {
    nat = { mode = "per_az", eip_allocation_ids = { "us-east-1f" = "eipalloc-0abc123def4567890" } }
  }
  expect_failures = [aws_nat_gateway.this]
}

# ---------------------------------------------------------------------------------------------
# Routes (V15 to V17)
# ---------------------------------------------------------------------------------------------

run "routes_custom" {
  command = plan

  variables {
    routes = {
      private = {
        onprem = { destination_cidr_block = "192.168.0.0/16", transit_gateway_id = "tgw-0123456789abcdef0" }
      }
      intra = {
        shared = { destination_prefix_list_id = "pl-0123456789abcdef0", transit_gateway_id = "tgw-0123456789abcdef0" }
      }
    }
  }

  assert {
    condition     = length(aws_route.custom) == 4 && aws_route.custom["private-2:onprem"].destination_cidr_block == "192.168.0.0/16" && aws_route.custom["intra:shared"].destination_prefix_list_id == "pl-0123456789abcdef0"
    error_message = "Private routes fan out to every private route table; other tiers get one."
  }
}

run "routes_private_default_with_nat_none" {
  command = plan

  variables {
    nat = { mode = "none" }
    routes = {
      private = {
        default = { destination_cidr_block = "0.0.0.0/0", transit_gateway_id = "tgw-0123456789abcdef0" }
      }
    }
  }

  assert {
    condition     = length(aws_route.custom) == 3 && length(aws_route.nat) == 0
    error_message = "With nat none the caller may own the private default route."
  }
}

# V15
run "routes_two_destinations_fails" {
  command = plan
  variables {
    routes = {
      intra = { x = { destination_cidr_block = "192.168.0.0/16", destination_prefix_list_id = "pl-0123456789abcdef0", transit_gateway_id = "tgw-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.routes]
}

# V15
run "routes_no_target_fails" {
  command = plan
  variables {
    routes = {
      intra = { x = { destination_cidr_block = "192.168.0.0/16" } }
    }
  }
  expect_failures = [var.routes]
}

# V15
run "routes_two_targets_fails" {
  command = plan
  variables {
    routes = {
      intra = { x = { destination_cidr_block = "192.168.0.0/16", transit_gateway_id = "tgw-0123456789abcdef0", vpc_peering_connection_id = "pcx-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.routes]
}

run "routes_bad_target_id_fails" {
  command = plan
  variables {
    routes = {
      intra = { x = { destination_cidr_block = "192.168.0.0/16", transit_gateway_id = "nat-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.routes]
}

run "routes_duplicate_destination_fails" {
  command = plan
  variables {
    routes = {
      intra = {
        a = { destination_cidr_block = "192.168.0.0/16", transit_gateway_id = "tgw-0123456789abcdef0" }
        b = { destination_cidr_block = "192.168.0.0/16", vpc_peering_connection_id = "pcx-0123456789abcdef0" }
      }
    }
  }
  expect_failures = [var.routes]
}

run "routes_undefined_tier_fails" {
  command = plan
  variables {
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    }
    routes = {
      intra = { x = { destination_cidr_block = "192.168.0.0/16", transit_gateway_id = "tgw-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.routes]
}

run "routes_bad_key_fails" {
  command = plan
  variables {
    routes = {
      intra = { "On Prem" = { destination_cidr_block = "192.168.0.0/16", transit_gateway_id = "tgw-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.routes]
}

# V16
run "routes_public_default_fails" {
  command = plan
  variables {
    routes = {
      public = { x = { destination_cidr_block = "0.0.0.0/0", transit_gateway_id = "tgw-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.routes]
}

# V16
run "routes_private_default_with_nat_fails" {
  command = plan
  variables {
    routes = {
      private = { x = { destination_cidr_block = "0.0.0.0/0", transit_gateway_id = "tgw-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.routes]
}

# V17
run "routes_gateway_not_vgw_fails" {
  command = plan
  variables {
    routes = {
      intra = { x = { destination_cidr_block = "192.168.0.0/16", gateway_id = "igw-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.routes]
}

# ---------------------------------------------------------------------------------------------
# Network ACLs (V18 to V21)
# ---------------------------------------------------------------------------------------------

run "nacl_defaults_and_custom" {
  command = plan

  variables {
    nacl = {
      public = {
        https     = { rule_number = 100, protocol = "tcp", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 443, to_port = 443 }
        https-out = { rule_number = 100, egress = true, protocol = "tcp", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 443, to_port = 443 }
        ping      = { rule_number = 110, protocol = "icmp", rule_action = "allow", cidr_block = "10.0.0.0/16", icmp_type = -1, icmp_code = -1 }
      }
    }
  }

  assert {
    condition     = length(aws_network_acl_rule.custom) == 3 && aws_network_acl_rule.custom["public:https"].rule_number == 100
    error_message = "Caller rules are added per tier; the same number may be used once per direction."
  }

  assert {
    condition     = aws_network_acl_rule.default["public:ingress-vpc"].cidr_block == "10.0.0.0/16" && aws_network_acl_rule.default["private:ingress-ephemeral-tcp"].from_port == 1024 && aws_network_acl_rule.default["intra:egress-vpc"].cidr_block == "10.0.0.0/16"
    error_message = "Defaults allow the VPC CIDR and ephemeral return ports only; intra egress stays in the VPC."
  }

  assert {
    condition     = !anytrue([for rule in aws_network_acl_rule.default : !rule.egress && contains([22, 80, 443, 53], rule.from_port)])
    error_message = "Defaults do not open SSH, HTTP, HTTPS or DNS from the internet."
  }
}

# V18
run "nacl_rule_number_range_fails" {
  command = plan
  variables {
    nacl = { public = { x = { rule_number = 0, protocol = "-1", rule_action = "allow", cidr_block = "10.0.0.0/16" } } }
  }
  expect_failures = [var.nacl]
}

# V18
run "nacl_rule_number_reserved_fails" {
  command = plan
  variables {
    nacl = { public = { x = { rule_number = 32700, protocol = "-1", rule_action = "deny", cidr_block = "10.0.0.0/16" } } }
  }
  expect_failures = [var.nacl]
}

# V18
run "nacl_rule_number_duplicate_fails" {
  command = plan
  variables {
    nacl = {
      public = {
        a = { rule_number = 100, protocol = "tcp", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 443, to_port = 443 }
        b = { rule_number = 100, protocol = "tcp", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 80, to_port = 80 }
      }
    }
  }
  expect_failures = [var.nacl]
}

# V19
run "nacl_action_invalid_fails" {
  command = plan
  variables {
    nacl = { public = { x = { rule_number = 100, protocol = "-1", rule_action = "permit", cidr_block = "10.0.0.0/16" } } }
  }
  expect_failures = [var.nacl]
}

# V19
run "nacl_cidr_missing_fails" {
  command = plan
  variables {
    nacl = { public = { x = { rule_number = 100, protocol = "-1", rule_action = "allow" } } }
  }
  expect_failures = [var.nacl]
}

# V20
run "nacl_all_protocol_with_ports_fails" {
  command = plan
  variables {
    nacl = { public = { x = { rule_number = 100, protocol = "-1", rule_action = "allow", cidr_block = "10.0.0.0/16", from_port = 80, to_port = 80 } } }
  }
  expect_failures = [var.nacl]
}

# V20
run "nacl_icmp_without_type_fails" {
  command = plan
  variables {
    nacl = { public = { x = { rule_number = 100, protocol = "icmp", rule_action = "allow", cidr_block = "10.0.0.0/16" } } }
  }
  expect_failures = [var.nacl]
}

# V20
run "nacl_tcp_reversed_ports_fails" {
  command = plan
  variables {
    nacl = { public = { x = { rule_number = 100, protocol = "tcp", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 443, to_port = 80 } } }
  }
  expect_failures = [var.nacl]
}

# V20
run "nacl_tcp_without_ports_fails" {
  command = plan
  variables {
    nacl = { public = { x = { rule_number = 100, protocol = "udp", rule_action = "allow", cidr_block = "0.0.0.0/0" } } }
  }
  expect_failures = [var.nacl]
}

# V20
run "nacl_protocol_invalid_fails" {
  command = plan
  variables {
    nacl = { public = { x = { rule_number = 100, protocol = "http", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 80, to_port = 80 } } }
  }
  expect_failures = [var.nacl]
}

# V21
run "nacl_too_many_rules_fails" {
  command = plan
  variables {
    nacl = {
      public = { for index in range(38) : "r${index}" => { rule_number = 100 + index, protocol = "tcp", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 1000 + index, to_port = 1000 + index } }
    }
  }
  expect_failures = [var.nacl]
}

run "nacl_undefined_tier_fails" {
  command = plan
  variables {
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    }
    nacl = { intra = { x = { rule_number = 100, protocol = "-1", rule_action = "allow", cidr_block = "10.0.0.0/16" } } }
  }
  expect_failures = [var.nacl]
}

run "nacl_bad_key_fails" {
  command = plan
  variables {
    nacl = { public = { "Allow HTTPS" = { rule_number = 100, protocol = "-1", rule_action = "allow", cidr_block = "10.0.0.0/16" } } }
  }
  expect_failures = [var.nacl]
}

# ---------------------------------------------------------------------------------------------
# DHCP (V22)
# ---------------------------------------------------------------------------------------------

run "dhcp_on" {
  command = plan

  variables {
    dhcp_options = { create = true, domain_name = "corp.example.com", netbios_node_type = "2" }
  }

  assert {
    condition     = length(aws_vpc_dhcp_options.this) == 1 && length(aws_vpc_dhcp_options_association.this) == 1 && aws_vpc_dhcp_options.this[0].domain_name_servers == tolist(["AmazonProvidedDNS"])
    error_message = "DHCP options are created and associated; AmazonProvidedDNS is the default name server."
  }
}

# V22
run "dhcp_no_option_fails" {
  command = plan
  variables {
    dhcp_options = { create = true, domain_name_servers = [] }
  }
  expect_failures = [var.dhcp_options]
}

# V22
run "dhcp_too_many_servers_fails" {
  command = plan
  variables {
    dhcp_options = { create = true, ntp_servers = ["10.0.0.1", "10.0.0.2", "10.0.0.3", "10.0.0.4", "10.0.0.5"] }
  }
  expect_failures = [var.dhcp_options]
}

# V22
run "dhcp_node_type_invalid_fails" {
  command = plan
  variables {
    dhcp_options = { create = true, netbios_node_type = "3" }
  }
  expect_failures = [var.dhcp_options]
}

# ---------------------------------------------------------------------------------------------
# Endpoints (V23 to V28)
# ---------------------------------------------------------------------------------------------

run "endpoints_gateway_and_interface" {
  command = plan

  variables {
    endpoints = {
      gateway = {
        s3       = { bucket_arns = ["arn:aws:s3:::orders-artifacts"] }
        dynamodb = { route_table_tiers = ["private", "intra"] }
      }
      interface = {
        services = {
          ssm       = {}
          "ecr.api" = {}
        }
      }
    }
  }

  assert {
    condition     = length(aws_vpc_endpoint.gateway["s3"].route_table_ids) == 3 && length(aws_vpc_endpoint.gateway["dynamodb"].route_table_ids) == 4
    error_message = "Gateway endpoints attach to the private route tables by default, and to the tiers listed."
  }

  assert {
    condition     = strcontains(aws_vpc_endpoint.gateway["s3"].policy, "arn:aws:s3:::orders-artifacts/*") && strcontains(aws_vpc_endpoint.gateway["s3"].policy, "\"Principal\":\"*\"")
    error_message = "bucket_arns renders an S3 endpoint policy limited to those buckets."
  }

  assert {
    condition     = length(aws_vpc_endpoint.interface) == 2 && length(aws_vpc_endpoint.interface["ssm"].subnet_ids) == 3 && aws_vpc_endpoint.interface["ssm"].private_dns_enabled
    error_message = "Interface endpoints sit in one private subnet per AZ with private DNS."
  }

  assert {
    condition     = length(aws_security_group.endpoints) == 1 && aws_security_group.endpoints[0].name == "orders-dev-core-endpoints" && aws_vpc_security_group_ingress_rule.endpoints_https[0].from_port == 443 && aws_vpc_security_group_ingress_rule.endpoints_https[0].cidr_ipv4 == "10.0.0.0/16"
    error_message = "The endpoint security group allows TCP 443 from the VPC CIDR only."
  }
}

# V23
run "endpoints_gateway_bad_key_fails" {
  command = plan
  variables {
    endpoints = { gateway = { ec2 = {} } }
  }
  expect_failures = [var.endpoints]
}

# V23
run "endpoints_gateway_undefined_tier_fails" {
  command = plan
  variables {
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    }
    endpoints = { gateway = { s3 = { route_table_tiers = ["intra"] } } }
  }
  expect_failures = [var.endpoints]
}

# V24
run "endpoints_bucket_arns_on_dynamodb_fails" {
  command = plan
  variables {
    endpoints = { gateway = { dynamodb = { bucket_arns = ["arn:aws:s3:::orders-artifacts"] } } }
  }
  expect_failures = [var.endpoints]
}

# V24
run "endpoints_bucket_arns_with_policy_fails" {
  command = plan
  variables {
    endpoints = { gateway = { s3 = {
      bucket_arns = ["arn:aws:s3:::orders-artifacts"]
      policy      = "{\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"s3:GetObject\",\"Resource\":\"*\"}]}"
    } } }
  }
  expect_failures = [var.endpoints]
}

# V24
run "endpoints_bucket_arn_invalid_fails" {
  command = plan
  variables {
    endpoints = { gateway = { s3 = { bucket_arns = ["orders-artifacts"] } } }
  }
  expect_failures = [var.endpoints]
}

# V24 (partition precondition)
run "endpoints_bucket_other_partition_fails" {
  command = plan
  variables {
    endpoints = { gateway = { s3 = { bucket_arns = ["arn:aws-cn:s3:::orders-artifacts"] } } }
  }
  expect_failures = [aws_vpc_endpoint.gateway]
}

# V25
run "endpoints_policy_not_json_fails" {
  command = plan
  variables {
    endpoints = { interface = { services = { ssm = { policy = "allow everything" } } } }
  }
  expect_failures = [var.endpoints]
}

# V25
run "endpoints_policy_without_principal_fails" {
  command = plan
  variables {
    endpoints = { interface = { services = { ssm = { policy = "{\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"ssm:*\",\"Resource\":\"*\"}]}" } } } }
  }
  expect_failures = [var.endpoints]
}

# V25
run "endpoints_policy_too_long_fails" {
  command = plan
  variables {
    endpoints = { interface = { services = { ssm = { policy = "{\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"ssm:*\",\"Resource\":\"*\",\"Sid\":\"${format("%020500d", 0)}\"}]}" } } } }
  }
  expect_failures = [var.endpoints]
}

# V26
run "endpoints_interface_undefined_tier_fails" {
  command = plan
  variables {
    subnets = {
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    }
    endpoints = { interface = { subnet_tier = "intra", services = { ssm = {} } } }
  }
  expect_failures = [var.endpoints]
}

# V26
run "endpoints_interface_bad_key_fails" {
  command = plan
  variables {
    endpoints = { interface = { services = { "com.amazonaws.us-east-1.SSM" = {} } } }
  }
  expect_failures = [var.endpoints]
}

# V26
run "endpoints_interface_too_many_fails" {
  command = plan
  variables {
    endpoints = { interface = { services = { for index in range(51) : "svc${index}" => {} } } }
  }
  expect_failures = [var.endpoints]
}

# V27
run "endpoints_private_dns_needs_dns_fails" {
  command = plan
  variables {
    dns       = { enable_dns_hostnames = false }
    endpoints = { interface = { services = { ssm = {} } } }
  }
  expect_failures = [var.endpoints]
}

# V28 (data postcondition)
run "endpoints_policy_unsupported_fails" {
  command = plan
  variables {
    endpoints = { interface = { services = { ssm = { policy = "{\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"ssm:*\",\"Resource\":\"*\"}]}" } } } }
  }
  override_data {
    target = data.aws_vpc_endpoint_service.this
    values = {
      service_name                  = "com.amazonaws.us-east-1.ssm"
      availability_zones            = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d", "us-east-1e", "us-east-1f"]
      private_dns_name              = "ssm.us-east-1.amazonaws.com"
      private_dns_names             = ["ssm.us-east-1.amazonaws.com"]
      vpc_endpoint_policy_supported = false
    }
  }
  expect_failures = [data.aws_vpc_endpoint_service.this]
}

# Late: endpoint AZ coverage (data postcondition)
run "endpoints_az_coverage_fails" {
  command = plan
  variables {
    endpoints = { interface = { services = { ssm = {} } } }
  }
  override_data {
    target = data.aws_vpc_endpoint_service.this
    values = {
      service_name                  = "com.amazonaws.us-east-1.ssm"
      availability_zones            = ["us-east-1a", "us-east-1b"]
      private_dns_name              = "ssm.us-east-1.amazonaws.com"
      private_dns_names             = ["ssm.us-east-1.amazonaws.com"]
      vpc_endpoint_policy_supported = true
    }
  }
  expect_failures = [data.aws_vpc_endpoint_service.this]
}

# Late: private DNS name (data postcondition)
run "endpoints_no_private_dns_name_fails" {
  command = plan
  variables {
    endpoints = { interface = { services = { ssm = {} } } }
  }
  override_data {
    target = data.aws_vpc_endpoint_service.this
    values = {
      service_name                  = "com.amazonaws.us-east-1.ssm"
      availability_zones            = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d", "us-east-1e", "us-east-1f"]
      private_dns_name              = ""
      private_dns_names             = []
      vpc_endpoint_policy_supported = true
    }
  }
  expect_failures = [data.aws_vpc_endpoint_service.this]
}

# ---------------------------------------------------------------------------------------------
# Logging (V29, V30)
# ---------------------------------------------------------------------------------------------

run "logging_off" {
  command = plan

  variables {
    logging = { create = false }
  }

  assert {
    condition     = length(aws_flow_log.this) == 0 && output.flow_log_id == null && output.flow_log_group_arn == null && output.role_arn == null
    error_message = "logging.create = false creates no flow log, log group or role."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "kms_key_arn is still exported when logging is off."
  }
}

run "logging_custom" {
  command = plan

  variables {
    logging                  = { traffic_type = "REJECT", max_aggregation_interval = 60, retention_in_days = 365, log_format = "$${version} $${srcaddr} $${dstaddr} $${action}" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  assert {
    condition     = aws_flow_log.this[0].traffic_type == "REJECT" && aws_flow_log.this[0].max_aggregation_interval == 60 && aws_flow_log.this[0].log_format == "$${version} $${srcaddr} $${dstaddr} $${action}"
    error_message = "logging settings reach the flow log."
  }
}

# V29
run "logging_retention_invalid_fails" {
  command = plan
  variables {
    logging = { retention_in_days = 45 }
  }
  expect_failures = [var.logging]
}

# V29
run "logging_traffic_type_invalid_fails" {
  command = plan
  variables {
    logging = { traffic_type = "DROPPED" }
  }
  expect_failures = [var.logging]
}

# V29
run "logging_aggregation_invalid_fails" {
  command = plan
  variables {
    logging = { max_aggregation_interval = 300 }
  }
  expect_failures = [var.logging]
}

# V30
run "logging_format_too_long_fails" {
  command = plan
  variables {
    logging = { log_format = format("%08193d", 0) }
  }
  expect_failures = [var.logging]
}

run "permissions_boundary_invalid_fails" {
  command = plan
  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:role/boundary"
  }
  expect_failures = [var.permissions_boundary_arn]
}

# ---------------------------------------------------------------------------------------------
# Encryption controls (V31)
# ---------------------------------------------------------------------------------------------

run "encryption_control_monitor" {
  command = plan

  variables {
    encryption_control = { create = true }
  }

  assert {
    condition     = aws_vpc_encryption_control.this[0].mode == "monitor" && aws_vpc_encryption_control.this[0].tags["Name"] == "orders-dev-core-encryption-control"
    error_message = "Encryption controls are created in monitor mode."
  }
}

run "encryption_control_enforce" {
  command = plan

  variables {
    encryption_control = { create = true, mode = "enforce", internet_gateway_exclusion = true, nat_gateway_exclusion = true }
  }

  assert {
    condition     = aws_vpc_encryption_control.this[0].internet_gateway_exclusion == "enable" && aws_vpc_encryption_control.this[0].nat_gateway_exclusion == "enable" && aws_vpc_encryption_control.this[0].lambda_exclusion == "disable"
    error_message = "Exclusions map to enable and disable in enforce mode."
  }
}

# V31
run "encryption_control_mode_invalid_fails" {
  command = plan
  variables {
    encryption_control = { create = true, mode = "audit" }
  }
  expect_failures = [var.encryption_control]
}

# V31
run "encryption_control_exclusion_in_monitor_fails" {
  command = plan
  variables {
    encryption_control = { create = true, lambda_exclusion = true }
  }
  expect_failures = [var.encryption_control]
}

# V31
run "encryption_control_enforce_without_exclusions_fails" {
  command = plan
  variables {
    encryption_control = { create = true, mode = "enforce" }
  }
  expect_failures = [var.encryption_control]
}

# ---------------------------------------------------------------------------------------------
# Alarms
# ---------------------------------------------------------------------------------------------

run "alarms_regional" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops"
      thresholds    = { network_address_usage = 40000 }
    }
  }

  assert {
    condition = sort(keys(module.alarms[0].alarm_names)) == sort([
      "network_address_usage",
      "nat_error_port_allocation_0", "nat_error_port_allocation_1", "nat_error_port_allocation_2",
      "nat_packets_drop_0", "nat_packets_drop_1", "nat_packets_drop_2",
    ])
    error_message = "Regional NAT gets two alarms per AZ index plus the NAU alarm."
  }
}

run "alarms_disabled_key" {
  command = plan

  variables {
    nat = { mode = "single_az" }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops"
      disabled      = ["nat_packets_drop_0"]
    }
  }

  assert {
    condition     = sort(keys(module.alarms[0].alarm_names)) == tolist(["nat_error_port_allocation_0", "network_address_usage"])
    error_message = "single_az has alarms for index 0 only, and disabled skips a key."
  }
}

run "alarms_nat_none" {
  command = plan

  variables {
    nat = { mode = "none" }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops"
    }
  }

  assert {
    condition     = keys(module.alarms[0].alarm_names) == ["network_address_usage"]
    error_message = "No NAT alarms when nat.mode = none."
  }
}

run "alarms_unknown_key_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", thresholds = { nat_error_port_allocation_3 = 1 } }
  }
  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled_key_fails" {
  command = plan
  variables {
    nat    = { mode = "none" }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", disabled = ["nat_packets_drop_0"] }
  }
  expect_failures = [var.alarms]
}

run "alarms_sns_invalid_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:ops" }
  }
  expect_failures = [var.alarms]
}

run "alarms_without_sns_warns" {
  command = plan
  variables {
    alarms = { create = true }
  }
  expect_failures = [check.alarm_notifications]
}

# ---------------------------------------------------------------------------------------------
# IPv6 (V32 to V34; V21 and V31 with IPv6). The VPC's IPv6 block comes from AWS at apply, so runs
# that read it override aws_vpc.this with a documentation-range block and use command = apply. They
# use their own state_key: an override sets computed values only when the resource is created, and
# the shared state already holds the VPC from outputs_shape. Every later run with ipv6.enabled uses
# state_key "ipv6_enabled", so it plans against the VPC that ipv6_enabled_defaults created with the
# documentation /56.
# ---------------------------------------------------------------------------------------------

run "ipv6_off_by_default" {
  command = plan

  assert {
    condition     = aws_vpc.this.assign_generated_ipv6_cidr_block == null && output.ipv6_cidr_block == null
    error_message = "IPv6 is off by default: the VPC asks for no IPv6 block and ipv6_cidr_block is null."
  }

  assert {
    condition     = length(aws_egress_only_internet_gateway.this) == 0 && output.egress_only_internet_gateway_id == null && length(aws_route.ipv6_egress) == 0
    error_message = "IPv6 off creates no egress-only internet gateway and no ::/0 route."
  }

  assert {
    condition     = alltrue([for subnet in aws_subnet.this : subnet.assign_ipv6_address_on_creation == null])
    error_message = "IPv6 off leaves the subnet IPv6 attributes unset."
  }

  assert {
    condition     = length(aws_network_acl_rule.default) == 10 && alltrue([for rule in aws_network_acl_rule.default : rule.ipv6_cidr_block == null])
    error_message = "IPv6 off keeps the 10 IPv4 default network ACL rules only."
  }
}

# The default egress_tiers (["private"]) is not checked while IPv6 is off, so a VPC without a
# private tier plans as before.
run "ipv6_off_without_private_tier" {
  command = plan

  variables {
    subnets = { public = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] } }
    nat     = { mode = "none" }
  }

  assert {
    condition     = length(aws_egress_only_internet_gateway.this) == 0 && length(aws_route.ipv6_egress) == 0
    error_message = "IPv6 off with no private tier creates no IPv6 resources and passes validation."
  }
}

run "ipv6_enabled_defaults" {
  command   = apply
  state_key = "ipv6_enabled"

  variables {
    ipv6 = { enabled = true }
  }

  override_resource {
    target = aws_vpc.this
    values = {
      id                        = "vpc-0123456789abcdef0"
      arn                       = "arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"
      default_security_group_id = "sg-0123456789abcdef0"
      default_network_acl_id    = "acl-0123456789abcdef0"
      default_route_table_id    = "rtb-0123456789abcdef0"
      main_route_table_id       = "rtb-0123456789abcdef0"
      ipv6_cidr_block           = "2001:db8:1234:1a00::/56"
    }
  }

  override_resource {
    target = aws_egress_only_internet_gateway.this
    values = {
      id = "eigw-0123456789abcdef0"
    }
  }

  assert {
    condition     = aws_vpc.this.assign_generated_ipv6_cidr_block == true && output.ipv6_cidr_block == "2001:db8:1234:1a00::/56"
    error_message = "ipv6.enabled asks for an Amazon-provided block and exports it as ipv6_cidr_block."
  }

  assert {
    condition = (
      aws_subnet.this["public-0"].ipv6_cidr_block == "2001:db8:1234:1a00::/64" &&
      aws_subnet.this["public-2"].ipv6_cidr_block == "2001:db8:1234:1a02::/64" &&
      aws_subnet.this["private-0"].ipv6_cidr_block == "2001:db8:1234:1a40::/64" &&
      aws_subnet.this["private-1"].ipv6_cidr_block == "2001:db8:1234:1a41::/64" &&
      aws_subnet.this["intra-0"].ipv6_cidr_block == "2001:db8:1234:1a80::/64" &&
      aws_subnet.this["intra-2"].ipv6_cidr_block == "2001:db8:1234:1a82::/64"
    )
    error_message = "Subnet /64s are cidrsubnet(<VPC /56>, 8, <tier offset> + <AZ index>) with offsets public 0, private 64, intra 128."
  }

  assert {
    condition     = alltrue([for subnet in aws_subnet.this : subnet.assign_ipv6_address_on_creation == false && subnet.map_public_ip_on_launch == false])
    error_message = "No subnet auto-assigns IPv6 addresses or public IPv4 addresses."
  }

  assert {
    condition     = length(aws_egress_only_internet_gateway.this) == 1 && aws_egress_only_internet_gateway.this[0].vpc_id == "vpc-0123456789abcdef0" && aws_egress_only_internet_gateway.this[0].tags["Name"] == "orders-dev-core-eigw" && aws_egress_only_internet_gateway.this[0].tags["ManagedBy"] == "Terraform" && aws_egress_only_internet_gateway.this[0].tags["Application"] == "orders"
    error_message = "One egress-only internet gateway named <rendered_name>-eigw with the governance tags."
  }

  assert {
    condition     = output.egress_only_internet_gateway_id == "eigw-0123456789abcdef0"
    error_message = "egress_only_internet_gateway_id is exported."
  }

  assert {
    condition     = keys(aws_route.ipv6_egress) == ["private-0", "private-1", "private-2"] && alltrue([for route in aws_route.ipv6_egress : route.destination_ipv6_cidr_block == "::/0" && route.egress_only_gateway_id == "eigw-0123456789abcdef0" && route.destination_cidr_block == null])
    error_message = "With the default egress_tiers every private route table, and only those, gets ::/0 to the egress-only gateway."
  }

  assert {
    condition     = length(aws_route.internet) == 1 && aws_route.internet[0].destination_cidr_block == "0.0.0.0/0" && length(aws_route.nat) == 3
    error_message = "IPv4 default routes are unchanged; public gets no IPv6 default route."
  }

  assert {
    condition     = length(aws_network_acl_rule.default) == 20
    error_message = "IPv6 adds 10 default ACL rules: 4 public, 4 private, 2 intra."
  }

  assert {
    condition = (
      aws_network_acl_rule.default["public:ingress-vpc-ipv6"].rule_number == 32701 &&
      aws_network_acl_rule.default["public:ingress-vpc-ipv6"].ipv6_cidr_block == "2001:db8:1234:1a00::/56" &&
      aws_network_acl_rule.default["public:ingress-vpc-ipv6"].cidr_block == null &&
      aws_network_acl_rule.default["private:ingress-ephemeral-tcp-ipv6"].rule_number == 32711 &&
      aws_network_acl_rule.default["private:ingress-ephemeral-tcp-ipv6"].ipv6_cidr_block == "::/0" &&
      aws_network_acl_rule.default["private:ingress-ephemeral-tcp-ipv6"].from_port == 1024 &&
      aws_network_acl_rule.default["private:ingress-ephemeral-udp-ipv6"].rule_number == 32721 &&
      aws_network_acl_rule.default["private:ingress-ephemeral-udp-ipv6"].protocol == "udp" &&
      aws_network_acl_rule.default["private:egress-all-ipv6"].rule_number == 32701 &&
      aws_network_acl_rule.default["private:egress-all-ipv6"].egress &&
      aws_network_acl_rule.default["private:egress-all-ipv6"].ipv6_cidr_block == "::/0"
    )
    error_message = "Public and private get the IPv6 mirror of their IPv4 defaults with rule numbers 32701, 32711 and 32721."
  }

  assert {
    condition = (
      aws_network_acl_rule.default["intra:ingress-vpc-ipv6"].ipv6_cidr_block == "2001:db8:1234:1a00::/56" &&
      aws_network_acl_rule.default["intra:egress-vpc-ipv6"].ipv6_cidr_block == "2001:db8:1234:1a00::/56" &&
      !contains(keys(aws_network_acl_rule.default), "intra:egress-all-ipv6") &&
      !contains(keys(aws_network_acl_rule.default), "intra:ingress-ephemeral-tcp-ipv6")
    )
    error_message = "Intra, not an IPv6 egress tier, allows IPv6 only from and to the VPC IPv6 block."
  }

  assert {
    condition     = aws_network_acl_rule.default["public:ingress-vpc"].ipv6_cidr_block == null && aws_network_acl_rule.default["public:ingress-vpc"].cidr_block == "10.0.0.0/16"
    error_message = "IPv4 default rules keep cidr_block and carry no ipv6_cidr_block."
  }

  assert {
    condition     = aws_vpc.this.enable_dns_support && aws_vpc.this.enable_dns_hostnames
    error_message = "DNS attributes are unchanged by IPv6."
  }
}

run "ipv6_intra_egress" {
  command   = plan
  state_key = "ipv6_enabled"

  variables {
    ipv6 = { enabled = true, egress_tiers = ["intra"] }
  }

  assert {
    condition     = keys(aws_route.ipv6_egress) == ["intra"] && aws_route.ipv6_egress["intra"].destination_ipv6_cidr_block == "::/0"
    error_message = "egress_tiers = [\"intra\"] adds ::/0 to the intra route table only."
  }

  assert {
    condition     = length(aws_egress_only_internet_gateway.this) == 1
    error_message = "An intra egress tier creates the egress-only internet gateway."
  }

  assert {
    condition = (
      aws_network_acl_rule.default["intra:egress-all-ipv6"].ipv6_cidr_block == "::/0" &&
      aws_network_acl_rule.default["intra:ingress-ephemeral-tcp-ipv6"].ipv6_cidr_block == "::/0" &&
      aws_network_acl_rule.default["intra:ingress-ephemeral-udp-ipv6"].ipv6_cidr_block == "::/0" &&
      !contains(keys(aws_network_acl_rule.default), "intra:egress-vpc-ipv6") &&
      length(aws_network_acl_rule.default) == 22
    )
    error_message = "An intra IPv6 egress tier gets ::/0 egress and the IPv6 return ports; its IPv4 rules stay VPC-only (22 default rules in total)."
  }

  assert {
    condition     = aws_network_acl_rule.default["intra:egress-vpc"].cidr_block == "10.0.0.0/16"
    error_message = "The intra IPv4 egress rule still stays inside the VPC."
  }
}

run "ipv6_private_and_intra_egress_with_nat_none" {
  command   = plan
  state_key = "ipv6_enabled"

  variables {
    nat  = { mode = "none" }
    ipv6 = { enabled = true, egress_tiers = ["private", "intra"] }
  }

  assert {
    condition     = keys(aws_route.ipv6_egress) == ["intra", "private-0", "private-1", "private-2"] && length(aws_route.nat) == 0
    error_message = "IPv6 egress does not depend on NAT: every private route table and the intra table get ::/0."
  }
}

# V32
run "ipv6_egress_tiers_empty_fails" {
  command   = plan
  state_key = "ipv6_enabled"
  variables {
    ipv6 = { enabled = true, egress_tiers = [] }
  }
  expect_failures = [var.ipv6]
}

# V33
run "ipv6_egress_public_fails" {
  command   = plan
  state_key = "ipv6_enabled"
  variables {
    ipv6 = { enabled = true, egress_tiers = ["public"] }
  }
  expect_failures = [var.ipv6]
}

# V33
run "ipv6_egress_unknown_tier_fails" {
  command   = plan
  state_key = "ipv6_enabled"
  variables {
    ipv6 = { enabled = true, egress_tiers = ["dmz"] }
  }
  expect_failures = [var.ipv6]
}

# V34
run "ipv6_egress_undefined_tier_fails" {
  command   = plan
  state_key = "ipv6_enabled"
  variables {
    subnets = {
      public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] }
      private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
    }
    ipv6 = { enabled = true, egress_tiers = ["intra"] }
  }
  expect_failures = [var.ipv6]
}

# V34
run "ipv6_default_egress_without_private_fails" {
  command   = plan
  state_key = "ipv6_enabled"
  variables {
    subnets = { public = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] } }
    nat     = { mode = "none" }
    ipv6    = { enabled = true }
  }
  expect_failures = [var.ipv6]
}

# V21: 35 caller ingress rules plus 3 IPv4 defaults fit; the 3 IPv6 defaults push private to 41.
run "nacl_rule_count_without_ipv6" {
  command = plan
  variables {
    nacl = {
      private = { for index in range(35) : "r${index}" => { rule_number = 100 + index, protocol = "tcp", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 1000 + index, to_port = 1000 + index } }
    }
  }
  assert {
    condition     = length(aws_network_acl_rule.custom) == 35
    error_message = "35 caller rules plus 3 IPv4 defaults stay within 40 per direction."
  }
}

# V21
run "nacl_too_many_rules_with_ipv6_fails" {
  command   = plan
  state_key = "ipv6_enabled"
  variables {
    ipv6 = { enabled = true }
    nacl = {
      private = { for index in range(35) : "r${index}" => { rule_number = 100 + index, protocol = "tcp", rule_action = "allow", cidr_block = "0.0.0.0/0", from_port = 1000 + index, to_port = 1000 + index } }
    }
  }
  expect_failures = [var.nacl]
}

# V31
run "encryption_control_enforce_without_eigw_exclusion_fails" {
  command   = plan
  state_key = "ipv6_enabled"
  variables {
    ipv6               = { enabled = true }
    encryption_control = { create = true, mode = "enforce", internet_gateway_exclusion = true, nat_gateway_exclusion = true }
  }
  expect_failures = [var.encryption_control]
}

run "encryption_control_enforce_with_eigw_exclusion" {
  command   = plan
  state_key = "ipv6_enabled"
  variables {
    ipv6               = { enabled = true }
    encryption_control = { create = true, mode = "enforce", internet_gateway_exclusion = true, nat_gateway_exclusion = true, egress_only_internet_gateway_exclusion = true }
  }
  assert {
    condition     = aws_vpc_encryption_control.this[0].egress_only_internet_gateway_exclusion == "enable"
    error_message = "Enforce mode with the egress-only gateway exclusion passes."
  }
}

# Postcondition: the subnet numbering needs the Amazon-provided /56.
run "ipv6_vpc_block_not_slash56_fails" {
  command   = apply
  state_key = "ipv6_bad_block"

  variables {
    ipv6 = { enabled = true }
  }

  override_resource {
    target = aws_vpc.this
    values = {
      id                        = "vpc-0123456789abcdef0"
      arn                       = "arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"
      default_security_group_id = "sg-0123456789abcdef0"
      default_network_acl_id    = "acl-0123456789abcdef0"
      default_route_table_id    = "rtb-0123456789abcdef0"
      main_route_table_id       = "rtb-0123456789abcdef0"
      ipv6_cidr_block           = "2001:db8:1234:1a00::/64"
    }
  }

  expect_failures = [aws_vpc.this]
}
