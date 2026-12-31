variables {
  application = "shop"
  environment = "dev"
  name        = "hub"
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_ec2_transit_gateway" {
    defaults = {
      id  = "tgw-0123456789abcdef0"
      arn = "arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-0123456789abcdef0"
    }
  }

  mock_resource "aws_ec2_transit_gateway_route_table" {
    defaults = { id = "tgw-rtb-0123456789abcdef0" }
  }

  mock_resource "aws_ec2_transit_gateway_vpc_attachment_accepter" {
    defaults = { id = "tgw-attach-0aaaaaaaaaaaaaaaa" }
  }

  mock_resource "aws_ec2_transit_gateway_peering_attachment_accepter" {
    defaults = { id = "tgw-attach-0bbbbbbbbbbbbbbbb" }
  }

  mock_resource "aws_ec2_transit_gateway_peering_attachment" {
    defaults = { id = "tgw-attach-0cccccccccccccccc" }
  }

  mock_resource "aws_ec2_transit_gateway_metering_policy" {
    defaults = { transit_gateway_metering_policy_id = "tgw-mp-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_ec2_transit_gateway.this.auto_accept_shared_attachments == "disable" && aws_ec2_transit_gateway.this.default_route_table_association == "disable" && aws_ec2_transit_gateway.this.default_route_table_propagation == "disable"
    error_message = "New attachments must wait for the network team, and reach nothing by themselves."
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.dns_support == "enable" && aws_ec2_transit_gateway.this.vpn_ecmp_support == "enable" && aws_ec2_transit_gateway.this.security_group_referencing_support == "disable" && aws_ec2_transit_gateway.this.encryption_support == "disable" && aws_ec2_transit_gateway.this.multicast_support == "disable" && aws_ec2_transit_gateway.this.amazon_side_asn == 64512
    error_message = "The options must have the defaults of the README."
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.description == "shop-dev-hub" && aws_ec2_transit_gateway.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-hub", ManagedBy = "Terraform" })
    error_message = "The hub must have its name and tags."
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_route_table.this) + length(aws_ec2_transit_gateway_route_table_association.this) + length(aws_ec2_transit_gateway_route_table_propagation.this) + length(aws_ec2_transit_gateway_route.this) + length(aws_ec2_transit_gateway_prefix_list_reference.this) + length(aws_ec2_transit_gateway_vpc_attachment_accepter.this) + length(aws_ec2_transit_gateway_peering_attachment_accepter.this) + length(aws_ec2_transit_gateway_peering_attachment.this) + length(aws_ec2_transit_gateway_metering_policy.this) + length(aws_ec2_transit_gateway_metering_policy_entry.this) + length(aws_flow_log.this) + length(module.log_group) + length(module.flow_logs_role) + length(local.alarms) == 0
    error_message = "Nothing else may exist by default."
  }

  assert {
    condition     = output.id == "tgw-0123456789abcdef0" && output.arn == "arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-0123456789abcdef0" && output.asn == 64512 && length(output.route_table_ids) + length(output.peering_attachment_ids) + length(output.accepted_attachment_ids) + length(output.alarm_arns) == 0
    error_message = "The outputs must describe the hub."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "environment_prod_changes_only_the_name" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.tags["Name"] == "shop-prod-hub" && aws_ec2_transit_gateway.this.tags["Environment"] == "prod"
    error_message = "The environment must only change the name and the tag."
  }
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "application_space" {
  command = plan

  variables {
    application = "my shop"
  }

  expect_failures = [var.application]
}

run "name_empty" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "name_space" {
  command = plan

  variables {
    name = "my shop"
  }

  expect_failures = [var.name]
}

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%182s", ""), " ", "x")
  }

  assert {
    condition     = length(local.rendered_name) == 191
    error_message = "191 characters must be accepted."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%183s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "tags_merge" {
  command = plan

  variables {
    tags = { Team = "net", Name = "other" }
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-hub", ManagedBy = "Terraform", Team = "net" })
    error_message = "The four mandatory tags must win."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    tags = { for number in range(46) : "key-${number}" => "value" }
  }

  assert {
    condition     = length(aws_ec2_transit_gateway.this.tags) == 50
    error_message = "46 tags must be accepted."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for number in range(47) : "key-${number}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "a*b" = "x" }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    tags = { a = replace(format("%257s", ""), " ", "x") }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:team" = "x" }
  }

  expect_failures = [var.tags]
}

run "options" {
  command = plan

  variables {
    description                    = "Main hub"
    amazon_side_asn                = 4200000000
    auto_accept_shared_attachments = true
    dns_support                    = false
    vpn_ecmp_support               = false
    security_group_referencing     = true
    cidr_blocks                    = ["10.255.0.0/24", "2001:db8::/64"]
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.description == "Main hub" && aws_ec2_transit_gateway.this.amazon_side_asn == 4200000000 && aws_ec2_transit_gateway.this.auto_accept_shared_attachments == "enable" && aws_ec2_transit_gateway.this.dns_support == "disable" && aws_ec2_transit_gateway.this.vpn_ecmp_support == "disable" && aws_ec2_transit_gateway.this.security_group_referencing_support == "enable" && aws_ec2_transit_gateway.this.transit_gateway_cidr_blocks == toset(["10.255.0.0/24", "2001:db8::/64"])
    error_message = "Every option must reach the hub."
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.default_route_table_association == "disable" && aws_ec2_transit_gateway.this.default_route_table_propagation == "disable"
    error_message = "Automatic acceptance must not give access."
  }
}

run "encryption_support_on" {
  command = plan

  variables {
    encryption_support = true
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.encryption_support == "enable"
    error_message = "Encryption support must reach the hub."
  }
}

run "null_inputs" {
  command = plan

  variables {
    description                    = null
    amazon_side_asn                = null
    auto_accept_shared_attachments = null
    dns_support                    = null
    vpn_ecmp_support               = null
    security_group_referencing     = null
    encryption_support             = null
    cidr_blocks                    = null
    route_tables                   = null
    peerings                       = null
    routes                         = null
    prefix_list_routes             = null
    encryption                     = null
    kms_key_arn                    = null
    tags                           = null
    attachments                    = { orders = { id = "tgw-attach-0123456789abcdef0", type = null, accept = null, route_table = null, propagate_to = null } }
    metering                       = { create = null, middlebox_attachments = null, rules = null }
    flow_logs                      = { create = null, retention_in_days = null, role = null, managed_policy_arns = null, permissions_boundary_arn = null }
    alarms                         = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_route_table.this) + length(aws_ec2_transit_gateway_route_table_association.this) + length(aws_ec2_transit_gateway_route_table_propagation.this) + length(aws_ec2_transit_gateway_route.this) + length(aws_ec2_transit_gateway_prefix_list_reference.this) + length(aws_ec2_transit_gateway_vpc_attachment_accepter.this) + length(aws_ec2_transit_gateway_peering_attachment_accepter.this) + length(aws_ec2_transit_gateway_peering_attachment.this) + length(aws_ec2_transit_gateway_metering_policy.this) + length(aws_ec2_transit_gateway_metering_policy_entry.this) + length(aws_flow_log.this) == 0 && aws_ec2_transit_gateway.this.amazon_side_asn == 64512 && aws_ec2_transit_gateway.this.auto_accept_shared_attachments == "disable" && aws_ec2_transit_gateway.this.dns_support == "enable"
    error_message = "Null must behave like a value that is not set."
  }
}

run "asn_16_bit_low" {
  command = plan

  variables {
    amazon_side_asn = 64512
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.amazon_side_asn == 64512
    error_message = "The limits of AWS must be accepted."
  }
}

run "asn_16_bit_high" {
  command = plan

  variables {
    amazon_side_asn = 65534
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.amazon_side_asn == 65534
    error_message = "The limits of AWS must be accepted."
  }
}

run "asn_32_bit_low" {
  command = plan

  variables {
    amazon_side_asn = 4200000000
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.amazon_side_asn == 4200000000
    error_message = "The limits of AWS must be accepted."
  }
}

run "asn_32_bit_high" {
  command = plan

  variables {
    amazon_side_asn = 4294967294
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.amazon_side_asn == 4294967294
    error_message = "The limits of AWS must be accepted."
  }
}

run "asn_below_16_bit" {
  command = plan

  variables {
    amazon_side_asn = 64511
  }

  expect_failures = [var.amazon_side_asn]
}

run "asn_above_16_bit" {
  command = plan

  variables {
    amazon_side_asn = 65535
  }

  expect_failures = [var.amazon_side_asn]
}

run "asn_below_32_bit" {
  command = plan

  variables {
    amazon_side_asn = 4199999999
  }

  expect_failures = [var.amazon_side_asn]
}

run "asn_above_32_bit" {
  command = plan

  variables {
    amazon_side_asn = 4294967295
  }

  expect_failures = [var.amazon_side_asn]
}

run "asn_fraction" {
  command = plan

  variables {
    amazon_side_asn = 64512.5
  }

  expect_failures = [var.amazon_side_asn]
}

run "description_empty" {
  command = plan

  variables {
    description = ""
  }

  expect_failures = [var.description]
}

run "description_too_long" {
  command = plan

  variables {
    description = replace(format("%256s", ""), " ", "x")
  }

  expect_failures = [var.description]
}

run "encryption_with_security_group_referencing" {
  command = plan

  variables {
    encryption_support         = true
    security_group_referencing = true
  }

  expect_failures = [var.encryption_support]
}

run "cidr_blocks_five" {
  command = plan

  variables {
    cidr_blocks = ["10.1.0.0/24", "10.2.0.0/24", "10.3.0.0/24", "10.4.0.0/24", "10.5.0.0/24"]
  }

  assert {
    condition     = length(aws_ec2_transit_gateway.this.transit_gateway_cidr_blocks) == 5
    error_message = "Five ranges must be accepted."
  }
}

run "cidr_blocks_six" {
  command = plan

  variables {
    cidr_blocks = ["10.1.0.0/24", "10.2.0.0/24", "10.3.0.0/24", "10.4.0.0/24", "10.5.0.0/24", "10.6.0.0/24"]
  }

  expect_failures = [var.cidr_blocks]
}

run "cidr_blocks_too_small" {
  command = plan

  variables {
    cidr_blocks = ["10.1.0.0/25"]
  }

  expect_failures = [var.cidr_blocks]
}

run "cidr_blocks_ipv6_too_small" {
  command = plan

  variables {
    cidr_blocks = ["2001:db8::/65"]
  }

  expect_failures = [var.cidr_blocks]
}

run "cidr_blocks_link_local" {
  command = plan

  variables {
    cidr_blocks = ["169.254.0.0/24"]
  }

  expect_failures = [var.cidr_blocks]
}

run "cidr_blocks_not_a_network" {
  command = plan

  variables {
    cidr_blocks = ["10.1.0.1/24"]
  }

  expect_failures = [var.cidr_blocks]
}

run "cidr_blocks_no_range" {
  command = plan

  variables {
    cidr_blocks = ["hub"]
  }

  expect_failures = [var.cidr_blocks]
}

run "route_tables_bad_name" {
  command = plan

  variables {
    route_tables = ["Prod"]
  }

  expect_failures = [var.route_tables]
}

run "routing" {
  command = apply

  state_key = "routing"

  variables {
    route_tables = ["prod", "shared"]
    attachments = {
      orders  = { id = "tgw-attach-0123456789abcdef0", route_table = "prod", propagate_to = ["prod", "shared"] }
      berlin  = { id = "tgw-attach-0123456789abcdef1", type = "vpn", route_table = "shared" }
      waiting = { id = "tgw-attach-0123456789abcdef2" }
    }
    routes = {
      default = { route_table = "prod", cidr_block = "0.0.0.0/0", attachment = "berlin" }
      ipv6    = { route_table = "prod", cidr_block = "2001:db8::/32", attachment = "berlin" }
      blocked = { route_table = "shared", cidr_block = "192.168.0.0/16", blackhole = true }
    }
    prefix_list_routes = {
      partners = { route_table = "prod", prefix_list_id = "pl-0123456789abcdef0", attachment = "berlin" }
      old      = { route_table = "shared", prefix_list_id = "pl-0123456789abcdef0", blackhole = true }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway_route_table.this["prod"].tags["Name"] == "shop-dev-hub-prod" && aws_ec2_transit_gateway_route_table.this["prod"].transit_gateway_id == "tgw-0123456789abcdef0" && toset(keys(output.route_table_ids)) == toset(["prod", "shared"])
    error_message = "Each route table must exist, with its name."
  }

  assert {
    condition     = toset(keys(aws_ec2_transit_gateway_route_table_association.this)) == toset(["berlin", "orders"]) && aws_ec2_transit_gateway_route_table_association.this["orders"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef0"
    error_message = "Only attachments with a route_table may be associated."
  }

  assert {
    condition     = toset(keys(aws_ec2_transit_gateway_route_table_propagation.this)) == toset(["orders/prod", "orders/shared"]) && aws_ec2_transit_gateway_route_table_propagation.this["orders/shared"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef0"
    error_message = "propagate_to must make one propagation for each table."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route.this["default"].destination_cidr_block == "0.0.0.0/0" && aws_ec2_transit_gateway_route.this["default"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef1" && aws_ec2_transit_gateway_route.this["default"].blackhole == false && aws_ec2_transit_gateway_route.this["ipv6"].destination_cidr_block == "2001:db8::/32"
    error_message = "Routes must lead to their attachment."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route.this["blocked"].blackhole && aws_ec2_transit_gateway_route.this["blocked"].transit_gateway_attachment_id == null
    error_message = "A blackhole route must have no attachment."
  }

  assert {
    condition     = aws_ec2_transit_gateway_prefix_list_reference.this["partners"].prefix_list_id == "pl-0123456789abcdef0" && aws_ec2_transit_gateway_prefix_list_reference.this["partners"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef1" && aws_ec2_transit_gateway_prefix_list_reference.this["old"].blackhole
    error_message = "Prefix list routes must reach their table."
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_vpc_attachment_accepter.this) + length(aws_ec2_transit_gateway_peering_attachment_accepter.this) + length(output.accepted_attachment_ids) == 0
    error_message = "Nothing may be accepted without accept = true."
  }
}

run "routing_off" {
  command = apply

  state_key = "routing"

  assert {
    condition     = length(aws_ec2_transit_gateway_route_table.this) + length(aws_ec2_transit_gateway_route_table_association.this) + length(aws_ec2_transit_gateway_route_table_propagation.this) + length(aws_ec2_transit_gateway_route.this) + length(aws_ec2_transit_gateway_prefix_list_reference.this) + length(aws_ec2_transit_gateway_vpc_attachment_accepter.this) + length(aws_ec2_transit_gateway_peering_attachment_accepter.this) + length(aws_ec2_transit_gateway_peering_attachment.this) + length(aws_ec2_transit_gateway_metering_policy.this) + length(aws_ec2_transit_gateway_metering_policy_entry.this) + length(aws_flow_log.this) == 0 && output.id == "tgw-0123456789abcdef0"
    error_message = "Without entries all routing must go, and the hub must stay."
  }
}

run "accept" {
  command = apply

  state_key = "accept"

  variables {
    route_tables = ["prod", "shared"]
    attachments = {
      orders  = { id = "tgw-attach-0123456789abcdef0", accept = true, route_table = "prod", propagate_to = ["shared"] }
      ireland = { id = "tgw-attach-0123456789abcdef1", type = "peering", accept = true, route_table = "shared" }
    }
    routes = {
      ireland = { route_table = "prod", cidr_block = "10.64.0.0/12", attachment = "ireland" }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment_accepter.this["orders"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef0" && aws_ec2_transit_gateway_vpc_attachment_accepter.this["orders"].tags["Name"] == "shop-dev-hub-orders" && length(aws_ec2_transit_gateway_vpc_attachment_accepter.this) == 1
    error_message = "A VPC attachment must be accepted, with its name."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment_accepter.this["orders"].transit_gateway_default_route_table_association == false && aws_ec2_transit_gateway_vpc_attachment_accepter.this["orders"].transit_gateway_default_route_table_propagation == false
    error_message = "The hub has no default route table, so both must be false."
  }

  assert {
    condition     = aws_ec2_transit_gateway_peering_attachment_accepter.this["ireland"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef1" && length(aws_ec2_transit_gateway_peering_attachment_accepter.this) == 1
    error_message = "A peering must be accepted."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route_table_association.this["orders"].transit_gateway_attachment_id == "tgw-attach-0aaaaaaaaaaaaaaaa" && aws_ec2_transit_gateway_route_table_propagation.this["orders/shared"].transit_gateway_attachment_id == "tgw-attach-0aaaaaaaaaaaaaaaa" && aws_ec2_transit_gateway_route.this["ireland"].transit_gateway_attachment_id == "tgw-attach-0bbbbbbbbbbbbbbbb"
    error_message = "Routing must wait until the attachment is accepted."
  }

  assert {
    condition     = output.accepted_attachment_ids == tomap({ orders = "tgw-attach-0aaaaaaaaaaaaaaaa", ireland = "tgw-attach-0bbbbbbbbbbbbbbbb" })
    error_message = "The other hub needs the accepted IDs."
  }
}

run "accept_off" {
  command = apply

  state_key = "accept"

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { orders = { id = "tgw-attach-0123456789abcdef0", route_table = "prod" } }
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_vpc_attachment_accepter.this) + length(aws_ec2_transit_gateway_peering_attachment_accepter.this) == 0 && aws_ec2_transit_gateway_route_table_association.this["orders"].transit_gateway_attachment_id == "tgw-attach-0123456789abcdef0"
    error_message = "accept can go after the acceptance, and the routing must stay."
  }
}

run "attachments_bad_key" {
  command = plan

  variables {
    attachments = { Orders = { id = "tgw-attach-0123456789abcdef0" } }
  }

  expect_failures = [var.attachments]
}

run "attachments_null" {
  command = plan

  variables {
    attachments = { orders = null }
  }

  expect_failures = [var.attachments]
}

run "attachments_bad_id" {
  command = plan

  variables {
    attachments = { orders = { id = "vpc-0123456789abcdef0" } }
  }

  expect_failures = [var.attachments]
}

run "attachments_same_id" {
  command = plan

  variables {
    attachments = { a = { id = "tgw-attach-0123456789abcdef0" }, b = { id = "tgw-attach-0123456789abcdef0" } }
  }

  expect_failures = [var.attachments]
}

run "attachments_bad_type" {
  command = plan

  variables {
    attachments = { orders = { id = "tgw-attach-0123456789abcdef0", type = "connect" } }
  }

  expect_failures = [var.attachments]
}

run "attachments_accept_vpn" {
  command = plan

  variables {
    attachments = { berlin = { id = "tgw-attach-0123456789abcdef0", type = "vpn", accept = true } }
  }

  expect_failures = [var.attachments]
}

run "attachments_unknown_route_table" {
  command = plan

  variables {
    attachments = { orders = { id = "tgw-attach-0123456789abcdef0", route_table = "prod" } }
  }

  expect_failures = [var.attachments]
}

run "attachments_unknown_propagation" {
  command = plan

  variables {
    attachments = { orders = { id = "tgw-attach-0123456789abcdef0", propagate_to = ["prod"] } }
  }

  expect_failures = [var.attachments]
}

run "attachments_propagate_peering" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { a = { id = "tgw-attach-0123456789abcdef0", type = "peering", propagate_to = ["prod"] } }
  }

  expect_failures = [var.attachments]
}

run "attachments_propagate_network_function" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { a = { id = "tgw-attach-0123456789abcdef0", type = "network-function", propagate_to = ["prod"] } }
  }

  expect_failures = [var.attachments]
}

run "attachments_client_vpn_without_cidr_blocks" {
  command = plan

  variables {
    attachments = { staff = { id = "tgw-attach-0123456789abcdef0", type = "client-vpn" } }
  }

  expect_failures = [var.attachments]
}

run "attachments_client_vpn" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    cidr_blocks  = ["10.255.0.0/24"]
    attachments  = { staff = { id = "tgw-attach-0123456789abcdef0", type = "client-vpn", route_table = "prod", propagate_to = ["shared"] } }
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_route_table_propagation.this) == 1
    error_message = "Client VPN must work with cidr_blocks."
  }
}

run "attachments_encryption_peering" {
  command = plan

  variables {
    encryption_support = true
    cidr_blocks        = ["10.255.0.0/24"]
    attachments        = { a = { id = "tgw-attach-0123456789abcdef0", type = "peering" } }
  }

  expect_failures = [var.attachments]
}

run "attachments_encryption_client_vpn" {
  command = plan

  variables {
    encryption_support = true
    cidr_blocks        = ["10.255.0.0/24"]
    attachments        = { a = { id = "tgw-attach-0123456789abcdef0", type = "client-vpn" } }
  }

  expect_failures = [var.attachments]
}

run "attachments_encryption_vpn_concentrator" {
  command = plan

  variables {
    encryption_support = true
    cidr_blocks        = ["10.255.0.0/24"]
    attachments        = { a = { id = "tgw-attach-0123456789abcdef0", type = "vpn-concentrator" } }
  }

  expect_failures = [var.attachments]
}

run "attachments_encryption_network_function" {
  command = plan

  variables {
    encryption_support = true
    cidr_blocks        = ["10.255.0.0/24"]
    attachments        = { a = { id = "tgw-attach-0123456789abcdef0", type = "network-function" } }
  }

  expect_failures = [var.attachments]
}

run "attachments_encryption_allowed" {
  command = plan

  variables {
    encryption_support = true
    attachments = {
      a = { id = "tgw-attach-0123456789abcdef0", type = "vpc" }
      b = { id = "tgw-attach-0123456789abcdef1", type = "vpn" }
      c = { id = "tgw-attach-0123456789abcdef2", type = "direct-connect-gateway" }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.encryption_support == "enable"
    error_message = "VPC, VPN and Direct Connect must work with encryption_support."
  }
}

run "peerings" {
  command = apply

  state_key = "peerings"

  variables {
    peerings = { ireland = { transit_gateway_id = "tgw-0fedcba9876543210", region = "eu-west-1", account_id = "444455556666" } }
  }

  assert {
    condition     = aws_ec2_transit_gateway_peering_attachment.this["ireland"].peer_transit_gateway_id == "tgw-0fedcba9876543210" && aws_ec2_transit_gateway_peering_attachment.this["ireland"].peer_region == "eu-west-1" && aws_ec2_transit_gateway_peering_attachment.this["ireland"].peer_account_id == "444455556666" && aws_ec2_transit_gateway_peering_attachment.this["ireland"].transit_gateway_id == "tgw-0123456789abcdef0" && aws_ec2_transit_gateway_peering_attachment.this["ireland"].tags["Name"] == "shop-dev-hub-ireland"
    error_message = "The peering must name the other hub."
  }

  assert {
    condition     = output.peering_attachment_ids == tomap({ ireland = "tgw-attach-0cccccccccccccccc" })
    error_message = "The other hub needs the ID of the peering."
  }
}

run "peerings_off" {
  command = apply

  state_key = "peerings"

  assert {
    condition     = length(aws_ec2_transit_gateway_peering_attachment.this) == 0 && output.id == "tgw-0123456789abcdef0"
    error_message = "Without entries the peering must go, and the hub must stay."
  }
}

run "peerings_bad_key" {
  command = plan

  variables {
    peerings = { Ireland = { transit_gateway_id = "tgw-0fedcba9876543210", region = "eu-west-1" } }
  }

  expect_failures = [var.peerings]
}

run "peerings_null" {
  command = plan

  variables {
    peerings = { ireland = null }
  }

  expect_failures = [var.peerings]
}

run "peerings_bad_id" {
  command = plan

  variables {
    peerings = { ireland = { transit_gateway_id = "hub", region = "eu-west-1" } }
  }

  expect_failures = [var.peerings]
}

run "peerings_bad_region" {
  command = plan

  variables {
    peerings = { ireland = { transit_gateway_id = "tgw-0fedcba9876543210", region = "Ireland" } }
  }

  expect_failures = [var.peerings]
}

run "peerings_bad_account" {
  command = plan

  variables {
    peerings = { ireland = { transit_gateway_id = "tgw-0fedcba9876543210", region = "eu-west-1", account_id = "4444" } }
  }

  expect_failures = [var.peerings]
}

run "peerings_same_hub" {
  command = plan

  variables {
    peerings = { a = { transit_gateway_id = "tgw-0fedcba9876543210", region = "eu-west-1" }, b = { transit_gateway_id = "tgw-0fedcba9876543210", region = "eu-west-1" } }
  }

  expect_failures = [var.peerings]
}

run "peerings_with_encryption" {
  command = plan

  variables {
    encryption_support = true
    peerings           = { ireland = { transit_gateway_id = "tgw-0fedcba9876543210", region = "eu-west-1" } }
  }

  expect_failures = [var.peerings]
}

run "routes_bad_key" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    routes       = { Default = { route_table = "prod", cidr_block = "10.0.0.0/8", attachment = "orders" } }
  }

  expect_failures = [var.routes]
}

run "routes_null" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    routes       = { default = null }
  }

  expect_failures = [var.routes]
}

run "routes_unknown_table" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    routes       = { default = { route_table = "dev", cidr_block = "10.0.0.0/8", attachment = "orders" } }
  }

  expect_failures = [var.routes]
}

run "routes_bad_range" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    routes       = { default = { route_table = "prod", cidr_block = "10.0.0.1/8", attachment = "orders" } }
  }

  expect_failures = [var.routes]
}

run "routes_no_range" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    routes       = { default = { route_table = "prod", cidr_block = "berlin", attachment = "orders" } }
  }

  expect_failures = [var.routes]
}

run "routes_long_ipv6" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    routes       = { default = { route_table = "prod", cidr_block = "2001:0db8::/32", attachment = "orders" } }
  }

  expect_failures = [var.routes]
}

run "routes_no_target" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    routes       = { default = { route_table = "prod", cidr_block = "10.0.0.0/8" } }
  }

  expect_failures = [var.routes]
}

run "routes_two_targets" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    routes       = { default = { route_table = "prod", cidr_block = "10.0.0.0/8", attachment = "orders", blackhole = true } }
  }

  expect_failures = [var.routes]
}

run "routes_unknown_attachment" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    routes       = { default = { route_table = "prod", cidr_block = "10.0.0.0/8", attachment = "billing" } }
  }

  expect_failures = [var.routes]
}

run "routes_twice" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    routes = {
      a = { route_table = "prod", cidr_block = "10.0.0.0/8", attachment = "orders" }
      b = { route_table = "prod", cidr_block = "10.0.0.0/8", blackhole = true }
    }
  }

  expect_failures = [var.routes]
}

run "prefix_list_routes_bad_key" {
  command = plan

  variables {
    route_tables       = ["prod", "shared"]
    attachments        = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    prefix_list_routes = { Default = { route_table = "prod", prefix_list_id = "pl-0123456789abcdef0", attachment = "orders" } }
  }

  expect_failures = [var.prefix_list_routes]
}

run "prefix_list_routes_null" {
  command = plan

  variables {
    route_tables       = ["prod", "shared"]
    attachments        = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    prefix_list_routes = { default = null }
  }

  expect_failures = [var.prefix_list_routes]
}

run "prefix_list_routes_unknown_table" {
  command = plan

  variables {
    route_tables       = ["prod", "shared"]
    attachments        = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    prefix_list_routes = { default = { route_table = "dev", prefix_list_id = "pl-0123456789abcdef0", attachment = "orders" } }
  }

  expect_failures = [var.prefix_list_routes]
}

run "prefix_list_routes_bad_id" {
  command = plan

  variables {
    route_tables       = ["prod", "shared"]
    attachments        = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    prefix_list_routes = { default = { route_table = "prod", prefix_list_id = "10.0.0.0/8", attachment = "orders" } }
  }

  expect_failures = [var.prefix_list_routes]
}

run "prefix_list_routes_no_target" {
  command = plan

  variables {
    route_tables       = ["prod", "shared"]
    attachments        = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    prefix_list_routes = { default = { route_table = "prod", prefix_list_id = "pl-0123456789abcdef0" } }
  }

  expect_failures = [var.prefix_list_routes]
}

run "prefix_list_routes_two_targets" {
  command = plan

  variables {
    route_tables       = ["prod", "shared"]
    attachments        = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    prefix_list_routes = { default = { route_table = "prod", prefix_list_id = "pl-0123456789abcdef0", attachment = "orders", blackhole = true } }
  }

  expect_failures = [var.prefix_list_routes]
}

run "prefix_list_routes_unknown_attachment" {
  command = plan

  variables {
    route_tables       = ["prod", "shared"]
    attachments        = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    prefix_list_routes = { default = { route_table = "prod", prefix_list_id = "pl-0123456789abcdef0", attachment = "billing" } }
  }

  expect_failures = [var.prefix_list_routes]
}

run "prefix_list_routes_twice" {
  command = plan

  variables {
    route_tables = ["prod", "shared"]
    attachments  = { orders = { id = "tgw-attach-0123456789abcdef0" } }
    prefix_list_routes = {
      a = { route_table = "prod", prefix_list_id = "pl-0123456789abcdef0", attachment = "orders" }
      b = { route_table = "prod", prefix_list_id = "pl-0123456789abcdef0", blackhole = true }
    }
  }

  expect_failures = [var.prefix_list_routes]
}

run "metering" {
  command = apply

  state_key = "metering"

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = {
      create                = true
      middlebox_attachments = ["firewall"]
      rules = {
        first  = { number = 1, charge = "source-attachment-owner" }
        types  = { number = 100, charge = "destination-attachment-owner", source_type = "vpn", destination_type = "vpc" }
        single = { number = 32766, charge = "transit-gateway-owner", source_attachment = "berlin", source_cidr_block = "192.168.0.0/16", source_ports = "1024-65535", destination_attachment = "orders", destination_cidr_block = "2001:db8::/32", destination_ports = "443", protocol = 6 }
      }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway_metering_policy.this[0].transit_gateway_id == "tgw-0123456789abcdef0" && aws_ec2_transit_gateway_metering_policy.this[0].middlebox_attachment_ids == toset(["tgw-attach-0123456789abcdef1"]) && aws_ec2_transit_gateway_metering_policy.this[0].tags["Name"] == "shop-dev-hub"
    error_message = "The policy must belong to the hub."
  }

  assert {
    condition     = aws_ec2_transit_gateway_metering_policy_entry.this["types"].transit_gateway_metering_policy_id == "tgw-mp-0123456789abcdef0" && aws_ec2_transit_gateway_metering_policy_entry.this["types"].policy_rule_number == 100 && aws_ec2_transit_gateway_metering_policy_entry.this["types"].metered_account == "destination-attachment-owner" && aws_ec2_transit_gateway_metering_policy_entry.this["types"].source_transit_gateway_attachment_type == "vpn" && aws_ec2_transit_gateway_metering_policy_entry.this["types"].destination_transit_gateway_attachment_type == "vpc"
    error_message = "A rule by type must reach AWS."
  }

  assert {
    condition     = aws_ec2_transit_gateway_metering_policy_entry.this["single"].source_transit_gateway_attachment_id == "tgw-attach-0123456789abcdef2" && aws_ec2_transit_gateway_metering_policy_entry.this["single"].destination_transit_gateway_attachment_id == "tgw-attach-0123456789abcdef0" && aws_ec2_transit_gateway_metering_policy_entry.this["single"].source_cidr_block == "192.168.0.0/16" && aws_ec2_transit_gateway_metering_policy_entry.this["single"].destination_cidr_block == "2001:db8::/32" && aws_ec2_transit_gateway_metering_policy_entry.this["single"].source_port_range == "1024-65535" && aws_ec2_transit_gateway_metering_policy_entry.this["single"].destination_port_range == "443" && aws_ec2_transit_gateway_metering_policy_entry.this["single"].protocol == "6"
    error_message = "Every field of a rule must reach AWS."
  }
}

run "metering_off" {
  command = apply

  state_key = "metering"

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_metering_policy.this) + length(aws_ec2_transit_gateway_metering_policy_entry.this) == 0 && output.id == "tgw-0123456789abcdef0"
    error_message = "Metering must go, and the hub must stay."
  }
}

run "metering_middlebox_at_limit" {
  command = plan

  variables {
    attachments = { for number in range(10) : "vpc-${number}" => { id = "tgw-attach-0000000000000000${number}" } }
    metering    = { create = true, middlebox_attachments = [for number in range(10) : "vpc-${number}"] }
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_metering_policy.this[0].middlebox_attachment_ids) == 10
    error_message = "Ten middleboxes must be accepted."
  }
}

run "metering_middlebox_too_many" {
  command = plan

  variables {
    attachments = { for number in range(11) : "vpc-${number}" => { id = format("tgw-attach-%017d", number) } }
    metering    = { create = true, middlebox_attachments = [for number in range(11) : "vpc-${number}"] }
  }

  expect_failures = [var.metering]
}

run "metering_middlebox_unknown" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, middlebox_attachments = ["billing"] }
  }

  expect_failures = [var.metering]
}

run "metering_middlebox_bad_type" {
  command = plan

  variables {
    attachments = { peer = { id = "tgw-attach-0123456789abcdef0", type = "peering" } }
    metering    = { create = true, middlebox_attachments = ["peer"] }
  }

  expect_failures = [var.metering]
}

run "metering_rules_without_create" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { rules = { rule = { number = 1, charge = "source-attachment-owner" } } }
  }

  expect_failures = [var.metering]
}

run "metering_rules_at_limit" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { for number in range(1, 51) : "rule-${number}" => { number = number, charge = "source-attachment-owner" } } }
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_metering_policy_entry.this) == 50
    error_message = "50 rules must be accepted."
  }
}

run "metering_rules_too_many" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { for number in range(1, 52) : "rule-${number}" => { number = number, charge = "source-attachment-owner" } } }
  }

  expect_failures = [var.metering]
}

run "metering_bad_key" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { Rule = { number = 1, charge = "source-attachment-owner" } } }
  }

  expect_failures = [var.metering]
}

run "metering_null" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = null } }
  }

  expect_failures = [var.metering]
}

run "metering_number_zero" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = { number = 0, charge = "source-attachment-owner" } } }
  }

  expect_failures = [var.metering]
}

run "metering_number_too_high" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = { number = 32767, charge = "source-attachment-owner" } } }
  }

  expect_failures = [var.metering]
}

run "metering_number_fraction" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = { number = 1.5, charge = "source-attachment-owner" } } }
  }

  expect_failures = [var.metering]
}

run "metering_same_number" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = {
      create = true
      rules = {
        a = { number = 1, charge = "source-attachment-owner" }
        b = { number = 1, charge = "transit-gateway-owner" }
      }
    }
  }

  expect_failures = [var.metering]
}

run "metering_bad_charge" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = { number = 1, charge = "network-team" } } }
  }

  expect_failures = [var.metering]
}

run "metering_bad_type" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = { number = 1, charge = "source-attachment-owner", source_type = "connect" } } }
  }

  expect_failures = [var.metering]
}

run "metering_unknown_attachment" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = { number = 1, charge = "source-attachment-owner", source_attachment = "billing" } } }
  }

  expect_failures = [var.metering]
}

run "metering_attachment_and_type" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = { number = 1, charge = "source-attachment-owner", destination_attachment = "orders", destination_type = "vpc" } } }
  }

  expect_failures = [var.metering]
}

run "metering_bad_range" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = { number = 1, charge = "source-attachment-owner", source_cidr_block = "10.0.0.1/8" } } }
  }

  expect_failures = [var.metering]
}

run "metering_bad_ports" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = { number = 1, charge = "source-attachment-owner", source_ports = "https" } } }
  }

  expect_failures = [var.metering]
}

run "metering_ports_too_high" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = { number = 1, charge = "source-attachment-owner", destination_ports = "65536" } } }
  }

  expect_failures = [var.metering]
}

run "metering_ports_reversed" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = { number = 1, charge = "source-attachment-owner", destination_ports = "443-80" } } }
  }

  expect_failures = [var.metering]
}

run "metering_bad_protocol" {
  command = plan

  variables {
    attachments = {
      orders   = { id = "tgw-attach-0123456789abcdef0" }
      firewall = { id = "tgw-attach-0123456789abcdef1" }
      berlin   = { id = "tgw-attach-0123456789abcdef2", type = "vpn" }
    }
    metering = { create = true, rules = { rule = { number = 1, charge = "source-attachment-owner", protocol = 256 } } }
  }

  expect_failures = [var.metering]
}

run "flow_logs" {
  command = apply

  state_key = "flow-logs"

  variables {
    flow_logs   = { create = true }
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  assert {
    condition     = aws_flow_log.this[0].transit_gateway_id == "tgw-0123456789abcdef0" && aws_flow_log.this[0].log_destination_type == "cloud-watch-logs" && aws_flow_log.this[0].max_aggregation_interval == 60 && aws_flow_log.this[0].tags["Name"] == "shop-dev-hub-flow-logs"
    error_message = "The flow log must cover the whole hub, with the interval that AWS needs."
  }

  assert {
    condition     = aws_flow_log.this[0].log_destination == module.log_group[0].arn && aws_flow_log.this[0].iam_role_arn == module.flow_logs_role[0].arn && module.log_group[0].name == "/aws/transit-gateway/shop-dev-hub/flow-logs"
    error_message = "The flow log must use the log group and the role of the module."
  }

  assert {
    condition     = var.flow_logs.retention_in_days == 3
    error_message = "Logs must stay 3 days by default."
  }
}

run "flow_logs_off" {
  command = apply

  state_key = "flow-logs"

  assert {
    condition     = length(aws_flow_log.this) + length(module.log_group) + length(module.flow_logs_role) == 0 && output.id == "tgw-0123456789abcdef0"
    error_message = "The flow logs must go, and the hub must stay."
  }
}

run "flow_logs_policy" {
  command = plan

  assert {
    condition     = toset(local.flow_logs_statements.Write.actions) == toset(["logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"]) && toset(local.flow_logs_statements.Write.resources) == toset(["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/transit-gateway/shop-dev-hub/flow-logs", "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/transit-gateway/shop-dev-hub/flow-logs:*"])
    error_message = "The role may write only to this log group."
  }

  assert {
    condition     = local.flow_logs_statements.List.actions == ["logs:DescribeLogGroups"] && local.flow_log_arn == "arn:aws:ec2:eu-west-1:111122223333:vpc-flow-log/*"
    error_message = "The role may only list the other log groups, and only flow logs of this account may use it."
  }
}

run "flow_logs_own_role" {
  command = plan

  variables {
    flow_logs  = { create = true, retention_in_days = 0, role = { arn = "arn:aws:iam::111122223333:role/flow-logs" } }
    encryption = "aws_key"
  }

  assert {
    condition     = length(module.flow_logs_role) == 0 && aws_flow_log.this[0].iam_role_arn == "arn:aws:iam::111122223333:role/flow-logs"
    error_message = "With an own role the module must create none."
  }
}

run "flow_logs_role_options" {
  command = plan

  variables {
    encryption = "aws_key"
    flow_logs = {
      create                   = true
      managed_policy_arns      = ["arn:aws:iam::111122223333:policy/extra"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    }
  }

  assert {
    condition     = length(module.flow_logs_role) == 1
    error_message = "The role must take more policies and a boundary."
  }
}

run "flow_logs_bad_retention" {
  command = plan

  variables {
    flow_logs = { retention_in_days = 4 }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_bad_role" {
  command = plan

  variables {
    flow_logs = { role = { arn = "flow-logs" } }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_role_with_boundary" {
  command = plan

  variables {
    flow_logs = { role = { arn = "arn:aws:iam::111122223333:role/flow-logs" }, permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_role_with_policies" {
  command = plan

  variables {
    flow_logs = { role = { arn = "arn:aws:iam::111122223333:role/flow-logs" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"] }
  }

  expect_failures = [var.flow_logs]
}

run "encryption_unknown" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "kms_key_missing" {
  command = plan

  variables {
    flow_logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_without_flow_logs" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_with_aws_key" {
  command = plan

  variables {
    flow_logs   = { create = true }
    encryption  = "aws_key"
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_alias" {
  command = plan

  variables {
    flow_logs   = { create = true }
    kms_key_arn = "alias/logs"
  }

  expect_failures = [var.kms_key_arn]
}

run "china_partition" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  assert {
    condition     = startswith(local.log_group_arn, "arn:aws-cn:logs:") && startswith(local.flow_log_arn, "arn:aws-cn:ec2:") && startswith(local.flow_logs_statements.List.resources[0], "arn:aws-cn:logs:")
    error_message = "The ARNs must have the partition of the provider."
  }
}

run "alarms" {
  command = apply

  state_key = "alarms"

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts"
      disabled      = ["bytes_in"]
      thresholds    = { packets_dropped_no_route = 0, packets_dropped_blackhole = 50, packets_dropped_ttl_expired = 10, bytes_in = 1000 }
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["packets_dropped_no_route", "packets_dropped_blackhole", "packets_dropped_ttl_expired"])
    error_message = "Every alarm with a threshold must exist, except disabled ones."
  }

  assert {
    condition     = local.alarms["packets_dropped_no_route"].metric_name == "PacketDropCountNoRoute" && local.alarms["packets_dropped_blackhole"].metric_name == "PacketDropCountBlackhole" && local.alarms["packets_dropped_ttl_expired"].metric_name == "PacketDropCountTTLExpired" && local.alarms["packets_dropped_blackhole"].threshold == 50 && local.alarms["packets_dropped_no_route"].threshold == 0
    error_message = "Each alarm must watch its metric, with the threshold of the caller."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.namespace == "AWS/TransitGateway" && alarm.dimensions.TransitGateway == "tgw-0123456789abcdef0" && alarm.statistic == "Sum" && alarm.period == 300])
    error_message = "The alarms must watch only this hub."
  }
}

run "alarms_bytes_in" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { bytes_in = 1000 } }
  }

  assert {
    condition     = keys(local.alarms) == ["bytes_in"] && local.alarms["bytes_in"].metric_name == "BytesIn"
    error_message = "Only alarms with a threshold may exist."
  }
}

run "alarms_off" {
  command = apply

  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0 && output.id == "tgw-0123456789abcdef0"
    error_message = "The alarms must go, and the hub must stay."
  }
}

run "alarms_unknown_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { packets = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled" {
  command = plan

  variables {
    alarms = { disabled = ["packets"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_negative" {
  command = plan

  variables {
    alarms = { thresholds = { bytes_in = -1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_without_threshold" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [var.alarms]
}

run "alarms_bad_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }

  expect_failures = [var.alarms]
}
