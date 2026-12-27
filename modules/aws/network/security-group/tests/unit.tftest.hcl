variables {
  application = "shop"
  environment = "dev"
  name        = "web"
  vpc_id      = "vpc-0123456789abcdef0"
}

mock_provider "aws" {
  mock_resource "aws_security_group" {
    defaults = {
      id  = "sg-0123456789abcdef0"
      arn = "arn:aws:ec2:us-east-1:111122223333:security-group/sg-0123456789abcdef0"
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) + length(aws_vpc_security_group_egress_rule.this) + length(aws_vpc_security_group_rules_exclusive.this) + length(aws_vpc_security_group_vpc_association.this) == 0
    error_message = "Only the group may exist by default, with no rule in either direction."
  }

  assert {
    condition     = aws_security_group.this.name_prefix == "shop-dev-web-" && aws_security_group.this.description == "shop-dev-web" && aws_security_group.this.vpc_id == "vpc-0123456789abcdef0"
    error_message = "The name, description and VPC must follow the inputs."
  }

  assert {
    condition     = aws_security_group.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-web", ManagedBy = "Terraform" })
    error_message = "The group needs the four governance tags."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "environment_staging" {
  command = plan

  variables {
    environment = "staging"
  }

  assert {
    condition     = aws_security_group.this.name_prefix == "shop-staging-web-"
    error_message = "The environment must only change the name."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_security_group.this.name_prefix == "shop-prod-web-" && length(aws_vpc_security_group_egress_rule.this) == 0
    error_message = "The environment must only change the name."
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

run "application_sg_prefix" {
  command = plan

  variables {
    application = "SG-shop"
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
    name = "my web"
  }

  expect_failures = [var.name]
}

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%119s", ""), " ", "x")
  }

  assert {
    condition     = length(local.rendered_name) == 128
    error_message = "128 characters must be accepted."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%120s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "tags_merge" {
  command = plan

  variables {
    ingress = { s = { cidr_ipv4 = "10.0.0.0/8", from_port = 443 } }
    tags    = { Team = "shop", Name = "other" }
  }

  assert {
    condition     = aws_security_group.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-web", ManagedBy = "Terraform", Team = "shop" })
    error_message = "Caller tags must be kept and governance tags must win."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["s"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-web-ingress-s", ManagedBy = "Terraform", Team = "shop" })
    error_message = "A rule must carry the tags with its own name."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    tags = { for i in range(46) : "key${i}" => replace(format("%256s", ""), " ", "v") }
  }

  assert {
    condition     = length(aws_security_group.this.tags) == 50
    error_message = "46 caller tags must be accepted."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "bad*key" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_key" {
  command = plan

  variables {
    tags = { (replace(format("%129s", ""), " ", "k")) = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    tags = { a = replace(format("%257s", ""), " ", "v") }
  }

  expect_failures = [var.tags]
}

run "tags_null_value" {
  command = plan

  variables {
    tags = { a = null }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "vpc_id_not_an_id" {
  command = plan

  variables {
    vpc_id = "main"
  }

  expect_failures = [var.vpc_id]
}

run "description_set" {
  command = plan

  variables {
    description = "Web servers: HTTP & HTTPS"
  }

  assert {
    condition     = aws_security_group.this.description == "Web servers: HTTP & HTTPS"
    error_message = "The description must reach the group."
  }
}

run "description_at_limit" {
  command = plan

  variables {
    description = replace(format("%255s", ""), " ", "d")
  }

  assert {
    condition     = length(aws_security_group.this.description) == 255
    error_message = "255 characters must be accepted."
  }
}

run "description_too_long" {
  command = plan

  variables {
    description = replace(format("%256s", ""), " ", "d")
  }

  expect_failures = [var.description]
}

run "description_empty" {
  command = plan

  variables {
    description = ""
  }

  expect_failures = [var.description]
}

run "description_bad_character" {
  command = plan

  variables {
    description = "the web's group"
  }

  expect_failures = [var.description]
}

run "ingress_cidr_ipv4" {
  command = apply

  variables {
    ingress = { https = { cidr_ipv4 = "10.0.0.0/8", from_port = 443, description = "HTTPS inside" } }
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["https"].security_group_id == "sg-0123456789abcdef0" && aws_vpc_security_group_ingress_rule.this["https"].cidr_ipv4 == "10.0.0.0/8" && aws_vpc_security_group_ingress_rule.this["https"].ip_protocol == "tcp" && aws_vpc_security_group_ingress_rule.this["https"].from_port == 443 && aws_vpc_security_group_ingress_rule.this["https"].to_port == 443 && aws_vpc_security_group_ingress_rule.this["https"].description == "HTTPS inside"
    error_message = "The rule must be tcp, with to_port from from_port."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["https"].cidr_ipv6 == null && aws_vpc_security_group_ingress_rule.this["https"].prefix_list_id == null && aws_vpc_security_group_ingress_rule.this["https"].referenced_security_group_id == null && length(aws_vpc_security_group_egress_rule.this) == 0
    error_message = "The rule must have one source only, and no outbound rule may exist."
  }
}

run "ingress_every_source" {
  command = apply

  variables {
    ingress = {
      v4    = { cidr_ipv4 = "10.0.0.0/8", from_port = 80 }
      v6    = { cidr_ipv6 = "2001:db8::/32", from_port = 80 }
      list  = { prefix_list_id = "pl-0123456789abcdef0", from_port = 80 }
      group = { security_group_id = "sg-0aaaaaaaaaaaaaaaa", from_port = 80 }
      self  = { self = true, from_port = 80 }
    }
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) == 5
    error_message = "Every kind of source or destination must be accepted."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["v4"].cidr_ipv4 == "10.0.0.0/8" && aws_vpc_security_group_ingress_rule.this["v6"].cidr_ipv6 == "2001:db8::/32" && aws_vpc_security_group_ingress_rule.this["list"].prefix_list_id == "pl-0123456789abcdef0"
    error_message = "The ranges and the list must reach the rules."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["group"].referenced_security_group_id == "sg-0aaaaaaaaaaaaaaaa" && aws_vpc_security_group_ingress_rule.this["self"].referenced_security_group_id == "sg-0123456789abcdef0" && aws_vpc_security_group_ingress_rule.this["v4"].referenced_security_group_id == null
    error_message = "A group rule names the other group, and self names this group."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["self"].tags.Name == "shop-dev-web-ingress-self"
    error_message = "The Name tag must say direction and key."
  }
}

run "egress_every_source" {
  command = apply

  variables {
    egress = {
      v4    = { cidr_ipv4 = "10.0.0.0/8", from_port = 80 }
      v6    = { cidr_ipv6 = "2001:db8::/32", from_port = 80 }
      list  = { prefix_list_id = "pl-0123456789abcdef0", from_port = 80 }
      group = { security_group_id = "sg-0aaaaaaaaaaaaaaaa", from_port = 80 }
      self  = { self = true, from_port = 80 }
    }
  }

  assert {
    condition     = length(aws_vpc_security_group_egress_rule.this) == 5
    error_message = "Every kind of source or destination must be accepted."
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.this["v4"].cidr_ipv4 == "10.0.0.0/8" && aws_vpc_security_group_egress_rule.this["v6"].cidr_ipv6 == "2001:db8::/32" && aws_vpc_security_group_egress_rule.this["list"].prefix_list_id == "pl-0123456789abcdef0"
    error_message = "The ranges and the list must reach the rules."
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.this["group"].referenced_security_group_id == "sg-0aaaaaaaaaaaaaaaa" && aws_vpc_security_group_egress_rule.this["self"].referenced_security_group_id == "sg-0123456789abcdef0" && aws_vpc_security_group_egress_rule.this["v4"].referenced_security_group_id == null
    error_message = "A group rule names the other group, and self names this group."
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.this["self"].tags.Name == "shop-dev-web-egress-self"
    error_message = "The Name tag must say direction and key."
  }
}

run "public_rules" {
  command = plan

  variables {
    ingress = {
      v4 = { cidr_ipv4 = "0.0.0.0/0", from_port = 443 }
      v6 = { cidr_ipv6 = "::/0", from_port = 443 }
    }
    egress = { all = { cidr_ipv4 = "0.0.0.0/0", protocol = "-1" } }
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["v4"].cidr_ipv4 == "0.0.0.0/0" && aws_vpc_security_group_ingress_rule.this["v6"].cidr_ipv6 == "::/0" && aws_vpc_security_group_egress_rule.this["all"].cidr_ipv4 == "0.0.0.0/0"
    error_message = "A public rule that the caller writes must be created as written."
  }
}

run "other_account_group" {
  command = plan

  variables {
    ingress = { peer = { security_group_id = "444455556666/sg-0aaaaaaaaaaaaaaaa", from_port = 5432 } }
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["peer"].referenced_security_group_id == "444455556666/sg-0aaaaaaaaaaaaaaaa"
    error_message = "A group of another account must be accepted."
  }
}

run "protocols" {
  command = plan

  variables {
    ingress = {
      all   = { cidr_ipv4 = "10.0.0.0/8", protocol = "-1" }
      ping  = { cidr_ipv4 = "10.0.0.0/8", protocol = "icmp" }
      echo  = { cidr_ipv4 = "10.0.0.0/8", protocol = "icmp", from_port = 8, to_port = 0 }
      type  = { cidr_ipv4 = "10.0.0.0/8", protocol = "icmp", from_port = 3 }
      ping6 = { cidr_ipv6 = "2001:db8::/32", protocol = "icmpv6" }
      esp   = { cidr_ipv4 = "10.0.0.0/8", protocol = "50" }
      udp   = { cidr_ipv4 = "10.0.0.0/8", protocol = "udp", from_port = 0, to_port = 65535 }
    }
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["all"].ip_protocol == "-1" && aws_vpc_security_group_ingress_rule.this["all"].from_port == null && aws_vpc_security_group_ingress_rule.this["all"].to_port == null
    error_message = "All protocols take no ports."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["ping"].from_port == -1 && aws_vpc_security_group_ingress_rule.this["ping"].to_port == -1 && aws_vpc_security_group_ingress_rule.this["ping6"].from_port == -1 && aws_vpc_security_group_ingress_rule.this["ping6"].to_port == -1
    error_message = "ICMP without type and code means all of them."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["echo"].from_port == 8 && aws_vpc_security_group_ingress_rule.this["echo"].to_port == 0 && aws_vpc_security_group_ingress_rule.this["type"].from_port == 3 && aws_vpc_security_group_ingress_rule.this["type"].to_port == -1
    error_message = "Type and code must reach the rule."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["esp"].ip_protocol == "50" && aws_vpc_security_group_ingress_rule.this["esp"].from_port == null && aws_vpc_security_group_ingress_rule.this["udp"].from_port == 0 && aws_vpc_security_group_ingress_rule.this["udp"].to_port == 65535
    error_message = "Protocol numbers take no ports, and the port limits are accepted."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags             = null
    description      = null
    ingress          = null
    egress           = null
    rules_exclusive  = null
    vpc_associations = null
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) + length(aws_vpc_security_group_egress_rule.this) + length(aws_vpc_security_group_rules_exclusive.this) + length(aws_vpc_security_group_vpc_association.this) == 0 && aws_security_group.this.description == "shop-dev-web"
    error_message = "A null input must behave as if it was not set."
  }
}

run "null_rule_fields" {
  command = plan

  variables {
    ingress = { s = { cidr_ipv4 = "10.0.0.0/8", cidr_ipv6 = null, prefix_list_id = null, security_group_id = null, self = null, protocol = null, from_port = 443, to_port = null, description = null } }
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["s"].ip_protocol == "tcp" && aws_vpc_security_group_ingress_rule.this["s"].to_port == 443 && aws_vpc_security_group_ingress_rule.this["s"].description == null && aws_vpc_security_group_ingress_rule.this["s"].referenced_security_group_id == null
    error_message = "Null fields must take their defaults."
  }
}

run "rules_exclusive_on" {
  state_key = "exclusive"
  command   = apply

  variables {
    ingress         = { in = { cidr_ipv4 = "10.0.0.0/8", from_port = 443 } }
    egress          = { out = { cidr_ipv4 = "10.0.0.0/8", from_port = 5432 } }
    rules_exclusive = true
  }

  assert {
    condition     = aws_vpc_security_group_rules_exclusive.this[0].security_group_id == aws_security_group.this.id
    error_message = "The exclusive list must belong to the group."
  }

  assert {
    condition     = aws_vpc_security_group_rules_exclusive.this[0].ingress_rule_ids == toset([aws_vpc_security_group_ingress_rule.this["in"].id]) && aws_vpc_security_group_rules_exclusive.this[0].egress_rule_ids == toset([aws_vpc_security_group_egress_rule.this["out"].id])
    error_message = "Exactly the rules of the module must be listed."
  }
}

run "rules_exclusive_off" {
  state_key = "exclusive"
  command   = apply

  variables {
    ingress         = { in = { cidr_ipv4 = "10.0.0.0/8", from_port = 443 } }
    egress          = { out = { cidr_ipv4 = "10.0.0.0/8", from_port = 5432 } }
    rules_exclusive = false
  }

  assert {
    condition     = length(aws_vpc_security_group_rules_exclusive.this) == 0 && length(aws_vpc_security_group_ingress_rule.this) == 1 && length(aws_vpc_security_group_egress_rule.this) == 1 && aws_security_group.this.id == "sg-0123456789abcdef0"
    error_message = "Turning it off must keep the group and the rules."
  }
}

run "rules_exclusive_without_rules" {
  command = apply

  variables {
    rules_exclusive = true
  }

  assert {
    condition     = length(aws_vpc_security_group_rules_exclusive.this[0].ingress_rule_ids) == 0 && length(aws_vpc_security_group_rules_exclusive.this[0].egress_rule_ids) == 0
    error_message = "A group without rules must be kept empty."
  }
}

run "vpc_associations_on" {
  state_key = "vpcs"
  command   = apply

  variables {
    vpc_associations = { tools = "vpc-0aaaaaaaaaaaaaaaa", data = "vpc-0bbbbbbbbbbbbbbbb" }
  }

  assert {
    condition     = length(aws_vpc_security_group_vpc_association.this) == 2 && aws_vpc_security_group_vpc_association.this["tools"].vpc_id == "vpc-0aaaaaaaaaaaaaaaa" && aws_vpc_security_group_vpc_association.this["tools"].security_group_id == aws_security_group.this.id
    error_message = "Each VPC must be associated with the group."
  }
}

run "vpc_associations_off" {
  state_key = "vpcs"
  command   = apply

  assert {
    condition     = length(aws_vpc_security_group_vpc_association.this) == 0 && aws_security_group.this.id == "sg-0123456789abcdef0"
    error_message = "Removing the VPCs must keep the group."
  }
}

run "vpc_associations_bad_key" {
  command = plan

  variables {
    vpc_associations = { "my tools" = "vpc-0aaaaaaaaaaaaaaaa" }
  }

  expect_failures = [var.vpc_associations]
}

run "vpc_associations_bad_id" {
  command = plan

  variables {
    vpc_associations = { tools = "tools" }
  }

  expect_failures = [var.vpc_associations]
}

run "vpc_associations_null_id" {
  command = plan

  variables {
    vpc_associations = { tools = null }
  }

  expect_failures = [var.vpc_associations]
}

run "vpc_associations_own_vpc" {
  command = plan

  variables {
    vpc_associations = { tools = "vpc-0123456789abcdef0" }
  }

  expect_failures = [var.vpc_associations]
}

run "vpc_associations_twice" {
  command = plan

  variables {
    vpc_associations = { a = "vpc-0aaaaaaaaaaaaaaaa", b = "vpc-0aaaaaaaaaaaaaaaa" }
  }

  expect_failures = [var.vpc_associations]
}

run "outputs" {
  command = apply

  assert {
    condition     = output.id == "sg-0123456789abcdef0" && output.arn == "arn:aws:ec2:us-east-1:111122223333:security-group/sg-0123456789abcdef0"
    error_message = "The outputs must give ID and ARN."
  }
}

run "ingress_bad_key" {
  command = plan

  variables {
    ingress = { "a b" = { cidr_ipv4 = "10.0.0.0/8", from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_long_key" {
  command = plan

  variables {
    ingress = { (replace(format("%65s", ""), " ", "k")) = { cidr_ipv4 = "10.0.0.0/8", from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_null_rule" {
  command = plan

  variables {
    ingress = { a = null }
  }

  expect_failures = [var.ingress]
}

run "ingress_no_source" {
  command = plan

  variables {
    ingress = { a = { from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_two_sources" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", prefix_list_id = "pl-0123456789abcdef0", from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_self_and_range" {
  command = plan

  variables {
    ingress = { a = { self = true, cidr_ipv4 = "10.0.0.0/8", from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_ipv4_host_bits" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.1/8", from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_ipv4_not_a_range" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.1", from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_ipv4_given_ipv6" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "::/0", from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_ipv6_host_bits" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv6 = "2001:db8::1/32", from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_ipv6_given_ipv4" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv6 = "10.0.0.0/8", from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_prefix_list_id" {
  command = plan

  variables {
    ingress = { a = { prefix_list_id = "offices", from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_group_id" {
  command = plan

  variables {
    ingress = { a = { security_group_id = "app", from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_protocol_name" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "all" } }
  }

  expect_failures = [var.ingress]
}

run "ingress_protocol_number_of_tcp" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "6" } }
  }

  expect_failures = [var.ingress]
}

run "ingress_protocol_number_too_high" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "256" } }
  }

  expect_failures = [var.ingress]
}

run "ingress_tcp_without_port" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8" } }
  }

  expect_failures = [var.ingress]
}

run "ingress_port_order" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = 443, to_port = 80 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_port_too_high" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = 80, to_port = 65536 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_port_negative" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = -1 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_port_fraction" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = 80.5 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_icmp_code_without_type" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "icmp", to_port = 0 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_icmp_type_too_high" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "icmp", from_port = 256 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_all_with_port" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "-1", from_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_number_with_port" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "50", to_port = 443 } }
  }

  expect_failures = [var.ingress]
}

run "ingress_description_character" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = 443, description = "web | api" } }
  }

  expect_failures = [var.ingress]
}

run "ingress_description_too_long" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = 443, description = replace(format("%256s", ""), " ", "d") } }
  }

  expect_failures = [var.ingress]
}

run "ingress_same_rule_twice" {
  command = plan

  variables {
    ingress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = 443 }, b = { cidr_ipv4 = "10.0.0.0/8", from_port = 443, to_port = 443, description = "again" } }
  }

  expect_failures = [var.ingress]
}

run "egress_bad_key" {
  command = plan

  variables {
    egress = { "a b" = { cidr_ipv4 = "10.0.0.0/8", from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_long_key" {
  command = plan

  variables {
    egress = { (replace(format("%65s", ""), " ", "k")) = { cidr_ipv4 = "10.0.0.0/8", from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_null_rule" {
  command = plan

  variables {
    egress = { a = null }
  }

  expect_failures = [var.egress]
}

run "egress_no_source" {
  command = plan

  variables {
    egress = { a = { from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_two_sources" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", prefix_list_id = "pl-0123456789abcdef0", from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_self_and_range" {
  command = plan

  variables {
    egress = { a = { self = true, cidr_ipv4 = "10.0.0.0/8", from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_ipv4_host_bits" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.1/8", from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_ipv4_not_a_range" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.1", from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_ipv4_given_ipv6" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "::/0", from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_ipv6_host_bits" {
  command = plan

  variables {
    egress = { a = { cidr_ipv6 = "2001:db8::1/32", from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_ipv6_given_ipv4" {
  command = plan

  variables {
    egress = { a = { cidr_ipv6 = "10.0.0.0/8", from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_prefix_list_id" {
  command = plan

  variables {
    egress = { a = { prefix_list_id = "offices", from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_group_id" {
  command = plan

  variables {
    egress = { a = { security_group_id = "app", from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_protocol_name" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "all" } }
  }

  expect_failures = [var.egress]
}

run "egress_protocol_number_of_tcp" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "6" } }
  }

  expect_failures = [var.egress]
}

run "egress_protocol_number_too_high" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "256" } }
  }

  expect_failures = [var.egress]
}

run "egress_tcp_without_port" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8" } }
  }

  expect_failures = [var.egress]
}

run "egress_port_order" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = 443, to_port = 80 } }
  }

  expect_failures = [var.egress]
}

run "egress_port_too_high" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = 80, to_port = 65536 } }
  }

  expect_failures = [var.egress]
}

run "egress_port_negative" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = -1 } }
  }

  expect_failures = [var.egress]
}

run "egress_port_fraction" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = 80.5 } }
  }

  expect_failures = [var.egress]
}

run "egress_icmp_code_without_type" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "icmp", to_port = 0 } }
  }

  expect_failures = [var.egress]
}

run "egress_icmp_type_too_high" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "icmp", from_port = 256 } }
  }

  expect_failures = [var.egress]
}

run "egress_all_with_port" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "-1", from_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_number_with_port" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", protocol = "50", to_port = 443 } }
  }

  expect_failures = [var.egress]
}

run "egress_description_character" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = 443, description = "web | api" } }
  }

  expect_failures = [var.egress]
}

run "egress_description_too_long" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = 443, description = replace(format("%256s", ""), " ", "d") } }
  }

  expect_failures = [var.egress]
}

run "egress_same_rule_twice" {
  command = plan

  variables {
    egress = { a = { cidr_ipv4 = "10.0.0.0/8", from_port = 443 }, b = { cidr_ipv4 = "10.0.0.0/8", from_port = 443, to_port = 443, description = "again" } }
  }

  expect_failures = [var.egress]
}
