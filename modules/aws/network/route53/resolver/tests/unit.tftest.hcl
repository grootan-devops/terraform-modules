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

  mock_data "aws_vpc" {
    defaults = {
      instance_tenancy = "default"
      cidr_block       = "10.0.0.0/16"
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
      cidr_block        = "10.0.0.0/16"
      ipv6_cidr_block   = "2001:db8:0:1::/64"
      ipv6_native       = false
    }
  }

  mock_data "aws_route53_resolver_rule" {
    defaults = {
      arn          = "arn:aws:route53resolver:us-east-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0"
      share_status = "SHARED_WITH_ME"
      owner_id     = "111122223333"
      rule_type    = "FORWARD"
    }
  }

  mock_data "aws_route53_resolver_query_log_config" {
    defaults = {
      arn             = "arn:aws:route53resolver:us-east-1:111122223333:resolver-query-log-config/rqlc-0123456789abcdef"
      destination_arn = "arn:aws:logs:us-east-1:111122223333:log-group:central-dns"
      share_status    = "SHARED_WITH_ME"
    }
  }

  mock_resource "aws_route53_resolver_endpoint" {
    defaults = {
      id  = "rslvr-out-0123456789abcdef0"
      arn = "arn:aws:route53resolver:us-east-1:111122223333:resolver-endpoint/rslvr-out-0123456789abcdef0"
    }
  }

  mock_resource "aws_route53_resolver_rule" {
    defaults = {
      id  = "rslvr-rr-0123456789abcdef1"
      arn = "arn:aws:route53resolver:us-east-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef1"
    }
  }

  mock_resource "aws_route53_resolver_query_log_config" {
    defaults = {
      id  = "rqlc-0123456789abcdef"
      arn = "arn:aws:route53resolver:us-east-1:111122223333:resolver-query-log-config/rqlc-0123456789abcdef"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id  = "sg-0123456789abcdef0"
      arn = "arn:aws:ec2:us-east-1:111122223333:security-group/sg-0123456789abcdef0"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/route53resolver/dns-dev-hub/query-logs"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:dns-dev-hub-mock"
    }
  }
}

# Endpoint subnets in two AZs. A run that needs another layout overrides one key.
override_data {
  target = data.aws_subnet.this["outbound-0"]
  values = { vpc_id = "vpc-0123456789abcdef0", availability_zone = "us-east-1a", cidr_block = "10.0.0.0/16", ipv6_cidr_block = "2001:db8:0:1::/64", ipv6_native = false }
}

override_data {
  target = data.aws_subnet.this["outbound-1"]
  values = { vpc_id = "vpc-0123456789abcdef0", availability_zone = "us-east-1b", cidr_block = "10.0.0.0/16", ipv6_cidr_block = "2001:db8:0:1::/64", ipv6_native = false }
}

override_data {
  target = data.aws_subnet.this["inbound-0"]
  values = { vpc_id = "vpc-0123456789abcdef0", availability_zone = "us-east-1a", cidr_block = "10.0.0.0/16", ipv6_cidr_block = "2001:db8:0:1::/64", ipv6_native = false }
}

override_data {
  target = data.aws_subnet.this["inbound-1"]
  values = { vpc_id = "vpc-0123456789abcdef0", availability_zone = "us-east-1b", cidr_block = "10.0.0.0/16", ipv6_cidr_block = "2001:db8:0:1::/64", ipv6_native = false }
}

variables {
  application = "dns"
  environment = "dev"
  name        = "hub"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  }

  outbound = { create = true }

  rules = {
    onprem = {
      domain_name = "corp.example.com"
      target_ips  = [{ ip = "192.0.2.10" }, { ip = "192.0.2.11" }]
      vpc_ids     = { hub = "vpc-0123456789abcdef0" }
    }
  }
}

# ---------------------------------------------------------------------------------------------
# Positive cases
# ---------------------------------------------------------------------------------------------

run "outbound_forward_rule" {
  command = apply

  assert {
    condition     = keys(aws_route53_resolver_endpoint.this) == ["outbound"] && aws_route53_resolver_endpoint.this["outbound"].direction == "OUTBOUND" && aws_route53_resolver_endpoint.this["outbound"].name == "dns-dev-hub-outbound"
    error_message = "Only the outbound endpoint is created, named <rendered_name>-outbound."
  }

  assert {
    condition     = aws_route53_resolver_endpoint.this["outbound"].protocols == toset(["Do53"]) && aws_route53_resolver_endpoint.this["outbound"].resolver_endpoint_type == "IPV4"
    error_message = "Protocols default to Do53 only and the endpoint type to IPV4."
  }

  assert {
    condition     = toset([for address in aws_route53_resolver_endpoint.this["outbound"].ip_address : address.subnet_id]) == toset(["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"])
    error_message = "The endpoint takes one IP address in each network subnet."
  }

  assert {
    condition     = aws_route53_resolver_endpoint.this["outbound"].security_group_ids == toset([aws_security_group.this["outbound"].id]) && aws_security_group.this["outbound"].name == "dns-dev-hub-outbound"
    error_message = "The endpoint uses only its module-owned security group."
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.inbound) == 0 && length(aws_vpc_security_group_egress_rule.outbound) == 4
    error_message = "The outbound group has egress TCP and UDP 53 to each of the two targets and no ingress."
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.outbound["udp-53-192.0.2.10"].cidr_ipv4 == "192.0.2.10/32" && aws_vpc_security_group_egress_rule.outbound["tcp-53-192.0.2.11"].from_port == 53
    error_message = "Egress rules are keyed <protocol>-<port>-<address> and open /32 to the target."
  }

  assert {
    condition     = aws_route53_resolver_rule.this["onprem"].rule_type == "FORWARD" && aws_route53_resolver_rule.this["onprem"].resolver_endpoint_id == aws_route53_resolver_endpoint.this["outbound"].id && length(aws_route53_resolver_rule.this["onprem"].target_ip) == 2
    error_message = "The FORWARD rule uses the outbound endpoint and both targets."
  }

  assert {
    condition     = keys(aws_route53_resolver_rule_association.this) == ["onprem/hub"] && aws_route53_resolver_rule_association.this["onprem/hub"].vpc_id == "vpc-0123456789abcdef0"
    error_message = "The rule is associated with the listed VPC, keyed <rule key>/<vpc key>."
  }

  assert {
    condition     = module.query_log_group[0].name == "/aws/route53resolver/dns-dev-hub/query-logs" && module.query_log_group[0].kms_key_arn == var.kms_key_arn
    error_message = "The query log group is /aws/route53resolver/<rendered_name>/query-logs, encrypted with kms_key_arn."
  }

  assert {
    condition     = aws_route53_resolver_query_log_config.this[0].destination_arn == module.query_log_group[0].arn && aws_route53_resolver_query_log_config.this[0].name == "dns-dev-hub-query-logs"
    error_message = "The query log config sends to the module log group."
  }

  assert {
    condition     = keys(aws_route53_resolver_query_log_config_association.this) == ["network"] && aws_route53_resolver_query_log_config_association.this["network"].resource_id == "vpc-0123456789abcdef0"
    error_message = "network.vpc_id is always logged."
  }

  assert {
    condition     = output.id == aws_route53_resolver_endpoint.this["outbound"].id && output.arn == aws_route53_resolver_endpoint.this["outbound"].arn
    error_message = "id and arn are the outbound endpoint's."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn && output.name == "dns-dev-hub"
    error_message = "kms_key_arn is echoed and name is the rendered name."
  }

  assert {
    condition     = keys(output.endpoint_ids) == ["outbound"] && keys(output.endpoint_arns) == ["outbound"] && length(output.endpoint_ip_addresses["outbound"]) == 2
    error_message = "Endpoint outputs are keyed by direction, with one address per subnet."
  }

  assert {
    condition     = output.rule_ids["onprem"] == aws_route53_resolver_rule.this["onprem"].id && output.rule_arns["onprem"] == aws_route53_resolver_rule.this["onprem"].arn && keys(output.rule_association_ids) == ["onprem/hub"]
    error_message = "Rule outputs are keyed by rule key."
  }

  assert {
    condition     = output.query_log_config_id == aws_route53_resolver_query_log_config.this[0].id && output.log_group_name == "/aws/route53resolver/dns-dev-hub/query-logs" && output.log_group_arn == module.query_log_group[0].arn
    error_message = "Logging outputs point at the module log group and config."
  }

  assert {
    condition     = output.alarm_arns == {} && length(module.alarms) == 0
    error_message = "Alarms are off by default."
  }

  assert {
    condition     = length(data.aws_vpc.this) == 1 && length(data.aws_route53_resolver_rule.shared) == 0 && length(data.aws_route53_resolver_query_log_config.existing) == 0
    error_message = "The VPC is read for the endpoint; no shared rule or existing config is read."
  }
}

run "inbound_only" {
  command = apply

  variables {
    inbound  = { create = true, allowed_cidr_blocks = ["10.10.0.0/16"] }
    outbound = { create = false }
    rules    = {}
  }

  assert {
    condition     = keys(aws_route53_resolver_endpoint.this) == ["inbound"] && aws_route53_resolver_endpoint.this["inbound"].direction == "INBOUND" && aws_route53_resolver_endpoint.this["inbound"].name == "dns-dev-hub-inbound"
    error_message = "Only the inbound endpoint is created."
  }

  assert {
    condition     = toset(keys(aws_vpc_security_group_ingress_rule.inbound)) == toset(["tcp-53-10.10.0.0/16", "udp-53-10.10.0.0/16"]) && length(aws_vpc_security_group_egress_rule.outbound) == 0
    error_message = "The inbound group admits TCP and UDP 53 from the allowed CIDR only and has no egress."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.inbound["udp-53-10.10.0.0/16"].cidr_ipv4 == "10.10.0.0/16" && aws_vpc_security_group_ingress_rule.inbound["udp-53-10.10.0.0/16"].ip_protocol == "udp"
    error_message = "Ingress rules carry the CIDR and protocol."
  }

  assert {
    condition     = output.id == aws_route53_resolver_endpoint.this["inbound"].id && length(aws_route53_resolver_rule.this) == 0
    error_message = "Without an outbound endpoint, id is the inbound endpoint's; no rules."
  }
}

run "both_endpoints" {
  command = apply

  variables {
    inbound = { create = true, allowed_cidr_blocks = ["10.10.0.0/16", "172.16.0.0/12"] }
    rules = {
      onprem = {
        domain_name = "corp.example.com"
        target_ips  = [{ ip = "192.0.2.10" }]
        vpc_ids     = { spoke = "vpc-0fedcba9876543210" }
      }
      aws-carveout = {
        domain_name = "aws.corp.example.com"
        type        = "SYSTEM"
        vpc_ids     = { spoke = "vpc-0fedcba9876543210" }
      }
    }
  }

  assert {
    condition     = toset(keys(aws_route53_resolver_endpoint.this)) == toset(["inbound", "outbound"]) && toset(keys(aws_security_group.this)) == toset(["inbound", "outbound"])
    error_message = "Both endpoints are created, each with its own security group."
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.inbound) == 4 && length(aws_vpc_security_group_egress_rule.outbound) == 2
    error_message = "Two CIDRs times TCP and UDP 53 inbound; one target times TCP and UDP 53 outbound."
  }

  assert {
    condition     = aws_route53_resolver_rule.this["aws-carveout"].rule_type == "SYSTEM" && aws_route53_resolver_rule.this["aws-carveout"].resolver_endpoint_id == null && length(aws_route53_resolver_rule.this["aws-carveout"].target_ip) == 0
    error_message = "A SYSTEM rule has no endpoint and no targets."
  }

  assert {
    condition     = toset(keys(aws_route53_resolver_rule_association.this)) == toset(["onprem/spoke", "aws-carveout/spoke"])
    error_message = "Each rule is associated with its listed VPC."
  }

  assert {
    condition     = output.id == aws_route53_resolver_endpoint.this["outbound"].id && toset(keys(output.security_group_ids)) == toset(["inbound", "outbound"])
    error_message = "id prefers the outbound endpoint; security_group_ids has both directions."
  }
}

run "fixed_ip_addresses" {
  command = apply

  variables {
    outbound = { create = true, ip_addresses = [{ ip = "10.0.1.10" }, { ip = "10.0.2.10" }] }
  }

  assert {
    condition     = toset([for address in aws_route53_resolver_endpoint.this["outbound"].ip_address : "${address.subnet_id}=${address.ip}"]) == toset(["subnet-0a1b2c3d4e5f60001=10.0.1.10", "subnet-0a1b2c3d4e5f60002=10.0.2.10"])
    error_message = "Fixed addresses are set per subnet, in subnet order."
  }

  assert {
    condition     = toset(output.endpoint_ip_addresses["outbound"]) == toset(["10.0.1.10", "10.0.2.10"])
    error_message = "endpoint_ip_addresses returns the fixed addresses."
  }
}

run "subnets_per_endpoint" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = [] }
    inbound = {
      create              = true
      subnet_ids          = ["subnet-0a1b2c3d4e5f60003", "subnet-0a1b2c3d4e5f60004"]
      allowed_cidr_blocks = ["10.10.0.0/16"]
    }
    outbound = { create = true, subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    rules = {
      onprem = {
        domain_name = "corp.example.com"
        target_ips  = [{ ip = "192.0.2.10" }]
        vpc_ids     = { spoke = "vpc-0fedcba9876543210" }
      }
    }
  }

  assert {
    condition     = toset([for address in aws_route53_resolver_endpoint.this["inbound"].ip_address : address.subnet_id]) == toset(["subnet-0a1b2c3d4e5f60003", "subnet-0a1b2c3d4e5f60004"])
    error_message = "inbound.subnet_ids overrides network.subnet_ids for the inbound endpoint."
  }

  assert {
    condition     = toset([for address in aws_route53_resolver_endpoint.this["outbound"].ip_address : address.subnet_id]) == toset(["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"])
    error_message = "outbound.subnet_ids overrides network.subnet_ids for the outbound endpoint."
  }
}

run "additional_security_groups" {
  command = apply

  variables {
    network = {
      vpc_id                        = "vpc-0123456789abcdef0"
      subnet_ids                    = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
      additional_security_group_ids = ["sg-0aaaaaaaaaaaaaaa1"]
    }
  }

  assert {
    condition     = aws_route53_resolver_endpoint.this["outbound"].security_group_ids == toset([aws_security_group.this["outbound"].id, "sg-0aaaaaaaaaaaaaaa1"])
    error_message = "Extra security groups are attached next to the module-owned group."
  }
}

run "doh_both_ways" {
  command = apply

  variables {
    inbound  = { create = true, protocols = ["Do53", "DoH"], allowed_cidr_blocks = ["10.10.0.0/16"] }
    outbound = { create = true, protocols = ["Do53", "DoH"] }
    rules = {
      onprem = {
        domain_name = "corp.example.com"
        target_ips  = [{ ip = "192.0.2.10", port = 443, protocol = "DoH" }]
        vpc_ids     = { spoke = "vpc-0fedcba9876543210" }
      }
    }
  }

  assert {
    condition     = aws_route53_resolver_endpoint.this["inbound"].protocols == toset(["Do53", "DoH"]) && aws_route53_resolver_endpoint.this["outbound"].protocols == toset(["Do53", "DoH"])
    error_message = "Both endpoints take Do53 and DoH."
  }

  assert {
    condition     = toset(keys(aws_vpc_security_group_ingress_rule.inbound)) == toset(["tcp-53-10.10.0.0/16", "udp-53-10.10.0.0/16", "tcp-443-10.10.0.0/16"])
    error_message = "DoH adds TCP 443 ingress next to Do53."
  }

  assert {
    condition     = keys(aws_vpc_security_group_egress_rule.outbound) == ["tcp-443-192.0.2.10"]
    error_message = "A DoH target gets TCP egress on its port only."
  }

  assert {
    condition     = [for target in aws_route53_resolver_rule.this["onprem"].target_ip : "${target.protocol}:${target.port}"] == ["DoH:443"]
    error_message = "The DoH target keeps its protocol and port."
  }
}

run "doh_fips_inbound" {
  command = plan

  variables {
    inbound  = { create = true, protocols = ["DoH-FIPS"], allowed_cidr_blocks = ["10.10.0.0/16"] }
    outbound = { create = false }
    rules    = {}
  }

  assert {
    condition     = keys(aws_vpc_security_group_ingress_rule.inbound) == ["tcp-443-10.10.0.0/16"]
    error_message = "DoH-FIPS alone opens TCP 443 only."
  }
}

run "ipv6_endpoints" {
  command = apply

  variables {
    inbound  = { create = true, ip_type = "IPV6", allowed_cidr_blocks = ["2001:db8:100::/48"] }
    outbound = { create = true, ip_type = "DUALSTACK", ip_addresses = [{ ip = "10.0.1.10", ipv6 = "2001:db8:0:1::10" }, { ipv6 = "2001:db8:0:1::11" }] }
    rules = {
      onprem = {
        domain_name = "corp.example.com"
        target_ips  = [{ ipv6 = "2001:db8:200::53" }]
        vpc_ids     = { spoke = "vpc-0fedcba9876543210" }
      }
    }
  }

  assert {
    condition     = aws_route53_resolver_endpoint.this["inbound"].resolver_endpoint_type == "IPV6" && aws_route53_resolver_endpoint.this["outbound"].resolver_endpoint_type == "DUALSTACK"
    error_message = "ip_type sets the endpoint type."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.inbound["udp-53-2001:db8:100::/48"].cidr_ipv6 == "2001:db8:100::/48" && aws_vpc_security_group_ingress_rule.inbound["udp-53-2001:db8:100::/48"].cidr_ipv4 == null
    error_message = "IPv6 CIDRs become cidr_ipv6 rules."
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.outbound["tcp-53-2001:db8:200::53"].cidr_ipv6 == "2001:db8:200::53/128"
    error_message = "An IPv6 target gets a /128 egress rule."
  }

  assert {
    condition     = toset(output.endpoint_ipv6_addresses["outbound"]) == toset(["2001:db8:0:1::10", "2001:db8:0:1::11"])
    error_message = "endpoint_ipv6_addresses returns the fixed IPv6 addresses."
  }
}

run "shared_rules_only" {
  command = apply

  variables {
    outbound = { create = false }
    rules    = {}
    shared_rules = {
      corp = {
        rule_id          = "rslvr-rr-0123456789abcdef0"
        owner_account_id = "111122223333"
        vpc_ids          = { spoke = "vpc-0123456789abcdef0" }
      }
    }
  }

  assert {
    condition     = length(aws_route53_resolver_endpoint.this) == 0 && length(aws_security_group.this) == 0 && length(data.aws_vpc.this) == 0 && length(data.aws_subnet.this) == 0
    error_message = "A spoke creates no endpoint, no security group and reads no VPC or subnet."
  }

  assert {
    condition     = keys(aws_route53_resolver_rule_association.this) == ["corp/spoke"] && aws_route53_resolver_rule_association.this["corp/spoke"].resolver_rule_id == data.aws_route53_resolver_rule.shared["corp"].id && aws_route53_resolver_rule_association.this["corp/spoke"].name == "dns-dev-hub-corp"
    error_message = "The shared rule is associated with the listed VPC."
  }

  assert {
    condition     = output.id == null && output.arn == null && length(output.endpoint_ids) == 0 && length(output.rule_ids) == 0 && keys(output.rule_association_ids) == ["corp/spoke"]
    error_message = "Without endpoints, id and arn are null and endpoint and rule maps are empty."
  }

  assert {
    condition     = length(module.query_log_group) == 1 && keys(aws_route53_resolver_query_log_config_association.this) == ["network"]
    error_message = "Logging stays on for network.vpc_id in a spoke."
  }
}

run "logging_extra_vpcs" {
  command = plan

  variables {
    logging = { retention_in_days = 365, vpc_ids = { spoke = "vpc-0fedcba9876543210" } }
  }

  assert {
    condition     = toset(keys(aws_route53_resolver_query_log_config_association.this)) == toset(["network", "spoke"]) && aws_route53_resolver_query_log_config_association.this["spoke"].resource_id == "vpc-0fedcba9876543210"
    error_message = "logging.vpc_ids adds VPCs next to network.vpc_id."
  }

  assert {
    condition     = module.query_log_group[0].kms_key_arn == var.kms_key_arn
    error_message = "The log group uses the caller's key."
  }
}

run "logging_destination" {
  command = apply

  variables {
    logging = { destination_arn = "arn:aws:logs:us-east-1:111122223333:log-group:central-dns" }
  }

  assert {
    condition     = length(module.query_log_group) == 0 && aws_route53_resolver_query_log_config.this[0].destination_arn == "arn:aws:logs:us-east-1:111122223333:log-group:central-dns"
    error_message = "A caller destination replaces the module log group."
  }

  assert {
    condition     = output.log_group_name == null && output.log_group_arn == null && output.query_log_config_id == aws_route53_resolver_query_log_config.this[0].id
    error_message = "Log group outputs are null when the module creates no group."
  }
}

run "logging_s3_destination" {
  command = plan

  variables {
    logging = { destination_arn = "arn:aws:s3:::central-dns-logs/resolver" }
  }

  assert {
    condition     = length(module.query_log_group) == 0 && aws_route53_resolver_query_log_config.this[0].destination_arn == "arn:aws:s3:::central-dns-logs/resolver"
    error_message = "An S3 destination is passed through."
  }
}

run "logging_firehose_destination" {
  command = plan

  variables {
    logging = { destination_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/dns-logs" }
  }

  assert {
    condition     = aws_route53_resolver_query_log_config.this[0].destination_arn == "arn:aws:firehose:us-east-1:111122223333:deliverystream/dns-logs"
    error_message = "A Firehose destination in the caller's account and Region is accepted."
  }
}

run "logging_existing_config" {
  command = apply

  variables {
    logging = { existing_config_id = "rqlc-0123456789abcdef" }
  }

  assert {
    condition     = length(aws_route53_resolver_query_log_config.this) == 0 && length(module.query_log_group) == 0
    error_message = "An existing config creates no config and no log group."
  }

  assert {
    condition     = aws_route53_resolver_query_log_config_association.this["network"].resolver_query_log_config_id == data.aws_route53_resolver_query_log_config.existing[0].id
    error_message = "The VPC is associated with the existing config."
  }

  assert {
    condition     = output.query_log_config_id == data.aws_route53_resolver_query_log_config.existing[0].id && output.query_log_config_arn == data.aws_route53_resolver_query_log_config.existing[0].arn
    error_message = "query_log_config_id and _arn point at the existing config."
  }
}

run "logging_off" {
  command = plan

  variables {
    logging = { create = false }
  }

  assert {
    condition     = length(aws_route53_resolver_query_log_config.this) == 0 && length(aws_route53_resolver_query_log_config_association.this) == 0 && length(module.query_log_group) == 0
    error_message = "logging.create = false creates no logging resources."
  }

  assert {
    condition     = output.query_log_config_id == null && output.query_log_config_arn == null && output.log_group_name == null && output.kms_key_arn == var.kms_key_arn
    error_message = "Logging outputs are null; kms_key_arn is still echoed."
  }
}

run "alarms_on" {
  command = apply

  variables {
    inbound = { create = true, allowed_cidr_blocks = ["10.10.0.0/16"] }
    rules = {
      onprem = {
        domain_name = "corp.example.com"
        target_ips  = [{ ip = "192.0.2.10" }]
        vpc_ids     = { spoke = "vpc-0fedcba9876543210" }
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:dns-alarms"
      disabled      = ["inbound_capacity_status"]
      thresholds    = { outbound_capacity_status = 2 }
    }
  }

  assert {
    condition = toset(keys(output.alarm_arns)) == toset([
      "inbound_unhealthy_eni_count", "inbound_healthy_eni_count",
      "outbound_unhealthy_eni_count", "outbound_healthy_eni_count", "outbound_capacity_status",
    ])
    error_message = "Three alarms per endpoint, minus the disabled key."
  }

  assert {
    condition     = module.alarms[0].alarm_names["outbound_capacity_status"] == "dns-dev-hub-outbound_capacity_status"
    error_message = "Alarm names are <rendered_name>-<key>."
  }

  assert {
    condition     = local.alarms["outbound_capacity_status"].threshold == 2 && local.alarms["outbound_capacity_status"].treat_missing_data == "ignore" && local.alarms["outbound_capacity_status"].namespace == "AWS/Route53Resolver"
    error_message = "thresholds overrides by key; capacity ignores missing data."
  }

  assert {
    condition     = local.alarms["inbound_healthy_eni_count"].threshold == 2 && local.alarms["inbound_healthy_eni_count"].comparison_operator == "LessThanThreshold" && local.alarms["inbound_healthy_eni_count"].statistic == "Minimum"
    error_message = "The healthy ENI alarm fires below the configured IP count."
  }

  assert {
    condition     = local.alarms["outbound_unhealthy_eni_count"].dimensions == { EndpointId = aws_route53_resolver_endpoint.this["outbound"].id } && local.alarms["outbound_unhealthy_eni_count"].threshold == 1
    error_message = "Alarms use the EndpointId dimension."
  }
}

run "governance_tags_win" {
  command = plan

  variables {
    tags = { Name = "override", ManagedBy = "someone", Team = "dns" }
  }

  assert {
    condition     = aws_route53_resolver_endpoint.this["outbound"].tags["Name"] == "dns-dev-hub-outbound" && aws_route53_resolver_endpoint.this["outbound"].tags["ManagedBy"] == "Terraform" && aws_route53_resolver_endpoint.this["outbound"].tags["Team"] == "dns"
    error_message = "Governance tags win over caller tags; caller tags are kept."
  }

  assert {
    condition     = aws_route53_resolver_rule.this["onprem"].tags["Application"] == "dns" && aws_route53_resolver_rule.this["onprem"].tags["Environment"] == "dev" && aws_security_group.this["outbound"].tags["ManagedBy"] == "Terraform"
    error_message = "Rules and security groups carry the governance tags."
  }

  assert {
    condition     = aws_route53_resolver_query_log_config.this[0].tags["Name"] == "dns-dev-hub-query-logs" && aws_vpc_security_group_egress_rule.outbound["tcp-53-192.0.2.10"].tags["Team"] == "dns"
    error_message = "Query log configs and security group rules are tagged."
  }
}

run "kms_region_not_checked_without_log_group" {
  command = plan

  variables {
    logging = { destination_arn = "arn:aws:s3:::central-dns-logs" }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "The key's Region is checked only when the module creates the log group."
  }
}

# ---------------------------------------------------------------------------------------------
# Warning checks
# ---------------------------------------------------------------------------------------------

run "forwarding_loop_warns" {
  command = plan

  variables {
    inbound = { create = true, allowed_cidr_blocks = ["10.10.0.0/16"] }
  }

  expect_failures = [check.forwarding_loop]
}

run "alarms_without_topic_warn" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [check.alarm_notifications]
}

# ---------------------------------------------------------------------------------------------
# V1 identity and V2 KMS input
# ---------------------------------------------------------------------------------------------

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
    application = "dns.app"
  }
  expect_failures = [var.application]
}

run "application_sg_prefix_fails" {
  command = plan
  variables {
    application = "sg-dns"
  }
  expect_failures = [var.application]
}

run "name_invalid_fails" {
  command = plan
  variables {
    name = "hub one"
  }
  expect_failures = [var.name]
}

run "name_all_digits_fails" {
  command = plan
  variables {
    name = "123"
  }
  expect_failures = [var.name]
}

run "rendered_name_too_long_fails" {
  command = plan
  variables {
    name = "resolver-hub-for-the-central-network-account-1"
  }
  expect_failures = [var.name]
}

run "rendered_name_with_rule_key_too_long_fails" {
  command = plan
  variables {
    name = "resolver-hub-central-network-1234567"
    rules = {
      corp-example-onprem1 = {
        domain_name = "corp.example.com"
        target_ips  = [{ ip = "192.0.2.10" }]
      }
    }
  }
  expect_failures = [var.name]
}

run "tags_too_many_fails" {
  command = plan
  variables {
    tags = { for index in range(47) : "Key${index}" => "value" }
  }
  expect_failures = [var.tags]
}

run "tags_aws_prefix_fails" {
  command = plan
  variables {
    tags = { "aws:owner" = "x" }
  }
  expect_failures = [var.tags]
}

run "kms_alias_fails" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/dns"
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

# ---------------------------------------------------------------------------------------------
# Inline key check (standard 03 section 3.3) plus the log group Region check
# ---------------------------------------------------------------------------------------------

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
      key_usage      = "GENERATE_VERIFY_MAC"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

# The key reports an account other than the caller's (empty here: tests use one account ID only).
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
      aws_account_id = ""
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_region_fails" {
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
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

# ---------------------------------------------------------------------------------------------
# V3 network, V16 security groups
# ---------------------------------------------------------------------------------------------

run "vpc_id_invalid_fails" {
  command = plan
  variables {
    network = { vpc_id = "vpc-xyz", subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
  }
  expect_failures = [var.network]
}

run "subnet_id_invalid_fails" {
  command = plan
  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0a1b2c3d4e5f60001", "sn-2"] }
  }
  expect_failures = [var.network]
}

run "subnet_duplicate_fails" {
  command = plan
  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60001"] }
  }
  expect_failures = [var.network]
}

run "subnet_more_than_ten_fails" {
  command = plan
  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = [for index in range(11) : format("subnet-0a1b2c3d4e5f6%04d", index)] }
  }
  expect_failures = [var.network]
}

run "additional_security_group_invalid_fails" {
  command = plan
  variables {
    network = {
      vpc_id                        = "vpc-0123456789abcdef0"
      subnet_ids                    = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
      additional_security_group_ids = ["default"]
    }
  }
  expect_failures = [var.network]
}

run "inbound_subnet_id_invalid_fails" {
  command = plan
  variables {
    inbound = { create = true, subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60001"], allowed_cidr_blocks = ["10.10.0.0/16"] }
    rules   = {}
  }
  expect_failures = [var.inbound]
}

run "outbound_subnet_id_invalid_fails" {
  command = plan
  variables {
    outbound = { create = true, subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-NOPE"] }
  }
  expect_failures = [var.outbound]
}

# ---------------------------------------------------------------------------------------------
# V4 something to manage, V5 two subnets
# ---------------------------------------------------------------------------------------------

run "nothing_to_manage_fails" {
  command = plan
  variables {
    outbound = { create = false }
    rules    = {}
  }
  expect_failures = [var.inbound]
}

run "inbound_one_subnet_fails" {
  command = plan
  variables {
    inbound = { create = true, subnet_ids = ["subnet-0a1b2c3d4e5f60001"], allowed_cidr_blocks = ["10.10.0.0/16"] }
    rules   = {}
  }
  expect_failures = [var.inbound]
}

run "outbound_one_subnet_fails" {
  command = plan
  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0a1b2c3d4e5f60001"] }
  }
  expect_failures = [var.outbound]
}

# ---------------------------------------------------------------------------------------------
# V6 address type and fixed addresses
# ---------------------------------------------------------------------------------------------

run "inbound_ip_type_invalid_fails" {
  command = plan
  variables {
    inbound = { create = true, ip_type = "IPv4", allowed_cidr_blocks = ["10.10.0.0/16"] }
  }
  expect_failures = [var.inbound]
}

run "outbound_ip_type_invalid_fails" {
  command = plan
  variables {
    outbound = { create = true, ip_type = "V4" }
  }
  expect_failures = [var.outbound]
}

run "inbound_ip_count_mismatch_fails" {
  command = plan
  variables {
    inbound = { create = true, allowed_cidr_blocks = ["10.10.0.0/16"], ip_addresses = [{ ip = "10.0.1.10" }] }
  }
  expect_failures = [var.inbound]
}

run "outbound_ip_count_mismatch_fails" {
  command = plan
  variables {
    outbound = { create = true, ip_addresses = [{ ip = "10.0.1.10" }, { ip = "10.0.2.10" }, { ip = "10.0.3.10" }] }
  }
  expect_failures = [var.outbound]
}

run "inbound_ip_family_mismatch_fails" {
  command = plan
  variables {
    inbound = { create = true, ip_type = "IPV6", allowed_cidr_blocks = ["2001:db8:100::/48"], ip_addresses = [{ ip = "10.0.1.10" }, { ip = "10.0.2.10" }] }
  }
  expect_failures = [var.inbound]
}

run "outbound_ip_invalid_fails" {
  command = plan
  variables {
    outbound = { create = true, ip_addresses = [{ ip = "10.0.1.300" }, { ipv6 = "2001:db8:0:1::11" }] }
  }
  expect_failures = [var.outbound]
}

# ---------------------------------------------------------------------------------------------
# V7 protocols, V8 inbound sources
# ---------------------------------------------------------------------------------------------

run "inbound_doh_with_doh_fips_fails" {
  command = plan
  variables {
    inbound = { create = true, protocols = ["DoH", "DoH-FIPS"], allowed_cidr_blocks = ["10.10.0.0/16"] }
  }
  expect_failures = [var.inbound]
}

run "inbound_three_protocols_fails" {
  command = plan
  variables {
    inbound = { create = true, protocols = ["Do53", "DoH", "DoT"], allowed_cidr_blocks = ["10.10.0.0/16"] }
  }
  expect_failures = [var.inbound]
}

run "outbound_doh_fips_fails" {
  command = plan
  variables {
    outbound = { create = true, protocols = ["DoH-FIPS"] }
  }
  expect_failures = [var.outbound]
}

run "inbound_without_cidrs_fails" {
  command = plan
  variables {
    inbound = { create = true }
  }
  expect_failures = [var.inbound]
}

run "inbound_cidr_family_mismatch_fails" {
  command = plan
  variables {
    inbound = { create = true, allowed_cidr_blocks = ["10.10.0.0/16", "2001:db8:100::/48"] }
  }
  expect_failures = [var.inbound]
}

run "inbound_cidr_invalid_fails" {
  command = plan
  variables {
    inbound = { create = true, allowed_cidr_blocks = ["10.10.0.0"] }
  }
  expect_failures = [var.inbound]
}

# ---------------------------------------------------------------------------------------------
# V9 to V12 rules
# ---------------------------------------------------------------------------------------------

run "rule_key_invalid_fails" {
  command = plan
  variables {
    rules = {
      Corp_Rule = { domain_name = "corp.example.com", target_ips = [{ ip = "192.0.2.10" }] }
    }
  }
  expect_failures = [var.rules]
}

run "rule_domain_too_long_fails" {
  command = plan
  variables {
    rules = {
      onprem = { domain_name = join(".", [for index in range(30) : "abcdefghi"]), target_ips = [{ ip = "192.0.2.10" }] }
    }
  }
  expect_failures = [var.rules]
}

run "rule_type_recursive_fails" {
  command = plan
  variables {
    rules = {
      onprem = { domain_name = "corp.example.com", type = "RECURSIVE" }
    }
  }
  expect_failures = [var.rules]
}

run "forward_rule_without_outbound_fails" {
  command = plan
  variables {
    inbound  = { create = true, allowed_cidr_blocks = ["10.10.0.0/16"] }
    outbound = { create = false }
  }
  expect_failures = [var.rules]
}

run "system_rule_without_outbound_passes" {
  command = plan
  variables {
    inbound  = { create = true, allowed_cidr_blocks = ["10.10.0.0/16"] }
    outbound = { create = false }
    rules = {
      carveout = { domain_name = "aws.corp.example.com", type = "SYSTEM", vpc_ids = { spoke = "vpc-0fedcba9876543210" } }
    }
  }

  assert {
    condition     = aws_route53_resolver_rule.this["carveout"].rule_type == "SYSTEM"
    error_message = "A SYSTEM rule needs no outbound endpoint."
  }
}

run "forward_rule_without_targets_fails" {
  command = plan
  variables {
    rules = {
      onprem = { domain_name = "corp.example.com" }
    }
  }
  expect_failures = [var.rules]
}

run "forward_rule_seven_targets_fails" {
  command = plan
  variables {
    rules = {
      onprem = { domain_name = "corp.example.com", target_ips = [for index in range(7) : { ip = "192.0.2.${index + 1}" }] }
    }
  }
  expect_failures = [var.rules]
}

run "system_rule_with_targets_fails" {
  command = plan
  variables {
    rules = {
      carveout = { domain_name = "aws.corp.example.com", type = "SYSTEM", target_ips = [{ ip = "192.0.2.10" }] }
    }
  }
  expect_failures = [var.rules]
}

run "target_ip_and_ipv6_fails" {
  command = plan
  variables {
    rules = {
      onprem = { domain_name = "corp.example.com", target_ips = [{ ip = "192.0.2.10", ipv6 = "2001:db8:200::53" }] }
    }
  }
  expect_failures = [var.rules]
}

run "target_ip_invalid_fails" {
  command = plan
  variables {
    rules = {
      onprem = { domain_name = "corp.example.com", target_ips = [{ ip = "dns.corp.example.com" }] }
    }
  }
  expect_failures = [var.rules]
}

run "target_mixed_families_fails" {
  command = plan
  variables {
    rules = {
      onprem = { domain_name = "corp.example.com", target_ips = [{ ip = "192.0.2.10" }, { ipv6 = "2001:db8:200::53" }] }
    }
  }
  expect_failures = [var.rules]
}

run "target_port_out_of_range_fails" {
  command = plan
  variables {
    rules = {
      onprem = { domain_name = "corp.example.com", target_ips = [{ ip = "192.0.2.10", port = 70000 }] }
    }
  }
  expect_failures = [var.rules]
}

run "doh_target_without_port_fails" {
  command = plan
  variables {
    outbound = { create = true, protocols = ["Do53", "DoH"] }
    rules = {
      onprem = { domain_name = "corp.example.com", target_ips = [{ ip = "192.0.2.10", protocol = "DoH" }] }
    }
  }
  expect_failures = [var.rules]
}

run "doh_target_without_outbound_doh_fails" {
  command = plan
  variables {
    rules = {
      onprem = { domain_name = "corp.example.com", target_ips = [{ ip = "192.0.2.10", port = 443, protocol = "DoH" }] }
    }
  }
  expect_failures = [var.rules]
}

run "target_protocol_fips_fails" {
  command = plan
  variables {
    rules = {
      onprem = { domain_name = "corp.example.com", target_ips = [{ ip = "192.0.2.10", port = 443, protocol = "DoH-FIPS" }] }
    }
  }
  expect_failures = [var.rules]
}

run "rule_vpc_id_invalid_fails" {
  command = plan
  variables {
    rules = {
      onprem = { domain_name = "corp.example.com", target_ips = [{ ip = "192.0.2.10" }], vpc_ids = { hub = "my-vpc" } }
    }
  }
  expect_failures = [var.rules]
}

# ---------------------------------------------------------------------------------------------
# V13 shared rules
# ---------------------------------------------------------------------------------------------

run "shared_rule_id_invalid_fails" {
  command = plan
  variables {
    shared_rules = {
      corp = { rule_id = "rslvr-autodefined-rr-internet-resolver", owner_account_id = "111122223333", vpc_ids = { spoke = "vpc-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.shared_rules]
}

run "shared_rule_owner_invalid_fails" {
  command = plan
  variables {
    shared_rules = {
      corp = { rule_id = "rslvr-rr-0123456789abcdef0", owner_account_id = "network", vpc_ids = { spoke = "vpc-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.shared_rules]
}

run "shared_rule_without_vpcs_fails" {
  command = plan
  variables {
    shared_rules = {
      corp = { rule_id = "rslvr-rr-0123456789abcdef0", owner_account_id = "111122223333" }
    }
  }
  expect_failures = [var.shared_rules]
}

run "shared_rule_key_reused_fails" {
  command = plan
  variables {
    shared_rules = {
      onprem = { rule_id = "rslvr-rr-0123456789abcdef0", owner_account_id = "111122223333", vpc_ids = { spoke = "vpc-0123456789abcdef0" } }
    }
  }
  expect_failures = [var.shared_rules]
}

# ---------------------------------------------------------------------------------------------
# V14 logging
# ---------------------------------------------------------------------------------------------

run "logging_destination_and_existing_fails" {
  command = plan
  variables {
    logging = { destination_arn = "arn:aws:s3:::central-dns-logs", existing_config_id = "rqlc-0123456789abcdef" }
  }
  expect_failures = [var.logging]
}

run "logging_destination_without_create_fails" {
  command = plan
  variables {
    logging = { create = false, destination_arn = "arn:aws:s3:::central-dns-logs" }
  }
  expect_failures = [var.logging]
}

run "logging_destination_invalid_fails" {
  command = plan
  variables {
    logging = { destination_arn = "arn:aws:sqs:us-east-1:111122223333:dns-logs" }
  }
  expect_failures = [var.logging]
}

run "logging_existing_config_invalid_fails" {
  command = plan
  variables {
    logging = { existing_config_id = "config-1" }
  }
  expect_failures = [var.logging]
}

run "logging_retention_invalid_fails" {
  command = plan
  variables {
    logging = { retention_in_days = 10 }
  }
  expect_failures = [var.logging]
}

run "logging_vpc_key_network_fails" {
  command = plan
  variables {
    logging = { vpc_ids = { network = "vpc-0fedcba9876543210" } }
  }
  expect_failures = [var.logging]
}

run "logging_vpc_repeats_network_fails" {
  command = plan
  variables {
    logging = { vpc_ids = { hub = "vpc-0123456789abcdef0" } }
  }
  expect_failures = [var.logging]
}

# ---------------------------------------------------------------------------------------------
# V15 alarms
# ---------------------------------------------------------------------------------------------

run "alarms_topic_invalid_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "dns-alarms" }
  }
  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold_key_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:dns-alarms", thresholds = { outbound_query_volume = 10 } }
  }
  expect_failures = [var.alarms]
}

run "alarms_key_of_missing_endpoint_fails" {
  command = plan
  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:dns-alarms", disabled = ["inbound_capacity_status"] }
  }
  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------------------------
# Data-source checks
# ---------------------------------------------------------------------------------------------

run "vpc_dedicated_tenancy_fails" {
  command = plan
  override_data {
    target = data.aws_vpc.this[0]
    values = { instance_tenancy = "dedicated", cidr_block = "10.0.0.0/16" }
  }
  expect_failures = [data.aws_vpc.this]
}

run "subnet_in_other_vpc_fails" {
  command = plan
  override_data {
    target = data.aws_subnet.this["outbound-1"]
    values = { vpc_id = "vpc-0fedcba9876543210", availability_zone = "us-east-1b", cidr_block = "10.0.0.0/16", ipv6_cidr_block = "2001:db8:0:1::/64", ipv6_native = false }
  }
  expect_failures = [data.aws_subnet.this]
}

run "subnets_in_one_az_fail" {
  command = plan
  override_data {
    target = data.aws_subnet.this["outbound-1"]
    values = { vpc_id = "vpc-0123456789abcdef0", availability_zone = "us-east-1a", cidr_block = "10.0.0.0/16", ipv6_cidr_block = "2001:db8:0:1::/64", ipv6_native = false }
  }
  expect_failures = [aws_route53_resolver_endpoint.this]
}

run "ipv4_endpoint_on_ipv6_only_subnet_fails" {
  command = plan
  override_data {
    target = data.aws_subnet.this["outbound-1"]
    values = { vpc_id = "vpc-0123456789abcdef0", availability_zone = "us-east-1b", cidr_block = "", ipv6_cidr_block = "2001:db8:0:2::/64", ipv6_native = true }
  }
  expect_failures = [data.aws_subnet.this]
}

run "ipv6_endpoint_on_ipv4_subnet_fails" {
  command = plan
  variables {
    outbound = { create = true, ip_type = "IPV6" }
  }
  override_data {
    target = data.aws_subnet.this["outbound-0"]
    values = { vpc_id = "vpc-0123456789abcdef0", availability_zone = "us-east-1a", cidr_block = "10.0.0.0/16", ipv6_cidr_block = "", ipv6_native = false }
  }
  expect_failures = [data.aws_subnet.this]
}

run "fixed_ip_outside_subnet_fails" {
  command = plan
  variables {
    outbound = { create = true, ip_addresses = [{ ip = "10.0.1.10" }, { ip = "10.1.0.10" }] }
  }
  expect_failures = [data.aws_subnet.this]
}

run "destination_other_region_fails" {
  command = plan
  variables {
    logging = { destination_arn = "arn:aws:logs:us-west-2:111122223333:log-group:central-dns" }
  }
  expect_failures = [aws_route53_resolver_query_log_config.this]
}

# The caller identity and the key report an account other than the destination's (empty here:
# tests use one account ID only), so only the destination check fails.
run "destination_other_account_fails" {
  command = plan
  variables {
    logging = { destination_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/dns-logs" }
  }
  override_data {
    target = data.aws_caller_identity.current
    values = { account_id = "", arn = "arn:aws:iam::111122223333:role/terraform", user_id = "AROAEXAMPLEID:terraform" }
  }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = ""
    }
  }
  expect_failures = [aws_route53_resolver_query_log_config.this]
}

run "shared_rule_not_shared_with_me_fails" {
  command = plan
  variables {
    shared_rules = {
      corp = { rule_id = "rslvr-rr-0123456789abcdef0", owner_account_id = "111122223333", vpc_ids = { spoke = "vpc-0123456789abcdef0" } }
    }
  }
  override_data {
    target = data.aws_route53_resolver_rule.shared["corp"]
    values = { share_status = "NOT_SHARED", owner_id = "111122223333", rule_type = "FORWARD", arn = "arn:aws:route53resolver:us-east-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0" }
  }
  expect_failures = [data.aws_route53_resolver_rule.shared]
}

# The rule reports an owner other than the declared one (empty here: tests use one account ID only).
run "shared_rule_owner_mismatch_fails" {
  command = plan
  variables {
    shared_rules = {
      corp = { rule_id = "rslvr-rr-0123456789abcdef0", owner_account_id = "111122223333", vpc_ids = { spoke = "vpc-0123456789abcdef0" } }
    }
  }
  override_data {
    target = data.aws_route53_resolver_rule.shared["corp"]
    values = { share_status = "SHARED_WITH_ME", owner_id = "", rule_type = "FORWARD", arn = "arn:aws:route53resolver:us-east-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0" }
  }
  expect_failures = [data.aws_route53_resolver_rule.shared]
}

run "shared_rule_recursive_fails" {
  command = plan
  variables {
    shared_rules = {
      corp = { rule_id = "rslvr-rr-0123456789abcdef0", owner_account_id = "111122223333", vpc_ids = { spoke = "vpc-0123456789abcdef0" } }
    }
  }
  override_data {
    target = data.aws_route53_resolver_rule.shared["corp"]
    values = { share_status = "SHARED_WITH_ME", owner_id = "111122223333", rule_type = "RECURSIVE", arn = "arn:aws:route53resolver:us-east-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0" }
  }
  expect_failures = [data.aws_route53_resolver_rule.shared]
}
