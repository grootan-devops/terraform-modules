variable "sandbox_zone_a" {
  type = string
}

variable "sandbox_zone_b" {
  type = string
}

provider "aws" {}

variables {
  application = "vpc-sbx"
  environment = "dev"
  name        = "test"
  cidr_block  = "10.20.0.0/16"
}

run "defaults" {
  state_key = "network"

  variables {
    encryption = "aws_key"
    subnets    = { app = { type = "private", cidr_blocks = { (var.sandbox_zone_a) = "10.20.16.0/24" } } }
  }

  assert {
    condition     = can(regex("^vpc-", output.id)) && can(regex("^subnet-", output.subnet_ids["app"][0])) && can(regex("^rtb-", output.route_table_ids["app"]))
    error_message = "AWS must accept a VPC with one private tier."
  }

  assert {
    condition     = output.flow_log_group_name == "/aws/vpc/vpc-sbx-dev-test/flow-logs"
    error_message = "AWS must accept the flow log with its role and log group."
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.${split(":", run.defaults.arn)[3]}.amazonaws.com"] }
        actions = [
          "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
          "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
        ]
        conditions = [
          { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${split(":", run.defaults.arn)[3]}:${split(":", run.defaults.arn)[4]}:*"] },
        ]
      }
    }
  }
}

run "every_feature_on_the_same_vpc" {
  state_key = "network"

  variables {
    kms_key_arn                   = run.setup_kms.arn
    secondary_cidr_blocks         = ["100.64.0.0/16"]
    ipv6                          = { enabled = true }
    nat                           = { mode = "regional" }
    dhcp_options                  = { domain_name = "corp.example.com", ntp_servers = ["169.254.169.123"], ipv6_address_preferred_lease_time = 3600 }
    encryption_control            = { mode = "monitor" }
    block_public_access_exclusion = { mode = "allow-bidirectional" }
    alarms                        = { create = true, thresholds = { nat_connections = 40000, nat_bytes_out = 1000000000, flow_log_bytes = 1000000000 } }

    subnets = {
      public   = { type = "public", cidr_blocks = { (var.sandbox_zone_a) = "10.20.0.0/24" }, ipv6_subnet_numbers = { (var.sandbox_zone_a) = 0 }, resource_name_dns = true }
      app      = { type = "private", cidr_blocks = { (var.sandbox_zone_a) = "10.20.16.0/24", (var.sandbox_zone_b) = "10.20.17.0/24" }, ipv6_subnet_numbers = { (var.sandbox_zone_a) = 16, (var.sandbox_zone_b) = 17 }, resource_name_dns = true }
      pods     = { type = "private", route_table_per_zone = true, cidr_blocks = { (var.sandbox_zone_a) = "100.64.0.0/18" }, ipv6_subnet_numbers = { (var.sandbox_zone_a) = 32 }, cidr_reservations = { prefixes = { zone = var.sandbox_zone_a, cidr_block = "100.64.32.0/19" } } }
      database = { type = "isolated", cidr_blocks = { (var.sandbox_zone_a) = "10.20.64.0/24" }, ipv6_subnet_numbers = { (var.sandbox_zone_a) = 48 } }
    }

    network_acls = {
      database = {
        ingress = {
          postgres = { rule_number = 100, from_port = 5432, cidr_block = "10.20.16.0/20" }
          ping     = { rule_number = 110, protocol = "icmp", cidr_block = "10.20.0.0/16" }
          too-big  = { rule_number = 120, protocol = "icmpv6", icmp_type = 2, icmp_code = 0, ipv6_cidr_block = "::/0" }
        }

        egress = {}
      }
    }

    gateway_endpoints = {
      dynamodb  = { enabled = true }
      s3express = { enabled = true }

      s3 = {
        enabled         = true
        ip_address_type = "dualstack"
        policy          = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"s3:GetObject\",\"Resource\":\"*\",\"Condition\":{\"ArnLike\":{\"aws:PrincipalArn\":\"arn:aws:iam::${split(":", run.defaults.arn)[4]}:role/*\"}}}]}"
      }
    }

    flow_logs = {
      include_regional_nat_gateway = true
      max_aggregation_interval     = 60
      log_format                   = "$${srcaddr} $${dstaddr} $${traffic-path} $${flow-direction} $${encryption-status}"
    }
  }

  assert {
    condition     = output.id == run.defaults.id && output.subnet_ids_by_zone["app"][var.sandbox_zone_a] == run.defaults.subnet_ids_by_zone["app"][var.sandbox_zone_a]
    error_message = "The VPC and the first subnet must not be replaced."
  }

  assert {
    condition     = length(output.nat_public_ips) == 2 && alltrue([for ip in output.nat_public_ips : can(cidrhost("${ip}/32", 0))]) && can(regex("^nat-", output.nat_gateway_ids[0]))
    error_message = "AWS must accept a regional NAT gateway with one address for each zone."
  }

  assert {
    condition     = can(cidrhost(output.ipv6_cidr_block, 0)) && length(output.cidr_blocks) == 2
    error_message = "The VPC must have an IPv6 range and two IPv4 ranges."
  }

  assert {
    condition     = aws_subnet.this["app/${var.sandbox_zone_a}"].private_dns_hostname_type_on_launch == "resource-name" && aws_subnet.this["app/${var.sandbox_zone_a}"].enable_resource_name_dns_aaaa_record_on_launch
    error_message = "AWS must turn on names from the ID, with IPv6, in a subnet that exists."
  }
}

run "one_nat_zone_keeps_its_address" {
  state_key = "network"

  variables {
    encryption            = "aws_key"
    secondary_cidr_blocks = []
    ipv6                  = { enabled = true }
    nat                   = { mode = "single_zone", zone = var.sandbox_zone_a }

    subnets = {
      public = { type = "public", cidr_blocks = { (var.sandbox_zone_a) = "10.20.0.0/24" } }
      app    = { type = "private", resource_name_dns = true, cidr_blocks = { (var.sandbox_zone_a) = "10.20.16.0/24", (var.sandbox_zone_b) = "10.20.17.0/24" } }
    }
  }

  assert {
    condition     = output.nat_public_ips[0] == run.every_feature_on_the_same_vpc.nat_public_ips[0] && output.id == run.defaults.id
    error_message = "A mode change must keep the address of the zone that stays."
  }

  assert {
    condition     = aws_subnet.this["public/${var.sandbox_zone_a}"].private_dns_hostname_type_on_launch == "ip-name" && !aws_subnet.this["app/${var.sandbox_zone_a}"].enable_resource_name_dns_aaaa_record_on_launch
    error_message = "AWS must take the names from the ID back, and drop only the AAAA record when a subnet loses its IPv6 range."
  }
}
