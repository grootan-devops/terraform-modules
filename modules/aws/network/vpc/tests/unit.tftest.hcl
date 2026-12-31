variables {
  application = "shop"
  environment = "dev"
  name        = "net"
  cidr_block  = "10.20.0.0/16"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"

  subnets = {
    public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
    app      = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } }
    database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
  }
}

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

  mock_data "aws_availability_zones" {
    defaults = { names = ["us-east-1a", "us-east-1b", "us-east-1c"] }
  }

  mock_data "aws_eip" {
    defaults = { public_ip = "203.0.113.9" }
  }

  mock_data "aws_vpc_endpoint_service" {
    defaults = { service_name = "com.amazonaws.us-east-1.mocked" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_vpc" {
    defaults = {
      id                        = "vpc-0123456789abcdef0"
      arn                       = "arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"
      ipv6_cidr_block           = "2001:db8:1234:1a00::/56"
      default_network_acl_id    = "acl-0123456789abcdef0"
      default_route_table_id    = "rtb-0123456789abcdef0"
      default_security_group_id = "sg-0123456789abcdef0"
    }
  }

  mock_resource "aws_default_security_group" {
    defaults = { id = "sg-0123456789abcdef0" }
  }

  mock_resource "aws_nat_gateway" {
    defaults = { id = "nat-0123456789abcdef0" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/vpc/shop-dev-net/flow-logs" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_availability_zones" {
    defaults = { names = ["cn-north-1a"] }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws-cn:kms:cn-north-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_vpc" {
    defaults = { arn = "arn:aws-cn:ec2:cn-north-1:111122223333:vpc/vpc-0123456789abcdef0" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws-cn:logs:cn-north-1:111122223333:log-group:/aws/vpc/shop-dev-net/flow-logs" }
  }
}

run "defaults_network" {
  command = apply

  assert {
    condition     = aws_vpc.this.cidr_block == "10.20.0.0/16" && aws_vpc.this.enable_dns_support && aws_vpc.this.enable_dns_hostnames && !aws_vpc.this.enable_network_address_usage_metrics && aws_vpc.this.ipv4_ipam_pool_id == null && aws_vpc.this.assign_generated_ipv6_cidr_block == null
    error_message = "The VPC must have DNS on, and IPAM, IPv6 and usage metrics off."
  }

  assert {
    condition     = aws_vpc.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-net", ManagedBy = "Terraform" })
    error_message = "The VPC must have the governance tags."
  }

  assert {
    condition     = toset(keys(aws_subnet.this)) == toset(["public/us-east-1a", "public/us-east-1b", "app/us-east-1a", "app/us-east-1b", "database/us-east-1a", "database/us-east-1b"])
    error_message = "Each subnet must be keyed by tier and zone."
  }

  assert {
    condition     = aws_subnet.this["app/us-east-1b"].cidr_block == "10.20.32.0/20" && aws_subnet.this["app/us-east-1b"].availability_zone == "us-east-1b" && aws_subnet.this["app/us-east-1b"].tags["Name"] == "shop-dev-net-app-us-east-1b"
    error_message = "A subnet must have the range, the zone and the name of its entry."
  }

  assert {
    condition     = alltrue([for subnet in aws_subnet.this : !subnet.map_public_ip_on_launch && !subnet.assign_ipv6_address_on_creation && subnet.private_dns_hostname_type_on_launch == "ip-name" && !subnet.enable_resource_name_dns_a_record_on_launch && !subnet.enable_resource_name_dns_aaaa_record_on_launch])
    error_message = "No subnet may give addresses by itself, also not a public one."
  }

  assert {
    condition     = toset(keys(aws_route_table.this)) == toset(["public", "app", "database"]) && length(aws_route_table_association.this) == 6 && aws_route_table_association.this["app/us-east-1b"].route_table_id == aws_route_table.this["app"].id
    error_message = "Each tier must have one route table, used by all of its subnets."
  }

  assert {
    condition     = toset(keys(aws_route.internet)) == toset(["public"]) && aws_route.internet["public"].destination_cidr_block == "0.0.0.0/0" && aws_route.internet["public"].gateway_id == aws_internet_gateway.this[0].id
    error_message = "Only the public tier may have a route to the internet gateway."
  }

  assert {
    condition     = length(aws_nat_gateway.this) + length(aws_eip.nat) + length(aws_route.nat) + length(aws_egress_only_internet_gateway.this) + length(aws_route.internet_ipv6) + length(aws_route.egress_only_ipv6) == 0
    error_message = "NAT and IPv6 must be off by default."
  }

  assert {
    condition     = length(aws_vpc_ipv4_cidr_block_association.this) + length(aws_ec2_subnet_cidr_reservation.this) + length(aws_vpc_endpoint.gateway) + length(aws_vpc_dhcp_options.this) + length(aws_vpc_dhcp_options_association.this) + length(aws_vpc_encryption_control.this) + length(aws_vpc_block_public_access_exclusion.vpc) + length(aws_vpc_block_public_access_exclusion.subnet) + length(output.alarm_arns) == 0
    error_message = "Every other option must be off by default."
  }
}

run "defaults_security" {
  command = apply

  assert {
    condition     = length(aws_default_security_group.this.ingress) == 0 && length(aws_default_security_group.this.egress) == 0
    error_message = "The default security group must have no rules."
  }

  assert {
    condition     = aws_default_network_acl.this.default_network_acl_id == "acl-0123456789abcdef0" && length(aws_default_network_acl.this.ingress) == 0 && length(aws_default_network_acl.this.egress) == 0
    error_message = "The default network ACL must have no rules."
  }

  assert {
    condition     = aws_default_route_table.this.default_route_table_id == "rtb-0123456789abcdef0" && length(aws_default_route_table.this.route) == 0
    error_message = "The default route table must have no routes."
  }

  assert {
    condition = toset(keys(aws_network_acl.this)) == toset(["public", "app", "database"]) && alltrue(flatten([
      for acl in aws_network_acl.this : [
        for rules in [acl.ingress, acl.egress] :
        length(rules) == 1 && one(rules).rule_no == 100 && one(rules).action == "allow" && one(rules).protocol == "-1" && one(rules).cidr_block == "0.0.0.0/0"
      ]
    ]))
    error_message = "Every tier must allow everything in and out, with one rule and no deny."
  }

  assert {
    condition     = aws_network_acl.this["app"].subnet_ids == toset([aws_subnet.this["app/us-east-1a"].id, aws_subnet.this["app/us-east-1b"].id])
    error_message = "A network ACL must have all subnets of its tier."
  }

  assert {
    condition     = toset(keys(aws_flow_log.this)) == toset(["cloudwatch"]) && length(aws_flow_log.nat) == 0 && aws_flow_log.this["cloudwatch"].vpc_id == aws_vpc.this.id && aws_flow_log.this["cloudwatch"].traffic_type == "ALL" && aws_flow_log.this["cloudwatch"].max_aggregation_interval == 600 && aws_flow_log.this["cloudwatch"].log_destination_type == "cloud-watch-logs"
    error_message = "Flow logs of all traffic must go to CloudWatch Logs."
  }

  assert {
    condition     = aws_flow_log.this["cloudwatch"].log_destination == module.flow_log_group[0].arn && aws_flow_log.this["cloudwatch"].iam_role_arn == module.flow_log_role[0].arn && length(module.flow_log_firehose_role) == 0
    error_message = "The flow log must use the log group and the role of the module."
  }

  assert {
    condition     = var.flow_logs.cloudwatch.retention_in_days == 3 && module.flow_log_group[0].kms_key_arn == var.kms_key_arn && output.flow_log_group_name == "/aws/vpc/shop-dev-net/flow-logs"
    error_message = "The log group must keep logs for 3 days and use the key of the caller."
  }

  assert {
    condition = local.flow_log_role_trust == {
      "vpc-flow-logs.amazonaws.com" = { source_accounts = ["111122223333"], source_arns = ["arn:aws:ec2:us-east-1:111122223333:vpc-flow-log/*"] }
    }
    error_message = "Only flow logs of this account and Region may use the role."
  }

  assert {
    condition     = local.flow_log_role_statements.WriteLogs.actions == ["logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"] && local.flow_log_role_statements.WriteLogs.resources == [module.flow_log_group[0].arn, "${module.flow_log_group[0].arn}:*"]
    error_message = "The role may write only to the log group of the module."
  }

  assert {
    condition     = local.flow_log_role_statements.FindLogGroup.actions == ["logs:DescribeLogGroups"] && local.flow_log_role_statements.FindLogGroup.resources == ["arn:aws:logs:us-east-1:111122223333:log-group:*"]
    error_message = "Listing log groups must be limited to this account and Region."
  }
}

run "outputs" {
  command = apply

  variables {
    secondary_cidr_blocks = ["100.64.0.0/16", "10.30.0.0/16"]
  }

  assert {
    condition     = output.id == "vpc-0123456789abcdef0" && output.arn == "arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0" && output.default_security_group_id == "sg-0123456789abcdef0"
    error_message = "id, arn and default_security_group_id must come from the VPC."
  }

  assert {
    condition     = output.cidr_block == "10.20.0.0/16" && output.cidr_blocks == tolist(["10.20.0.0/16", "100.64.0.0/16", "10.30.0.0/16"]) && output.ipv6_cidr_block == null
    error_message = "cidr_blocks must have the main range first, and ipv6_cidr_block must be null without IPv6."
  }

  assert {
    condition     = output.availability_zones == tolist(["us-east-1a", "us-east-1b"])
    error_message = "availability_zones must have every zone once, sorted."
  }

  assert {
    condition     = output.subnet_ids["app"] == tolist([aws_subnet.this["app/us-east-1a"].id, aws_subnet.this["app/us-east-1b"].id]) && toset(keys(output.subnet_ids)) == toset(["public", "app", "database"])
    error_message = "subnet_ids must list the subnets of each tier by zone."
  }

  assert {
    condition     = output.subnet_ids_by_zone["database"]["us-east-1b"] == aws_subnet.this["database/us-east-1b"].id && output.subnet_arns["app"][1] == aws_subnet.this["app/us-east-1b"].arn
    error_message = "subnet_ids_by_zone and subnet_arns must point to the right subnet."
  }

  assert {
    condition     = output.route_table_ids == tomap({ for key in ["public", "app", "database"] : key => aws_route_table.this[key].id })
    error_message = "route_table_ids must have one entry for each tier."
  }

  assert {
    condition     = length(output.nat_public_ips) == 0 && length(output.nat_gateway_ids) == 0
    error_message = "Without NAT the NAT outputs must be empty lists."
  }
}

run "output_keys_known_at_plan" {
  command = plan

  variables {
    nat     = { mode = "regional", elastic_ips_per_zone = 2 }
    subnets = { app = { type = "private", route_table_per_zone = true, cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } } }
  }

  assert {
    condition     = toset(keys(output.route_table_ids)) == toset(["app-us-east-1a", "app-us-east-1b"]) && toset(keys(output.subnet_ids_by_zone["app"])) == toset(["us-east-1a", "us-east-1b"]) && length(output.subnet_ids["app"]) == 2 && length(output.nat_public_ips) == 4 && length(output.nat_gateway_ids) == 1
    error_message = "Keys and lengths must be known at plan, so that callers can use for_each."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = length(aws_flow_log.this) == 1 && coalesce(module.flow_log_group[0].kms_key_arn, "none") != "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    error_message = "With aws_key the log group must work without a key of the caller."
  }
}

run "zone_not_in_region" {
  command = plan

  variables {
    subnets = { app = { type = "private", cidr_blocks = { us-east-1z = "10.20.16.0/20" } } }
  }

  expect_failures = [aws_vpc.this]
}

run "private_tiers_only" {
  command = plan

  variables {
    subnets = { app = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20" } } }
  }

  assert {
    condition     = length(aws_internet_gateway.this) == 0
    error_message = "Without a public tier and NAT there must be no internet gateway."
  }
}

run "nat_regional" {
  state_key = "nat"
  command   = apply

  variables {
    nat = { mode = "regional", elastic_ips_per_zone = 2 }
  }

  assert {
    condition     = aws_nat_gateway.this[0].availability_mode == "regional" && aws_nat_gateway.this[0].connectivity_type == "public" && aws_nat_gateway.this[0].vpc_id == aws_vpc.this.id && aws_nat_gateway.this[0].subnet_id == null && aws_nat_gateway.this[0].allocation_id == null
    error_message = "A regional gateway must belong to the VPC and to no subnet."
  }

  assert {
    condition     = toset(keys(aws_eip.nat)) == toset(["us-east-1a-1", "us-east-1a-2", "us-east-1b-1", "us-east-1b-2"]) && alltrue([for address in aws_eip.nat : address.domain == "vpc"]) && aws_eip.nat["us-east-1a-1"].tags["Name"] == "shop-dev-net-nat-us-east-1a-1"
    error_message = "Each zone must get two named addresses."
  }

  assert {
    condition = { for block in aws_nat_gateway.this[0].availability_zone_address : block.availability_zone => block.allocation_ids } == {
      for zone in ["us-east-1a", "us-east-1b"] : zone => toset([aws_eip.nat["${zone}-1"].id, aws_eip.nat["${zone}-2"].id])
    }
    error_message = "Each zone must use its own addresses."
  }

  assert {
    condition     = toset(keys(aws_route.nat)) == toset(["app"]) && aws_route.nat["app"].destination_cidr_block == "0.0.0.0/0" && aws_route.nat["app"].nat_gateway_id == aws_nat_gateway.this[0].id
    error_message = "Only private tiers may use the NAT gateway."
  }

  assert {
    condition     = output.nat_public_ips == tolist([for key in ["us-east-1a-1", "us-east-1a-2", "us-east-1b-1", "us-east-1b-2"] : aws_eip.nat[key].public_ip]) && output.nat_gateway_ids == tolist(["nat-0123456789abcdef0"])
    error_message = "nat_public_ips must list every address by zone."
  }
}

run "nat_regional_to_single_zone_keeps_the_address" {
  state_key = "nat"
  command   = apply

  variables {
    nat = { mode = "single_zone", zone = "us-east-1a", elastic_ips_per_zone = 2 }
  }

  assert {
    condition     = output.nat_public_ips == slice(run.nat_regional.nat_public_ips, 0, 2) && toset(keys(aws_eip.nat)) == toset(["us-east-1a-1", "us-east-1a-2"])
    error_message = "The addresses of the zone that stays must not change."
  }

  assert {
    condition     = aws_nat_gateway.this[0].availability_mode == "zonal" && aws_nat_gateway.this[0].subnet_id == aws_subnet.this["public/us-east-1a"].id && aws_nat_gateway.this[0].allocation_id == aws_eip.nat["us-east-1a-1"].id && aws_nat_gateway.this[0].secondary_allocation_ids == toset([aws_eip.nat["us-east-1a-2"].id]) && length(aws_nat_gateway.this[0].availability_zone_address) == 0
    error_message = "A single_zone gateway must stand in the public subnet of its zone, with the first address as the main one."
  }

  assert {
    condition     = toset(keys(aws_route.nat)) == toset(["app"])
    error_message = "Private tiers of all zones must use the one gateway."
  }
}

run "nat_off_again" {
  state_key = "nat"
  command   = apply

  assert {
    condition     = length(aws_nat_gateway.this) + length(aws_eip.nat) + length(aws_route.nat) == 0 && output.subnet_ids == run.nat_regional.subnet_ids
    error_message = "NAT must go away, and the subnets must stay."
  }
}

run "nat_own_addresses_regional" {
  command = apply

  variables {
    nat = { mode = "regional", allocation_ids = { us-east-1a = ["eipalloc-0a", "eipalloc-0c"], us-east-1b = ["eipalloc-0b"] } }
  }

  assert {
    condition = length(aws_eip.nat) == 0 && { for block in aws_nat_gateway.this[0].availability_zone_address : block.availability_zone => block.allocation_ids } == {
      us-east-1a = toset(["eipalloc-0a", "eipalloc-0c"])
      us-east-1b = toset(["eipalloc-0b"])
    }
    error_message = "The gateway must use the addresses of the caller, and the module must create none."
  }

  assert {
    condition     = data.aws_eip.nat["us-east-1a-2"].id == "eipalloc-0c" && output.nat_public_ips == tolist(["203.0.113.9", "203.0.113.9", "203.0.113.9"])
    error_message = "nat_public_ips must have the addresses of the caller."
  }
}

run "nat_own_address_single_zone" {
  command = apply

  variables {
    nat = { mode = "single_zone", zone = "us-east-1b", allocation_ids = { us-east-1b = ["eipalloc-0b"] } }
  }

  assert {
    condition     = length(aws_eip.nat) == 0 && aws_nat_gateway.this[0].allocation_id == "eipalloc-0b" && length(aws_nat_gateway.this[0].secondary_allocation_ids) == 0 && aws_nat_gateway.this[0].subnet_id == aws_subnet.this["public/us-east-1b"].id
    error_message = "The gateway must use the address of the caller."
  }
}

run "nat_public_tier_choice" {
  command = apply

  variables {
    nat = { mode = "single_zone", zone = "us-east-1a", public_tier = "edge" }

    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24" } }
      edge   = { type = "public", cidr_blocks = { us-east-1a = "10.20.1.0/24" } }
      app    = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20" } }
    }
  }

  assert {
    condition     = aws_nat_gateway.this[0].subnet_id == aws_subnet.this["edge/us-east-1a"].id
    error_message = "public_tier must choose the subnet of the gateway."
  }
}

run "nat_regional_without_public_tier" {
  command = plan

  variables {
    nat     = { mode = "regional" }
    subnets = { app = { type = "private", cidr_blocks = { us-east-1c = "10.20.16.0/20" } } }
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 1 && length(aws_internet_gateway.this) == 1 && toset(keys(aws_eip.nat)) == toset(["us-east-1c-1"])
    error_message = "A regional gateway must work without a public tier, and needs an internet gateway."
  }
}

run "nat_most_addresses" {
  command = plan

  variables {
    nat = { mode = "regional", elastic_ips_per_zone = 32 }
  }

  assert {
    condition     = length(aws_eip.nat) == 64
    error_message = "32 addresses for each zone must be accepted."
  }
}

run "nat_most_addresses_in_one_zone" {
  command = plan

  variables {
    nat = { mode = "single_zone", zone = "us-east-1a", elastic_ips_per_zone = 8 }
  }

  assert {
    condition     = length(aws_eip.nat) == 8
    error_message = "8 addresses must be accepted with single_zone."
  }
}

run "zones_first" {
  state_key = "zones"
  command   = apply

  variables {
    subnets = { app = { type = "private", cidr_blocks = { us-east-1b = "10.20.32.0/20" } } }
    nat     = { mode = "regional" }
  }

  assert {
    condition     = length(output.nat_public_ips) == 1
    error_message = "One zone must have one address."
  }
}

run "zones_added_before_and_tier_added" {
  state_key = "zones"
  command   = apply

  variables {
    nat = { mode = "regional" }

    subnets = {
      app   = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } }
      admin = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.48.0/24" } }
    }
  }

  assert {
    condition     = output.subnet_ids_by_zone["app"]["us-east-1b"] == run.zones_first.subnet_ids_by_zone["app"]["us-east-1b"] && output.route_table_ids["app"] == run.zones_first.route_table_ids["app"] && output.nat_public_ips[1] == run.zones_first.nat_public_ips[0]
    error_message = "A new zone or tier must not touch existing subnets, route tables and addresses."
  }
}

run "ipv6" {
  command = apply

  variables {
    ipv6 = { enabled = true }

    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24" }, ipv6_subnet_numbers = { us-east-1a = 0 } }
      app      = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20" }, ipv6_subnet_numbers = { us-east-1a = 255 }, assign_ipv6 = true }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24" }, ipv6_subnet_numbers = { us-east-1a = 48 } }
      legacy   = { type = "private", cidr_blocks = { us-east-1a = "10.20.80.0/24" } }
    }
  }

  assert {
    condition     = aws_vpc.this.assign_generated_ipv6_cidr_block && aws_vpc.this.ipv6_ipam_pool_id == null && output.ipv6_cidr_block == "2001:db8:1234:1a00::/56"
    error_message = "The VPC must take a range from Amazon."
  }

  assert {
    condition     = aws_subnet.this["public/us-east-1a"].ipv6_cidr_block == "2001:db8:1234:1a00::/64" && aws_subnet.this["app/us-east-1a"].ipv6_cidr_block == "2001:db8:1234:1aff::/64" && aws_subnet.this["database/us-east-1a"].ipv6_cidr_block == "2001:db8:1234:1a30::/64" && aws_subnet.this["app/us-east-1a"].assign_ipv6_address_on_creation && !aws_subnet.this["public/us-east-1a"].assign_ipv6_address_on_creation
    error_message = "Each subnet must get the /64 with its number."
  }

  assert {
    condition     = toset(keys(aws_route.internet_ipv6)) == toset(["public"]) && aws_route.internet_ipv6["public"].destination_ipv6_cidr_block == "::/0" && aws_route.internet_ipv6["public"].gateway_id == aws_internet_gateway.this[0].id
    error_message = "Only the public tier may use the internet gateway for IPv6."
  }

  assert {
    condition     = toset(keys(aws_route.egress_only_ipv6)) == toset(["app"]) && aws_route.egress_only_ipv6["app"].egress_only_gateway_id == aws_egress_only_internet_gateway.this[0].id && aws_route.egress_only_ipv6["app"].destination_ipv6_cidr_block == "::/0"
    error_message = "Only private tiers with IPv6 may use the egress-only gateway."
  }

  assert {
    condition     = toset([for rule in aws_network_acl.this["app"].ingress : "${rule.rule_no} ${rule.cidr_block != null && rule.cidr_block != "" ? rule.cidr_block : rule.ipv6_cidr_block}"]) == toset(["100 0.0.0.0/0", "101 ::/0"]) && length(aws_network_acl.this["app"].egress) == 2
    error_message = "The open network ACL must also allow IPv6."
  }
}

run "ipv6_own_range" {
  command = apply

  variables {
    ipv6    = { enabled = true, ipam_pool_id = "ipam-pool-0123456789abcdef0", cidr_block = "2001:db8:1200::/48", egress_only_gateway = false }
    subnets = { app = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20" }, ipv6_subnet_numbers = { us-east-1a = 65535 } } }
  }

  assert {
    condition     = aws_vpc.this.assign_generated_ipv6_cidr_block == null && aws_vpc.this.ipv6_ipam_pool_id == "ipam-pool-0123456789abcdef0" && aws_vpc.this.ipv6_cidr_block == "2001:db8:1200::/48" && aws_subnet.this["app/us-east-1a"].ipv6_cidr_block == "2001:db8:1200:ffff::/64"
    error_message = "The VPC must take the range from the pool, and the subnet number counts in this range."
  }

  assert {
    condition     = length(aws_egress_only_internet_gateway.this) + length(aws_route.egress_only_ipv6) == 0
    error_message = "egress_only_gateway = false must leave out the gateway and its route."
  }
}

run "extra_ranges_and_ipam" {
  command = apply

  variables {
    ipam                  = { pool_id = "ipam-pool-0123456789abcdef0", secondary_pool_id = "ipam-pool-0123456789abcdef1" }
    secondary_cidr_blocks = ["100.64.0.0/16"]
    subnets               = { pods = { type = "private", cidr_blocks = { us-east-1a = "100.64.0.0/18" } } }
  }

  assert {
    condition     = aws_vpc.this.ipv4_ipam_pool_id == "ipam-pool-0123456789abcdef0" && aws_vpc.this.cidr_block == "10.20.0.0/16"
    error_message = "The main range must come out of the pool."
  }

  assert {
    condition     = aws_vpc_ipv4_cidr_block_association.this["100.64.0.0/16"].ipv4_ipam_pool_id == "ipam-pool-0123456789abcdef1" && aws_subnet.this["pods/us-east-1a"].cidr_block == "100.64.0.0/18"
    error_message = "The extra range must come out of its pool, and a subnet may use it."
  }
}

run "tier_options" {
  command = apply

  variables {
    nat  = { mode = "regional" }
    tags = { Team = "net", Name = "other" }

    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24" }, assign_public_ipv4 = true, tags = { "kubernetes.io/role/elb" = "1", Name = "other" } }

      app = {
        type                 = "private"
        cidr_blocks          = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        route_table_per_zone = true

        cidr_reservations = {
          pods  = { zone = "us-east-1a", cidr_block = "10.20.24.0/21", description = "Prefixes for pods" }
          fixed = { zone = "us-east-1b", cidr_block = "10.20.32.0/28", type = "explicit" }
        }
      }
    }
  }

  assert {
    condition     = aws_subnet.this["public/us-east-1a"].map_public_ip_on_launch && aws_subnet.this["public/us-east-1a"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-net-public-us-east-1a", ManagedBy = "Terraform", Team = "net", "kubernetes.io/role/elb" = "1" })
    error_message = "The public tier must have its tags, and the governance tags win."
  }

  assert {
    condition     = toset(keys(aws_route_table.this)) == toset(["public", "app-us-east-1a", "app-us-east-1b"]) && aws_route_table_association.this["app/us-east-1b"].route_table_id == aws_route_table.this["app-us-east-1b"].id && toset(keys(aws_route.nat)) == toset(["app-us-east-1a", "app-us-east-1b"])
    error_message = "route_table_per_zone must give each zone its own table with the NAT route."
  }

  assert {
    condition     = aws_ec2_subnet_cidr_reservation.this["app/pods"].subnet_id == aws_subnet.this["app/us-east-1a"].id && aws_ec2_subnet_cidr_reservation.this["app/pods"].reservation_type == "prefix" && aws_ec2_subnet_cidr_reservation.this["app/pods"].cidr_block == "10.20.24.0/21" && aws_ec2_subnet_cidr_reservation.this["app/pods"].description == "Prefixes for pods"
    error_message = "A reservation must be in the subnet of its zone."
  }

  assert {
    condition     = aws_ec2_subnet_cidr_reservation.this["app/fixed"].subnet_id == aws_subnet.this["app/us-east-1b"].id && aws_ec2_subnet_cidr_reservation.this["app/fixed"].reservation_type == "explicit"
    error_message = "The type of a reservation must reach AWS."
  }
}

run "network_acl_rules" {
  command = apply

  variables {
    network_acls = {
      database = {
        ingress = {
          postgres = { rule_number = 100, from_port = 5432, cidr_block = "10.20.16.0/20" }
          range    = { rule_number = 110, action = "deny", protocol = "udp", from_port = 1000, to_port = 2000, cidr_block = "10.20.0.0/16" }
          ping     = { rule_number = 120, protocol = "icmp", cidr_block = "10.20.0.0/16" }
          too-big  = { rule_number = 130, protocol = "icmpv6", icmp_type = 2, icmp_code = 0, ipv6_cidr_block = "::/0" }
          any      = { rule_number = 32766, protocol = "all", cidr_block = "10.20.32.0/20" }
        }

        egress = {}
      }

      app = { ingress = { https = { rule_number = 1, from_port = 443, cidr_block = "10.20.0.0/16" } } }
    }
  }

  assert {
    condition = toset([for rule in aws_network_acl.this["database"].ingress : "${rule.rule_no} ${rule.action} ${rule.protocol} ${rule.from_port}-${rule.to_port} ${rule.icmp_type}/${rule.icmp_code}"]) == toset([
      "100 allow 6 5432-5432 0/0",
      "110 deny 17 1000-2000 0/0",
      "120 allow 1 0-0 -1/-1",
      "130 allow 58 0-0 2/0",
      "32766 allow -1 0-0 0/0",
    ])
    error_message = "Each rule must reach AWS with its number, action, protocol, ports and ICMP type."
  }

  assert {
    condition     = one([for rule in aws_network_acl.this["database"].ingress : rule.cidr_block if rule.rule_no == 100]) == "10.20.16.0/20" && one([for rule in aws_network_acl.this["database"].ingress : rule.ipv6_cidr_block if rule.rule_no == 130]) == "::/0"
    error_message = "Each rule must have its range."
  }

  assert {
    condition     = length(aws_network_acl.this["database"].egress) == 0
    error_message = "An empty direction must block everything."
  }

  assert {
    condition     = one(aws_network_acl.this["app"].egress).protocol == "-1" && one(aws_network_acl.this["app"].ingress).from_port == 443 && one(aws_network_acl.this["public"].ingress).protocol == "-1"
    error_message = "A direction or a tier without rules must stay open."
  }
}

run "gateway_endpoints" {
  command = apply

  variables {
    gateway_endpoints = {
      s3       = { enabled = true, policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"s3:GetObject\",\"Resource\":\"*\"}]}" }
      dynamodb = { enabled = true }
    }
  }

  assert {
    condition     = toset(keys(aws_vpc_endpoint.gateway)) == toset(["s3", "dynamodb"]) && alltrue([for endpoint in aws_vpc_endpoint.gateway : endpoint.vpc_endpoint_type == "Gateway" && endpoint.vpc_id == aws_vpc.this.id && endpoint.ip_address_type == "ipv4" && endpoint.route_table_ids == toset(values(output.route_table_ids))])
    error_message = "Each endpoint must be in every route table."
  }

  assert {
    condition     = jsondecode(aws_vpc_endpoint.gateway["s3"].policy).Statement[0].Action == "s3:GetObject" && data.aws_vpc_endpoint_service.gateway["dynamodb"].service == "dynamodb" && data.aws_vpc_endpoint_service.gateway["dynamodb"].service_type == "Gateway"
    error_message = "The policy and the service must reach AWS."
  }
}

run "gateway_endpoint_one_only" {
  command = plan

  variables {
    gateway_endpoints = { dynamodb = { enabled = true } }
  }

  assert {
    condition     = toset(keys(aws_vpc_endpoint.gateway)) == toset(["dynamodb"])
    error_message = "Each endpoint must have its own switch."
  }
}

run "gateway_endpoint_s3express" {
  command = plan

  variables {
    ipv6    = { enabled = true }
    subnets = { app = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20" }, ipv6_subnet_numbers = { us-east-1a = 0 } } }

    gateway_endpoints = {
      s3express = { enabled = true, ip_address_type = "dualstack", policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"s3express:CreateSession\",\"Resource\":\"*\"}]}" }
    }
  }

  assert {
    condition     = toset(keys(aws_vpc_endpoint.gateway)) == toset(["s3express"]) && data.aws_vpc_endpoint_service.gateway["s3express"].service == "s3express" && aws_vpc_endpoint.gateway["s3express"].ip_address_type == "dualstack" && jsondecode(aws_vpc_endpoint.gateway["s3express"].policy).Statement[0].Action == "s3express:CreateSession"
    error_message = "S3 Express has its own endpoint, apart from S3."
  }
}

run "gateway_endpoint_s3express_off_with_policy" {
  command = plan

  variables {
    gateway_endpoints = { s3express = { policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"*\",\"Resource\":\"*\"}]}" } }
  }

  expect_failures = [var.gateway_endpoints]
}

run "gateway_endpoint_dualstack" {
  command = plan

  variables {
    ipv6              = { enabled = true }
    subnets           = { app = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20" }, ipv6_subnet_numbers = { us-east-1a = 0 } } }
    gateway_endpoints = { s3 = { enabled = true, ip_address_type = "dualstack" } }
  }

  assert {
    condition     = aws_vpc_endpoint.gateway["s3"].ip_address_type == "dualstack"
    error_message = "dualstack must reach AWS when every tier has IPv6."
  }
}

run "flow_logs_every_destination" {
  command = apply

  variables {
    nat = { mode = "regional" }

    flow_logs = {
      traffic_type                 = "REJECT"
      max_aggregation_interval     = 60
      log_format                   = "$${srcaddr} $${dstaddr} $${encryption-status}"
      include_regional_nat_gateway = true

      cloudwatch = {
        retention_in_days        = 30
        managed_policy_arns      = ["arn:aws:iam::111122223333:policy/audit"]
        permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
      }

      s3 = { bucket_arn = "arn:aws:s3:::central-logs/network/", file_format = "parquet", hive_compatible_partitions = true, per_hour_partition = true }

      firehose = {
        stream_arn = "arn:aws:firehose:us-east-1:444455556666:deliverystream/network"

        cross_account = {
          role_arn                 = "arn:aws:iam::444455556666:role/AWSLogDeliveryFirehoseCrossAccountRole"
          managed_policy_arns      = ["arn:aws:iam::111122223333:policy/audit"]
          permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
        }
      }
    }
  }

  assert {
    condition = alltrue([
      for logs in [aws_flow_log.this, aws_flow_log.nat] : toset(keys(logs)) == toset(["cloudwatch", "s3", "firehose"]) && alltrue([
        for log in logs : log.traffic_type == "REJECT" && log.max_aggregation_interval == 60 && log.log_format == "$${srcaddr} $${dstaddr} $${encryption-status}"
      ])
    ])
    error_message = "Every destination must get the same settings, for the VPC and the NAT gateway."
  }

  assert {
    condition     = alltrue([for log in aws_flow_log.nat : log.regional_nat_gateway_id == "nat-0123456789abcdef0" && log.vpc_id == null]) && alltrue([for log in aws_flow_log.this : log.vpc_id == aws_vpc.this.id && log.regional_nat_gateway_id == null])
    error_message = "One set must be for the VPC and one for the NAT gateway."
  }

  assert {
    condition = alltrue([
      for logs in [aws_flow_log.this, aws_flow_log.nat] :
      logs["s3"].log_destination_type == "s3" && logs["s3"].log_destination == "arn:aws:s3:::central-logs/network/" && logs["s3"].iam_role_arn == null && one(logs["s3"].destination_options).file_format == "parquet" && one(logs["s3"].destination_options).hive_compatible_partitions && one(logs["s3"].destination_options).per_hour_partition
    ])
    error_message = "S3 must get its folder and file options, and no role."
  }

  assert {
    condition = alltrue([
      for logs in [aws_flow_log.this, aws_flow_log.nat] :
      logs["firehose"].log_destination_type == "kinesis-data-firehose" && logs["firehose"].log_destination == "arn:aws:firehose:us-east-1:444455556666:deliverystream/network" && logs["firehose"].iam_role_arn == module.flow_log_firehose_role[0].arn && logs["firehose"].deliver_cross_account_role == "arn:aws:iam::444455556666:role/AWSLogDeliveryFirehoseCrossAccountRole" && length(logs["firehose"].destination_options) == 0 && logs["cloudwatch"].deliver_cross_account_role == null
    ])
    error_message = "Firehose in another account must get both roles."
  }

  assert {
    condition     = local.firehose_role_statements.PassThisRole.resources == ["arn:aws:iam::111122223333:role/${module.flow_log_firehose_role[0].name}"] && local.firehose_role_statements.PassThisRole.conditions[1].values == ["arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0", "arn:aws:ec2:us-east-1:111122223333:natgateway/nat-0123456789abcdef0"] && local.firehose_role_statements.PassThisRole.conditions[0].values == ["delivery.logs.amazonaws.com"]
    error_message = "The role may pass only itself, only to log delivery, and only for this VPC and its gateway."
  }

  assert {
    condition     = local.firehose_role_statements.AssumeRoleOfStreamAccount.resources == ["arn:aws:iam::444455556666:role/AWSLogDeliveryFirehoseCrossAccountRole"] && local.firehose_role_statements.ManageDelivery.actions == ["logs:CreateLogDelivery", "logs:DeleteLogDelivery", "logs:GetLogDelivery", "logs:ListLogDeliveries"]
    error_message = "The role may assume only the role of the account of the stream."
  }
}

run "flow_logs_long_role_name" {
  command = apply

  variables {
    name = "a-network-with-a-very-long-name-for-a-role"

    flow_logs = {
      firehose = {
        stream_arn    = "arn:aws:firehose:us-east-1:444455556666:deliverystream/network"
        cross_account = { role_arn = "arn:aws:iam::444455556666:role/AWSLogDeliveryFirehoseCrossAccountRole" }
      }
    }
  }

  assert {
    condition     = length(local.firehose_role_name) == 64 && module.flow_log_firehose_role[0].name == local.firehose_role_name && local.firehose_role_statements.PassThisRole.conditions[1].values == ["arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"]
    error_message = "The policy must name the role as security/iam/role shortens it."
  }
}

run "flow_logs_firehose_same_account" {
  command = apply

  variables {
    kms_key_arn = null
    flow_logs   = { cloudwatch = { enabled = false }, firehose = { stream_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/network" } }
  }

  assert {
    condition     = toset(keys(aws_flow_log.this)) == toset(["firehose"]) && aws_flow_log.this["firehose"].iam_role_arn == null && aws_flow_log.this["firehose"].deliver_cross_account_role == null && length(module.flow_log_firehose_role) + length(module.flow_log_role) + length(module.flow_log_group) == 0 && output.flow_log_group_name == null
    error_message = "A stream in the same account needs no role, and no log group may exist."
  }
}

run "flow_logs_own_role" {
  command = apply

  variables {
    flow_logs = { cloudwatch = { role = { arn = "arn:aws:iam::111122223333:role/own" } } }
  }

  assert {
    condition     = length(module.flow_log_role) == 0 && aws_flow_log.this["cloudwatch"].iam_role_arn == "arn:aws:iam::111122223333:role/own" && length(module.flow_log_group) == 1
    error_message = "With an own role the module must create none."
  }
}

run "flow_logs_off" {
  command = apply

  variables {
    kms_key_arn = null
    flow_logs   = { cloudwatch = { enabled = false } }
  }

  assert {
    condition     = length(aws_flow_log.this) + length(module.flow_log_group) + length(module.flow_log_role) == 0 && output.flow_log_group_name == null
    error_message = "Flow logs must be possible to turn off, also without a key."
  }
}

run "dhcp_options" {
  command = apply

  variables {
    dhcp_options = { domain_name = "corp.example.com", domain_name_servers = ["10.20.0.10", "10.20.0.11"], ntp_servers = ["169.254.169.123"], ipv6_address_preferred_lease_time = 140 }
  }

  assert {
    condition     = aws_vpc_dhcp_options.this[0].domain_name == "corp.example.com" && aws_vpc_dhcp_options.this[0].domain_name_servers == tolist(["10.20.0.10", "10.20.0.11"]) && aws_vpc_dhcp_options.this[0].ntp_servers == tolist(["169.254.169.123"]) && tonumber(aws_vpc_dhcp_options.this[0].ipv6_address_preferred_lease_time) == 140 && aws_vpc_dhcp_options_association.this[0].vpc_id == aws_vpc.this.id && aws_vpc_dhcp_options_association.this[0].dhcp_options_id == aws_vpc_dhcp_options.this[0].id
    error_message = "The DHCP options must reach the VPC."
  }
}

run "dhcp_options_amazon_dns" {
  command = plan

  variables {
    dhcp_options = { domain_name = "corp.example.com" }
  }

  assert {
    condition     = aws_vpc_dhcp_options.this[0].domain_name_servers == tolist(["AmazonProvidedDNS"])
    error_message = "The DNS server of Amazon must be the default."
  }
}

run "encryption_control_monitor" {
  command = apply

  variables {
    encryption_control = {}
  }

  assert {
    condition     = aws_vpc_encryption_control.this[0].mode == "monitor" && aws_vpc_encryption_control.this[0].internet_gateway_exclusion != "enable"
    error_message = "monitor must be the default mode, without exclusions."
  }
}

run "encryption_control_enforce" {
  command = plan

  variables {
    nat                = { mode = "regional" }
    encryption_control = { mode = "enforce", exclusions = ["internet_gateway", "nat_gateway", "egress_only_internet_gateway", "virtual_private_gateway", "vpc_peering", "lambda", "vpc_lattice", "elastic_file_system"] }
  }

  assert {
    condition = aws_vpc_encryption_control.this[0].mode == "enforce" && alltrue([
      for exclusion in [
        aws_vpc_encryption_control.this[0].internet_gateway_exclusion,
        aws_vpc_encryption_control.this[0].nat_gateway_exclusion,
        aws_vpc_encryption_control.this[0].egress_only_internet_gateway_exclusion,
        aws_vpc_encryption_control.this[0].virtual_private_gateway_exclusion,
        aws_vpc_encryption_control.this[0].vpc_peering_exclusion,
        aws_vpc_encryption_control.this[0].lambda_exclusion,
        aws_vpc_encryption_control.this[0].vpc_lattice_exclusion,
        aws_vpc_encryption_control.this[0].elastic_file_system_exclusion,
      ] : exclusion == "enable"
    ])
    error_message = "Each exclusion must reach AWS."
  }
}

run "encryption_control_enforce_one_exclusion" {
  command = apply

  variables {
    encryption_control = { mode = "enforce", exclusions = ["internet_gateway"] }
  }

  assert {
    condition     = aws_vpc_encryption_control.this[0].internet_gateway_exclusion == "enable" && aws_vpc_encryption_control.this[0].nat_gateway_exclusion != "enable" && aws_vpc_encryption_control.this[0].lambda_exclusion != "enable" && aws_vpc_encryption_control.this[0].elastic_file_system_exclusion != "enable"
    error_message = "Only the named exclusion may be on."
  }
}

run "public_access_exclusion_vpc" {
  command = plan

  variables {
    block_public_access_exclusion = { mode = "allow-egress" }
  }

  assert {
    condition     = aws_vpc_block_public_access_exclusion.vpc[0].internet_gateway_exclusion_mode == "allow-egress" && length(aws_vpc_block_public_access_exclusion.subnet) == 0
    error_message = "Without tiers the exclusion must be for the whole VPC."
  }
}

run "public_access_exclusion_tiers" {
  command = apply

  variables {
    block_public_access_exclusion = { mode = "allow-bidirectional", tiers = ["public"] }
  }

  assert {
    condition     = length(aws_vpc_block_public_access_exclusion.vpc) == 0 && toset(keys(aws_vpc_block_public_access_exclusion.subnet)) == toset(["public/us-east-1a", "public/us-east-1b"]) && aws_vpc_block_public_access_exclusion.subnet["public/us-east-1a"].subnet_id == aws_subnet.this["public/us-east-1a"].id && aws_vpc_block_public_access_exclusion.subnet["public/us-east-1a"].internet_gateway_exclusion_mode == "allow-bidirectional"
    error_message = "With tiers the exclusion must be for their subnets only."
  }
}

run "alarms_regional" {
  command = apply

  variables {
    nat    = { mode = "regional" }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["nat_port_errors_us-east-1a", "nat_port_errors_us-east-1b", "nat_packet_drops_us-east-1a", "nat_packet_drops_us-east-1b", "address_usage", "peered_address_usage"])
    error_message = "Alarms with a default threshold must exist, one for each zone of the NAT gateway."
  }

  assert {
    condition     = local.alarms["nat_port_errors_us-east-1b"].dimensions == { NatGatewayId = "nat-0123456789abcdef0", AvailabilityZone = "us-east-1b" } && local.alarms["nat_port_errors_us-east-1b"].metric_name == "ErrorPortAllocation" && local.alarms["nat_port_errors_us-east-1b"].threshold == 1
    error_message = "The port alarm must watch one zone of the gateway."
  }

  assert {
    condition     = local.alarms["nat_packet_drops_us-east-1a"].threshold == 0.01 && local.alarms["nat_packet_drops_us-east-1a"].metric_queries.dropped.metric_name == "PacketsDropCount" && local.alarms["nat_packet_drops_us-east-1a"].metric_queries.dropped.dimensions == { NatGatewayId = "nat-0123456789abcdef0", AvailabilityZone = "us-east-1a" }
    error_message = "The drop alarm must compare dropped packets with all packets."
  }

  assert {
    condition     = aws_vpc.this.enable_network_address_usage_metrics && local.alarms["address_usage"].dimensions == { "Per-VPC Metrics" = "vpc-0123456789abcdef0" } && local.alarms["address_usage"].threshold == 51200 && local.alarms["peered_address_usage"].threshold == 102400
    error_message = "The usage alarms must turn on their metrics and fire at 80 percent of the quota."
  }
}

run "alarms_single_zone_with_thresholds" {
  command = apply

  variables {
    nat    = { mode = "single_zone", zone = "us-east-1a" }
    alarms = { create = true, disabled = ["address_usage", "peered_address_usage", "nat_packet_drops"], thresholds = { nat_port_errors = 5, nat_connections = 40000, nat_bytes_out = 1000, flow_log_bytes = 2000, address_usage = 10 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["nat_port_errors_us-east-1a", "nat_connections_us-east-1a", "nat_bytes_out_us-east-1a", "flow_log_bytes"])
    error_message = "disabled must win over thresholds, and a threshold must add the other alarms."
  }

  assert {
    condition     = local.alarms["nat_port_errors_us-east-1a"].dimensions == { NatGatewayId = "nat-0123456789abcdef0" } && local.alarms["nat_port_errors_us-east-1a"].threshold == 5 && local.alarms["nat_connections_us-east-1a"].threshold == 40000 && local.alarms["nat_bytes_out_us-east-1a"].threshold == 1000
    error_message = "A gateway in one zone has no zone dimension, and thresholds must reach the alarms."
  }

  assert {
    condition     = local.alarms["flow_log_bytes"].dimensions == { LogGroupName = "/aws/vpc/shop-dev-net/flow-logs" } && !aws_vpc.this.enable_network_address_usage_metrics
    error_message = "The log alarm must watch the log group, and usage metrics stay off without their alarms."
  }
}

run "alarms_without_nat_and_logs" {
  command = apply

  variables {
    kms_key_arn = null
    flow_logs   = { cloudwatch = { enabled = false } }
    alarms      = { create = true, thresholds = { nat_connections = 1, flow_log_bytes = 1 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["address_usage", "peered_address_usage"])
    error_message = "Alarms for things that do not exist must not be created."
  }
}

run "toggle_on" {
  state_key = "toggle"
  command   = apply

  variables {
    secondary_cidr_blocks         = ["100.64.0.0/16"]
    nat                           = { mode = "regional" }
    network_acls                  = { database = { ingress = {}, egress = {} } }
    gateway_endpoints             = { s3 = { enabled = true }, dynamodb = { enabled = true } }
    dhcp_options                  = { domain_name = "corp.example.com" }
    encryption_control            = {}
    block_public_access_exclusion = { mode = "allow-bidirectional" }
    alarms                        = { create = true }
  }

  assert {
    condition     = length(aws_vpc_ipv4_cidr_block_association.this) == 1 && length(aws_nat_gateway.this) == 1 && length(aws_network_acl.this["database"].ingress) == 0 && length(aws_vpc_endpoint.gateway) == 2 && length(aws_vpc_dhcp_options.this) == 1 && length(aws_vpc_encryption_control.this) == 1 && length(aws_vpc_block_public_access_exclusion.vpc) == 1 && length(output.alarm_arns) == 6
    error_message = "Every option must exist."
  }
}

run "toggle_off" {
  state_key = "toggle"
  command   = apply

  assert {
    condition     = length(aws_vpc_ipv4_cidr_block_association.this) + length(aws_nat_gateway.this) + length(aws_eip.nat) + length(aws_vpc_endpoint.gateway) + length(aws_vpc_dhcp_options.this) + length(aws_vpc_encryption_control.this) + length(aws_vpc_block_public_access_exclusion.vpc) + length(output.alarm_arns) == 0
    error_message = "Every option must go away."
  }

  assert {
    condition     = one(aws_network_acl.this["database"].ingress).protocol == "-1" && output.subnet_ids == run.toggle_on.subnet_ids && output.route_table_ids == run.toggle_on.route_table_ids
    error_message = "The network ACL must be open again, and subnets and route tables must stay."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                          = null
    secondary_cidr_blocks         = null
    ipam                          = null
    ipv6                          = null
    nat                           = null
    network_acls                  = null
    gateway_endpoints             = null
    flow_logs                     = null
    encryption                    = null
    dhcp_options                  = null
    encryption_control            = null
    block_public_access_exclusion = null
    alarms                        = null
  }

  assert {
    condition     = length(aws_subnet.this) == 6 && length(aws_nat_gateway.this) + length(aws_vpc_endpoint.gateway) == 0 && length(aws_flow_log.this) == 1 && one(aws_network_acl.this["app"].ingress).protocol == "-1"
    error_message = "Null inputs must behave like inputs that are left out."
  }
}

run "null_fields" {
  command = plan

  variables {
    ipam              = { pool_id = "ipam-pool-0123456789abcdef0", secondary_pool_id = null }
    ipv6              = { enabled = null, ipam_pool_id = null, cidr_block = null, egress_only_gateway = null }
    nat               = { mode = null, elastic_ips_per_zone = null, allocation_ids = null, zone = null, public_tier = null }
    network_acls      = { app = { ingress = null, egress = null } }
    gateway_endpoints = { s3 = null, s3express = null, dynamodb = { enabled = null, policy = null, ip_address_type = null } }
    flow_logs         = { traffic_type = null, max_aggregation_interval = null, log_format = null, include_regional_nat_gateway = null, cloudwatch = null, s3 = null, firehose = null }
    alarms            = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }

    subnets = {
      app = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20" }, ipv6_subnet_numbers = null, assign_public_ipv4 = null, assign_ipv6 = null, resource_name_dns = null, route_table_per_zone = null, cidr_reservations = null, tags = null }
    }
  }

  assert {
    condition     = length(aws_nat_gateway.this) + length(aws_vpc_endpoint.gateway) + length(aws_flow_log.nat) == 0 && toset(keys(aws_flow_log.this)) == toset(["cloudwatch"]) && one(aws_network_acl.this["app"].egress).protocol == "-1" && !aws_subnet.this["app/us-east-1a"].map_public_ip_on_launch
    error_message = "Null fields must behave like fields that are left out."
  }
}

run "china_partition" {
  command = apply

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    subnets     = { app = { type = "private", cidr_blocks = { cn-north-1a = "10.20.16.0/20" } } }

    flow_logs = {
      firehose = {
        stream_arn    = "arn:aws-cn:firehose:cn-north-1:444455556666:deliverystream/network"
        cross_account = { role_arn = "arn:aws-cn:iam::444455556666:role/AWSLogDeliveryFirehoseCrossAccountRole" }
      }
    }
  }

  providers = { aws = aws.china }

  assert {
    condition     = local.flow_log_role_trust["vpc-flow-logs.amazonaws.com"].source_arns == ["arn:aws-cn:ec2:cn-north-1:111122223333:vpc-flow-log/*"] && local.flow_log_role_statements.FindLogGroup.resources == ["arn:aws-cn:logs:cn-north-1:111122223333:log-group:*"] && startswith(local.firehose_role_statements.PassThisRole.resources[0], "arn:aws-cn:iam::111122223333:role/")
    error_message = "Every ARN must use the partition of the provider."
  }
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

run "range_limits" {
  command = plan

  variables {
    cidr_block = "10.20.0.0/28"
    subnets    = { app = { type = "private", cidr_blocks = { us-east-1a = "10.20.0.0/28" } } }
  }

  assert {
    condition     = aws_subnet.this["app/us-east-1a"].cidr_block == "10.20.0.0/28"
    error_message = "A /28 must be accepted, also when the subnet fills the VPC."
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

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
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
    name = "my net"
  }

  expect_failures = [var.name]
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%183s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "a*b" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_reserved" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "cidr_block_wrong" {
  command = plan

  variables {
    cidr_block = "10.20.0.0"
  }

  expect_failures = [var.cidr_block]
}

run "cidr_block_too_large" {
  command = plan

  variables {
    cidr_block = "10.20.0.0/15"
    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app      = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.cidr_block]
}

run "cidr_block_too_small" {
  command = plan

  variables {
    cidr_block = "10.20.0.0/29"
    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app      = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.cidr_block]
}

run "cidr_block_not_first_address" {
  command = plan

  variables {
    cidr_block = "10.20.0.1/16"
  }

  expect_failures = [var.cidr_block]
}

run "cidr_block_ipv6" {
  command = plan

  variables {
    cidr_block = "2001:db8::/16"
  }

  expect_failures = [var.cidr_block]
}

run "cidr_block_loopback" {
  command = plan

  variables {
    cidr_block = "127.0.0.0/16"
    subnets    = { app = { type = "private", cidr_blocks = { us-east-1a = "127.0.0.0/24" } } }
  }

  expect_failures = [var.cidr_block]
}

run "cidr_block_link_local" {
  command = plan

  variables {
    cidr_block = "169.254.0.0/16"
    subnets    = { app = { type = "private", cidr_blocks = { us-east-1a = "169.254.0.0/24" } } }
  }

  expect_failures = [var.cidr_block]
}

run "cidr_block_multicast" {
  command = plan

  variables {
    cidr_block = "230.1.0.0/16"
    subnets    = { app = { type = "private", cidr_blocks = { us-east-1a = "230.1.0.0/24" } } }
  }

  expect_failures = [var.cidr_block]
}

run "secondary_wrong" {
  command = plan

  variables {
    secondary_cidr_blocks = ["100.64.0.0/12"]
  }

  expect_failures = [var.secondary_cidr_blocks]
}

run "secondary_not_first_address" {
  command = plan

  variables {
    secondary_cidr_blocks = ["100.64.0.9/16"]
  }

  expect_failures = [var.secondary_cidr_blocks]
}

run "secondary_overlaps_main" {
  command = plan

  variables {
    secondary_cidr_blocks = ["10.20.128.0/20"]
  }

  expect_failures = [var.secondary_cidr_blocks]
}

run "secondary_twice" {
  command = plan

  variables {
    secondary_cidr_blocks = ["100.64.0.0/16", "100.64.0.0/16"]
  }

  expect_failures = [var.secondary_cidr_blocks]
}

run "secondary_other_private_range" {
  command = plan

  variables {
    secondary_cidr_blocks = ["172.16.0.0/16"]
  }

  expect_failures = [var.secondary_cidr_blocks]
}

run "secondary_benchmark_range" {
  command = plan

  variables {
    secondary_cidr_blocks = ["198.19.0.0/16"]
  }

  expect_failures = [var.secondary_cidr_blocks]
}

run "secondary_one_in_ten_zero" {
  command = plan

  variables {
    secondary_cidr_blocks = ["10.0.0.0/16", "10.1.0.0/16"]
  }

  assert {
    condition     = length(aws_vpc_ipv4_cidr_block_association.this) == 2
    error_message = "AWS allows 10.0.0.0/16 next to 10.20.0.0/16."
  }
}

run "secondary_default_vpc_range" {
  command = plan

  variables {
    cidr_block            = "172.20.0.0/16"
    subnets               = { data = { type = "isolated", cidr_blocks = { us-east-1a = "172.20.0.0/24" } } }
    secondary_cidr_blocks = ["172.31.0.0/20"]
  }

  expect_failures = [var.secondary_cidr_blocks]
}

run "secondary_next_to_ten_one" {
  command = plan

  variables {
    cidr_block            = "10.1.0.0/16"
    subnets               = { data = { type = "isolated", cidr_blocks = { us-east-1a = "10.1.0.0/24" } } }
    secondary_cidr_blocks = ["10.0.0.0/16"]
  }

  expect_failures = [var.secondary_cidr_blocks]
}

run "secondary_next_to_ten_zero" {
  command = plan

  variables {
    cidr_block            = "10.0.0.0/20"
    subnets               = { data = { type = "isolated", cidr_blocks = { us-east-1a = "10.0.0.0/24" } } }
    secondary_cidr_blocks = ["10.0.16.0/20"]
  }

  expect_failures = [var.secondary_cidr_blocks]
}

run "secondary_two_in_ten_zero" {
  command = plan

  variables {
    secondary_cidr_blocks = ["10.0.0.0/20", "10.0.16.0/20"]
  }

  expect_failures = [var.secondary_cidr_blocks]
}

run "ipam_pool_wrong" {
  command = plan

  variables {
    ipam = { pool_id = "pool-1" }
  }

  expect_failures = [var.ipam]
}

run "ipam_secondary_pool_wrong" {
  command = plan

  variables {
    ipam = { pool_id = "ipam-pool-0123456789abcdef0", secondary_pool_id = "x" }
  }

  expect_failures = [var.ipam]
}

run "ipv6_pool_without_range" {
  command = plan

  variables {
    ipv6 = { enabled = true, ipam_pool_id = "ipam-pool-0123456789abcdef0" }
  }

  expect_failures = [var.ipv6]
}

run "ipv6_range_while_off" {
  command = plan

  variables {
    ipv6 = { ipam_pool_id = "ipam-pool-0123456789abcdef0", cidr_block = "2001:db8:1234::/48" }
  }

  expect_failures = [var.ipv6]
}

run "ipv6_pool_wrong" {
  command = plan

  variables {
    ipv6 = { enabled = true, ipam_pool_id = "x", cidr_block = "2001:db8:1234::/48" }
  }

  expect_failures = [var.ipv6]
}

run "ipv6_range_size" {
  command = plan

  variables {
    ipv6 = { enabled = true, ipam_pool_id = "ipam-pool-0123456789abcdef0", cidr_block = "2001:db8:1234::/50" }
  }

  expect_failures = [var.ipv6]
}

run "ipv6_range_is_ipv4" {
  command = plan

  variables {
    ipv6 = { enabled = true, ipam_pool_id = "ipam-pool-0123456789abcdef0", cidr_block = "10.0.0.0/8" }
  }

  expect_failures = [var.ipv6]
}

run "subnets_empty" {
  command = plan

  variables {
    subnets = {}
  }

  expect_failures = [var.subnets]
}

run "subnets_tier_name" {
  command = plan

  variables {
    subnets = { App = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } } }
  }

  expect_failures = [var.subnets]
}

run "subnets_null_tier" {
  command = plan

  variables {
    subnets = { app = null }
  }

  expect_failures = [var.subnets]
}

run "subnets_without_zone" {
  command = plan

  variables {
    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app      = { type = "private", cidr_blocks = {} }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "subnets_type" {
  command = plan

  variables {
    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app      = { type = "internal", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "subnets_range_wrong" {
  command = plan

  variables {
    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app      = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0" } }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "subnets_range_too_small" {
  command = plan

  variables {
    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app      = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/29" } }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "subnets_range_not_first_address" {
  command = plan

  variables {
    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app      = { type = "private", cidr_blocks = { us-east-1a = "10.20.17.0/20" } }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "subnets_outside_vpc" {
  command = plan

  variables {
    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app      = { type = "private", cidr_blocks = { us-east-1a = "10.21.0.0/24" } }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "subnets_larger_than_vpc" {
  command = plan

  variables {
    cidr_block = "10.20.0.0/20"
    subnets    = { app = { type = "private", cidr_blocks = { us-east-1a = "10.20.0.0/19" } } }
  }

  expect_failures = [var.subnets]
}

run "subnets_overlap_same_range" {
  command = plan

  variables {
    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app      = { type = "private", cidr_blocks = { us-east-1a = "10.20.0.0/24" } }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "subnets_overlap_inside" {
  command = plan

  variables {
    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app      = { type = "private", cidr_blocks = { us-east-1a = "10.20.0.0/20" } }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "ipv6_numbers_while_off" {
  command = plan

  variables {
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type                = "private"
        cidr_blocks         = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        ipv6_subnet_numbers = { us-east-1a = 16, us-east-1b = 17 }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "ipv6_numbers_other_zones" {
  command = plan

  variables {
    ipv6 = { enabled = true }
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type                = "private"
        cidr_blocks         = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        ipv6_subnet_numbers = { us-east-1a = 1 }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "ipv6_numbers_twice" {
  command = plan

  variables {
    ipv6 = { enabled = true }
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type                = "private"
        cidr_blocks         = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        ipv6_subnet_numbers = { us-east-1a = 1, us-east-1b = 1 }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "ipv6_number_too_large" {
  command = plan

  variables {
    ipv6 = { enabled = true }
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type                = "private"
        cidr_blocks         = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        ipv6_subnet_numbers = { us-east-1a = 1, us-east-1b = 256 }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "ipv6_number_negative" {
  command = plan

  variables {
    ipv6 = { enabled = true }
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type                = "private"
        cidr_blocks         = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        ipv6_subnet_numbers = { us-east-1a = 1, us-east-1b = -1 }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "ipv6_number_fraction" {
  command = plan

  variables {
    ipv6 = { enabled = true }
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type                = "private"
        cidr_blocks         = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        ipv6_subnet_numbers = { us-east-1a = 1, us-east-1b = 1.5 }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "public_ipv4_in_private_tier" {
  command = plan

  variables {
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type               = "private"
        cidr_blocks        = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        assign_public_ipv4 = true
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "assign_ipv6_without_numbers" {
  command = plan

  variables {
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type        = "private"
        cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        assign_ipv6 = true
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "route_table_key_twice" {
  command = plan

  variables {
    subnets = {
      app = {
        type                 = "private"
        cidr_blocks          = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        route_table_per_zone = true
      }
      app-us-east-1a = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "reservation_other_zone" {
  command = plan

  variables {
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type              = "private"
        cidr_blocks       = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        cidr_reservations = { pods = { zone = "us-east-1c", cidr_block = "10.20.16.0/24" } }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "reservation_outside_subnet" {
  command = plan

  variables {
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type              = "private"
        cidr_blocks       = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        cidr_reservations = { pods = { zone = "us-east-1a", cidr_block = "10.20.32.0/24" } }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "reservation_type" {
  command = plan

  variables {
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type              = "private"
        cidr_blocks       = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        cidr_reservations = { pods = { zone = "us-east-1a", cidr_block = "10.20.16.0/24", type = "other" } }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "reservation_key" {
  command = plan

  variables {
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type              = "private"
        cidr_blocks       = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        cidr_reservations = { Pods = { zone = "us-east-1a", cidr_block = "10.20.16.0/24" } }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "reservation_overlap" {
  command = plan

  variables {
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type        = "private"
        cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        cidr_reservations = {
          one = { zone = "us-east-1a", cidr_block = "10.20.16.0/24" }
          two = { zone = "us-east-1a", cidr_block = "10.20.16.0/28" }
        }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "subnet_tags_too_many" {
  command = plan

  variables {
    tags = { for index in range(46) : "k${index}" => "v" }
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type        = "private"
        cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        tags        = { one = "more" }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "subnet_tags_reserved" {
  command = plan

  variables {
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type        = "private"
        cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        tags        = { "aws:x" = "v" }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.subnets]
}

run "nat_mode" {
  command = plan

  variables {
    nat = { mode = "per_zone" }
  }

  expect_failures = [var.nat]
}

run "nat_without_private_tier" {
  command = plan

  variables {
    nat = { mode = "regional" }
    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
  }

  expect_failures = [var.nat]
}

run "nat_single_zone_without_zone" {
  command = plan

  variables {
    nat = { mode = "single_zone" }
  }

  expect_failures = [var.nat]
}

run "nat_regional_with_zone" {
  command = plan

  variables {
    nat = { mode = "regional", zone = "us-east-1a" }
  }

  expect_failures = [var.nat]
}

run "nat_regional_with_public_tier" {
  command = plan

  variables {
    nat = { mode = "regional", public_tier = "public" }
  }

  expect_failures = [var.nat]
}

run "nat_zone_without_public_tier" {
  command = plan

  variables {
    nat = { mode = "single_zone", zone = "us-east-1c" }
  }

  expect_failures = [var.nat]
}

run "nat_two_public_tiers" {
  command = plan

  variables {
    nat = { mode = "single_zone", zone = "us-east-1a" }
    subnets = {
      public   = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app      = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" } }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
      edge     = { type = "public", cidr_blocks = { us-east-1a = "10.20.2.0/24" } }
    }
  }

  expect_failures = [var.nat]
}

run "nat_public_tier_is_private" {
  command = plan

  variables {
    nat = { mode = "single_zone", zone = "us-east-1a", public_tier = "app" }
  }

  expect_failures = [var.nat]
}

run "nat_no_address" {
  command = plan

  variables {
    nat = { mode = "regional", elastic_ips_per_zone = 0 }
  }

  expect_failures = [var.nat]
}

run "nat_33_addresses" {
  command = plan

  variables {
    nat = { mode = "regional", elastic_ips_per_zone = 33 }
  }

  expect_failures = [var.nat]
}

run "nat_9_addresses_in_one_zone" {
  command = plan

  variables {
    nat = { mode = "single_zone", zone = "us-east-1a", elastic_ips_per_zone = 9 }
  }

  expect_failures = [var.nat]
}

run "nat_ids_zone_missing" {
  command = plan

  variables {
    nat = { mode = "regional", allocation_ids = { us-east-1a = ["eipalloc-0a"] } }
  }

  expect_failures = [var.nat]
}

run "nat_ids_other_zone" {
  command = plan

  variables {
    nat = { mode = "single_zone", zone = "us-east-1a", allocation_ids = { us-east-1b = ["eipalloc-0a"] } }
  }

  expect_failures = [var.nat]
}

run "nat_ids_while_off" {
  command = plan

  variables {
    nat = { allocation_ids = { us-east-1a = ["eipalloc-0a"] } }
  }

  expect_failures = [var.nat]
}

run "nat_ids_and_count" {
  command = plan

  variables {
    nat = {
      mode                 = "regional"
      elastic_ips_per_zone = 2
      allocation_ids       = { us-east-1a = ["eipalloc-0a"], us-east-1b = ["eipalloc-0b"] }
    }
  }

  expect_failures = [var.nat]
}

run "nat_ids_format" {
  command = plan

  variables {
    nat = { mode = "regional", allocation_ids = { us-east-1a = ["203.0.113.1"], us-east-1b = ["eipalloc-0b"] } }
  }

  expect_failures = [var.nat]
}

run "nat_ids_empty_zone" {
  command = plan

  variables {
    nat = { mode = "regional", allocation_ids = { us-east-1a = [], us-east-1b = ["eipalloc-0b"] } }
  }

  expect_failures = [var.nat]
}

run "nat_ids_twice" {
  command = plan

  variables {
    nat = { mode = "regional", allocation_ids = { us-east-1a = ["eipalloc-0a"], us-east-1b = ["eipalloc-0a"] } }
  }

  expect_failures = [var.nat]
}

run "acl_unknown_tier" {
  command = plan

  variables {
    network_acls = { cache = {} }
  }

  expect_failures = [var.network_acls]
}

run "acl_null" {
  command = plan

  variables {
    network_acls = { database = null }
  }

  expect_failures = [var.network_acls]
}

run "acl_rule_number_twice" {
  command = plan

  variables {
    network_acls = {
      database = {
        egress = {
          a = { rule_number = 1, from_port = 1, cidr_block = "10.0.0.0/8" }
          b = { rule_number = 1, from_port = 2, cidr_block = "10.0.0.0/8" }
        }
      }
    }
  }

  expect_failures = [var.network_acls]
}

run "acl_rule_number_too_high" {
  command = plan

  variables {
    network_acls = { database = { ingress = { one = { rule_number = 32767, from_port = 1, cidr_block = "10.0.0.0/8" } } } }
  }

  expect_failures = [var.network_acls]
}

run "acl_rule_number_zero" {
  command = plan

  variables {
    network_acls = { database = { ingress = { one = { rule_number = 0, from_port = 1, cidr_block = "10.0.0.0/8" } } } }
  }

  expect_failures = [var.network_acls]
}

run "acl_action" {
  command = plan

  variables {
    network_acls = {
      database = { ingress = { one = { rule_number = 1, action = "block", from_port = 1, cidr_block = "10.0.0.0/8" } } }
    }
  }

  expect_failures = [var.network_acls]
}

run "acl_no_range" {
  command = plan

  variables {
    network_acls = { database = { ingress = { one = { rule_number = 1, from_port = 1 } } } }
  }

  expect_failures = [var.network_acls]
}

run "acl_two_ranges" {
  command = plan

  variables {
    network_acls = {
      database = {
        ingress = { one = { rule_number = 1, from_port = 1, cidr_block = "10.0.0.0/8", ipv6_cidr_block = "::/0" } }
      }
    }
  }

  expect_failures = [var.network_acls]
}

run "acl_range_not_first_address" {
  command = plan

  variables {
    network_acls = { database = { ingress = { one = { rule_number = 1, from_port = 1, cidr_block = "10.0.0.1/8" } } } }
  }

  expect_failures = [var.network_acls]
}

run "acl_ipv4_in_ipv6" {
  command = plan

  variables {
    network_acls = { database = { ingress = { one = { rule_number = 1, from_port = 1, ipv6_cidr_block = "10.0.0.0/8" } } } }
  }

  expect_failures = [var.network_acls]
}

run "acl_protocol" {
  command = plan

  variables {
    network_acls = { database = { ingress = { one = { rule_number = 1, protocol = "gre", cidr_block = "10.0.0.0/8" } } } }
  }

  expect_failures = [var.network_acls]
}

run "acl_tcp_without_port" {
  command = plan

  variables {
    network_acls = { database = { ingress = { one = { rule_number = 1, cidr_block = "10.0.0.0/8" } } } }
  }

  expect_failures = [var.network_acls]
}

run "acl_ports_reversed" {
  command = plan

  variables {
    network_acls = {
      database = { ingress = { one = { rule_number = 1, from_port = 20, to_port = 10, cidr_block = "10.0.0.0/8" } } }
    }
  }

  expect_failures = [var.network_acls]
}

run "acl_port_too_high" {
  command = plan

  variables {
    network_acls = { database = { ingress = { one = { rule_number = 1, from_port = 65536, cidr_block = "10.0.0.0/8" } } } }
  }

  expect_failures = [var.network_acls]
}

run "acl_all_with_port" {
  command = plan

  variables {
    network_acls = {
      database = { ingress = { one = { rule_number = 1, protocol = "all", from_port = 443, cidr_block = "10.0.0.0/8" } } }
    }
  }

  expect_failures = [var.network_acls]
}

run "acl_icmp_with_port" {
  command = plan

  variables {
    network_acls = {
      database = { ingress = { one = { rule_number = 1, protocol = "icmp", from_port = 8, cidr_block = "10.0.0.0/8" } } }
    }
  }

  expect_failures = [var.network_acls]
}

run "acl_icmp_code_without_type" {
  command = plan

  variables {
    network_acls = {
      database = { ingress = { one = { rule_number = 1, protocol = "icmp", icmp_code = 4, cidr_block = "10.0.0.0/8" } } }
    }
  }

  expect_failures = [var.network_acls]
}

run "acl_icmpv6_with_ipv4" {
  command = plan

  variables {
    network_acls = { database = { ingress = { one = { rule_number = 1, protocol = "icmpv6", cidr_block = "10.0.0.0/8" } } } }
  }

  expect_failures = [var.network_acls]
}

run "acl_icmp_with_ipv6" {
  command = plan

  variables {
    network_acls = { database = { ingress = { one = { rule_number = 1, protocol = "icmp", ipv6_cidr_block = "::/0" } } } }
  }

  expect_failures = [var.network_acls]
}

run "acl_tcp_with_icmp_type" {
  command = plan

  variables {
    network_acls = {
      database = { ingress = { one = { rule_number = 1, from_port = 1, icmp_type = 3, cidr_block = "10.0.0.0/8" } } }
    }
  }

  expect_failures = [var.network_acls]
}

run "endpoint_policy_while_off" {
  command = plan

  variables {
    gateway_endpoints = {
      s3 = {
        policy = "{\"Version\": \"2012-10-17\", \"Statement\": [{\"Effect\": \"Allow\", \"Principal\": \"*\", \"Action\": \"s3:GetObject\", \"Resource\": \"*\"}]}"
      }
    }
  }

  expect_failures = [var.gateway_endpoints]
}

run "endpoint_policy_principal" {
  command = plan

  variables {
    gateway_endpoints = {
      s3 = {
        enabled = true
        policy  = "{\"Version\": \"2012-10-17\", \"Statement\": [{\"Effect\": \"Allow\", \"Principal\": {\"AWS\": \"arn:aws:iam::111122223333:role/app\"}, \"Action\": \"s3:GetObject\", \"Resource\": \"*\"}]}"
      }
    }
  }

  expect_failures = [var.gateway_endpoints]
}

run "endpoint_policy_not_json" {
  command = plan

  variables {
    gateway_endpoints = { dynamodb = { enabled = true, policy = "allow" } }
  }

  expect_failures = [var.gateway_endpoints]
}

run "endpoint_address_type" {
  command = plan

  variables {
    gateway_endpoints = { s3 = { enabled = true, ip_address_type = "ipv6" } }
  }

  expect_failures = [var.gateway_endpoints]
}

run "endpoint_dualstack_without_ipv6" {
  command = plan

  variables {
    gateway_endpoints = { s3 = { enabled = true, ip_address_type = "dualstack" } }
  }

  expect_failures = [var.gateway_endpoints]
}

run "flow_logs_traffic_type" {
  command = plan

  variables {
    flow_logs = { traffic_type = "SOME" }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_interval" {
  command = plan

  variables {
    flow_logs = { max_aggregation_interval = 300 }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_format" {
  command = plan

  variables {
    flow_logs = { log_format = "srcaddr dstaddr" }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_nat_without_regional" {
  command = plan

  variables {
    nat = { mode = "single_zone", zone = "us-east-1a" }
  }

  assert {
    condition     = length(aws_flow_log.nat) == 0 && length(aws_flow_log.this) == 1
    error_message = "Only a regional NAT gateway may have a flow log of its own."
  }
}

run "flow_logs_nat_default" {
  command = plan

  variables {
    nat = { mode = "regional" }
  }

  assert {
    condition     = toset(keys(aws_flow_log.nat)) == toset(["cloudwatch"])
    error_message = "A regional NAT gateway must have a flow log by default."
  }
}

run "flow_logs_nat_off" {
  command = plan

  variables {
    nat       = { mode = "regional" }
    flow_logs = { include_regional_nat_gateway = false }
  }

  assert {
    condition     = length(aws_flow_log.nat) == 0 && length(aws_flow_log.this) == 1
    error_message = "The caller must be able to turn this flow log off."
  }
}

run "flow_logs_retention" {
  command = plan

  variables {
    flow_logs = { cloudwatch = { retention_in_days = 2 } }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_role_wrong" {
  command = plan

  variables {
    flow_logs = { cloudwatch = { role = { arn = "own" } } }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_role_and_boundary" {
  command = plan

  variables {
    flow_logs = {
      cloudwatch = {
        role                     = { arn = "arn:aws:iam::111122223333:role/own" }
        permissions_boundary_arn = "arn:aws:iam::111122223333:policy/b"
      }
    }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_role_and_policies" {
  command = plan

  variables {
    flow_logs = {
      cloudwatch = {
        role                = { arn = "arn:aws:iam::111122223333:role/own" }
        managed_policy_arns = ["arn:aws:iam::111122223333:policy/b"]
      }
    }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_bucket_wrong" {
  command = plan

  variables {
    flow_logs = { s3 = { bucket_arn = "logs" } }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_bucket_reserved_folder" {
  command = plan

  variables {
    flow_logs = { s3 = { bucket_arn = "arn:aws:s3:::logs/AWSLogs/" } }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_file_format" {
  command = plan

  variables {
    flow_logs = { s3 = { bucket_arn = "arn:aws:s3:::logs", file_format = "csv" } }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_stream_wrong" {
  command = plan

  variables {
    flow_logs = { firehose = { stream_arn = "stream" } }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_stream_role_name" {
  command = plan

  variables {
    flow_logs = {
      firehose = {
        stream_arn    = "arn:aws:firehose:us-east-1:444455556666:deliverystream/network"
        cross_account = { role_arn = "arn:aws:iam::444455556666:role/other" }
      }
    }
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
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_alias" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "dhcp_no_dns_server" {
  command = plan

  variables {
    dhcp_options = { domain_name_servers = [] }
  }

  expect_failures = [var.dhcp_options]
}

run "dhcp_five_time_servers" {
  command = plan

  variables {
    dhcp_options = { ntp_servers = ["10.0.0.1", "10.0.0.2", "10.0.0.3", "10.0.0.4", "10.0.0.5"] }
  }

  expect_failures = [var.dhcp_options]
}

run "dhcp_lease_time" {
  command = plan

  variables {
    dhcp_options = { ipv6_address_preferred_lease_time = 60 }
  }

  expect_failures = [var.dhcp_options]
}

run "encryption_control_mode" {
  command = plan

  variables {
    encryption_control = { mode = "on" }
  }

  expect_failures = [var.encryption_control]
}

run "encryption_control_unknown_exclusion" {
  command = plan

  variables {
    encryption_control = { mode = "enforce", exclusions = ["internet_gateway", "s3"] }
  }

  expect_failures = [var.encryption_control]
}

run "encryption_control_exclusion_with_monitor" {
  command = plan

  variables {
    encryption_control = { exclusions = ["internet_gateway"] }
  }

  expect_failures = [var.encryption_control]
}

run "encryption_control_without_internet_exclusion" {
  command = plan

  variables {
    encryption_control = { mode = "enforce" }
  }

  expect_failures = [var.encryption_control]
}

run "encryption_control_without_nat_exclusion" {
  command = plan

  variables {
    nat                = { mode = "regional" }
    encryption_control = { mode = "enforce", exclusions = ["internet_gateway"] }
  }

  expect_failures = [var.encryption_control]
}

run "encryption_control_without_ipv6_exclusion" {
  command = plan

  variables {
    ipv6 = { enabled = true }
    subnets = {
      public = { type = "public", cidr_blocks = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24" } }
      app = {
        type                = "private"
        cidr_blocks         = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20" }
        ipv6_subnet_numbers = { us-east-1a = 16, us-east-1b = 17 }
      }
      database = { type = "isolated", cidr_blocks = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24" } }
    }
    encryption_control = { mode = "enforce", exclusions = ["internet_gateway"] }
  }

  expect_failures = [var.encryption_control]
}

run "public_access_mode" {
  command = plan

  variables {
    block_public_access_exclusion = { mode = "allow" }
  }

  expect_failures = [var.block_public_access_exclusion]
}

run "public_access_unknown_tier" {
  command = plan

  variables {
    block_public_access_exclusion = { mode = "allow-egress", tiers = ["cache"] }
  }

  expect_failures = [var.block_public_access_exclusion]
}

run "alarms_topic_wrong" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "topic" }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled" {
  command = plan

  variables {
    alarms = { disabled = ["cpu"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_zero" {
  command = plan

  variables {
    alarms = { thresholds = { nat_connections = 0 } }
  }

  expect_failures = [var.alarms]
}

run "flow_logs_firehose_own_role" {
  command = plan

  variables {
    flow_logs = {
      cloudwatch = { enabled = false }
      firehose = {
        stream_arn    = "arn:aws:firehose:us-east-1:444455556666:deliverystream/network"
        cross_account = { role_arn = "arn:aws:iam::444455556666:role/AWSLogDeliveryFirehoseCrossAccountRole", role = { arn = "arn:aws:iam::111122223333:role/own" } }
      }
    }
  }

  assert {
    condition     = length(module.flow_log_firehose_role) == 0 && aws_flow_log.this["firehose"].iam_role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "The delivery must use the role of the caller, and the module must create none."
  }
}

run "names_from_the_id" {
  command = plan

  variables {
    ipv6 = { enabled = true }
    subnets = {
      app  = { type = "private", cidr_blocks = { us-east-1a = "10.20.16.0/20" }, ipv6_subnet_numbers = { us-east-1a = 1 }, resource_name_dns = true }
      pods = { type = "private", cidr_blocks = { us-east-1a = "10.20.32.0/20" }, resource_name_dns = true }
    }
  }

  assert {
    condition     = alltrue([for subnet in aws_subnet.this : subnet.private_dns_hostname_type_on_launch == "resource-name" && subnet.enable_resource_name_dns_a_record_on_launch])
    error_message = "resource_name_dns must reach both subnets."
  }

  assert {
    condition     = aws_subnet.this["app/us-east-1a"].enable_resource_name_dns_aaaa_record_on_launch && !aws_subnet.this["pods/us-east-1a"].enable_resource_name_dns_aaaa_record_on_launch
    error_message = "Only a tier with IPv6 has AAAA records."
  }
}
