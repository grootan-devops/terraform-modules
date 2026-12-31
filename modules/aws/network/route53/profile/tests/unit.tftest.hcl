variables {
  application = "shop"
  environment = "dev"
  name        = "dns"
}

mock_provider "aws" {
  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_resource "aws_route53profiles_profile" {
    defaults = { id = "rp-0123456789abcdef", arn = "arn:aws:route53profiles:eu-west-1:111122223333:profile/rp-0123456789abcdef" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_route53profiles_profile.this[0].name == "shop-dev-dns" && jsonencode(aws_route53profiles_profile.this[0].tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-dns" })
    error_message = "A profile with its name and tags."
  }

  assert {
    condition     = length(aws_route53profiles_resource_association.this) + length(aws_route53profiles_resource_association.firewall) + length(aws_route53profiles_association.this) == 0
    error_message = "Nothing is connected."
  }

  assert {
    condition     = output.id == "rp-0123456789abcdef" && output.arn == "arn:aws:route53profiles:eu-west-1:111122223333:profile/rp-0123456789abcdef"
    error_message = "The outputs must be there."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    tags                 = { Team = "network", Name = "x" }
    private_zones        = { corp = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ" }
    resolver_rules       = { corp = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0" }
    vpc_endpoints        = { ssm = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint/vpce-0123456789abcdef0" }
    query_log_configs    = { all = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-query-log-config/rqlc-0123456789abcdef" }
    firewall_rule_groups = { baseline = { arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef", priority = 100 } }
    vpcs                 = { main = "vpc-0123456789abcdef0", tools = "vpc-0123456789abcdef1" }
  }

  assert {
    condition     = jsonencode({ for key, item in aws_route53profiles_resource_association.this : key => [item.name, item.resource_arn, item.profile_id] }) == jsonencode({ "endpoint/ssm" = ["shop-dev-dns-endpoint-ssm", "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint/vpce-0123456789abcdef0", "rp-0123456789abcdef"], "logs/all" = ["shop-dev-dns-logs-all", "arn:aws:route53resolver:eu-west-1:111122223333:resolver-query-log-config/rqlc-0123456789abcdef", "rp-0123456789abcdef"], "rule/corp" = ["shop-dev-dns-rule-corp", "arn:aws:route53resolver:eu-west-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0", "rp-0123456789abcdef"], "zone/corp" = ["shop-dev-dns-zone-corp", "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ", "rp-0123456789abcdef"] })
    error_message = "Each setting must be in the profile."
  }

  assert {
    condition     = aws_route53profiles_resource_association.firewall["baseline"].resource_properties == "{\"priority\":100}" && aws_route53profiles_resource_association.firewall["baseline"].name == "shop-dev-dns-firewall-baseline" && aws_route53profiles_resource_association.firewall["baseline"].resource_arn == "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef" && aws_route53profiles_resource_association.firewall["baseline"].profile_id == "rp-0123456789abcdef"
    error_message = "The rule group needs its priority."
  }

  assert {
    condition     = jsonencode({ for key, item in aws_route53profiles_association.this : key => [item.name, item.resource_id, item.profile_id] }) == jsonencode({ main = ["shop-dev-dns-vpc-main", "vpc-0123456789abcdef0", "rp-0123456789abcdef"], tools = ["shop-dev-dns-vpc-tools", "vpc-0123456789abcdef1", "rp-0123456789abcdef"] })
    error_message = "Each VPC must use the profile."
  }

  assert {
    condition     = aws_route53profiles_association.this["main"].tags["Name"] == "shop-dev-dns-vpc-main" && aws_route53profiles_association.this["main"].tags["Team"] == "network" && aws_route53profiles_profile.this[0].tags["Name"] == "shop-dev-dns"
    error_message = "The governance tags win."
  }
}

run "new_priority" {
  command   = apply
  state_key = "all"

  variables {
    tags                 = { Team = "network", Name = "x" }
    private_zones        = { corp = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ" }
    resolver_rules       = { corp = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0" }
    vpc_endpoints        = { ssm = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint/vpce-0123456789abcdef0" }
    query_log_configs    = { all = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-query-log-config/rqlc-0123456789abcdef" }
    firewall_rule_groups = { baseline = { arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef", priority = 9900 } }
    vpcs                 = { main = "vpc-0123456789abcdef0", tools = "vpc-0123456789abcdef1" }
  }

  assert {
    condition     = jsondecode(aws_route53profiles_resource_association.firewall["baseline"].resource_properties).priority == 9900 && terraform_data.firewall_priority["baseline"].output == 9900
    error_message = "A new priority must reach AWS."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_route53profiles_profile.this[0].name == "shop-dev-dns" && jsonencode(aws_route53profiles_profile.this[0].tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-dns" })
    error_message = "A profile with its name and tags."
  }

  assert {
    condition     = length(aws_route53profiles_resource_association.this) + length(aws_route53profiles_resource_association.firewall) + length(aws_route53profiles_association.this) == 0
    error_message = "Nothing is connected."
  }

  assert {
    condition     = output.id == "rp-0123456789abcdef" && output.arn == "arn:aws:route53profiles:eu-west-1:111122223333:profile/rp-0123456789abcdef"
    error_message = "The outputs must be there."
  }
}

run "shared_profile" {
  command   = apply
  state_key = "shared"

  variables {
    existing_profile = { id = "rp-abcdef0123456789" }
    private_zones    = { corp = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ" }
    vpcs             = { main = "vpc-0123456789abcdef0" }
  }

  assert {
    condition     = length(aws_route53profiles_profile.this) == 0 && aws_route53profiles_association.this["main"].profile_id == "rp-abcdef0123456789" && aws_route53profiles_resource_association.this["zone/corp"].profile_id == "rp-abcdef0123456789" && output.id == "rp-abcdef0123456789" && output.arn == null
    error_message = "The module must use the profile that exists."
  }
}

run "long_and_odd_labels" {
  command   = apply
  state_key = "long"

  variables {
    vpcs = { "a.b c" = "vpc-0123456789abcdef0", (join("", [for index in range(60) : "x"])) = "vpc-0123456789abcdef1" }
  }

  assert {
    condition     = aws_route53profiles_association.this["a.b c"].name == "shop-dev-dns-vpc-a-b-c" && alltrue([for item in aws_route53profiles_association.this : length(item.name) <= 64]) && can(regex("^shop-dev-dns-vpc-x+-[0-9a-f]{5}$", aws_route53profiles_association.this[join("", [for index in range(60) : "x"])].name))
    error_message = "Long names are cut and end in a hash."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    tags                 = null
    existing_profile     = null
    vpcs                 = null
    private_zones        = null
    resolver_rules       = null
    firewall_rule_groups = null
    vpc_endpoints        = null
    query_log_configs    = null
  }

  assert {
    condition     = length(aws_route53profiles_profile.this) == 1 && length(aws_route53profiles_resource_association.this) == 0
    error_message = "Null must be the same as not set."
  }
}

run "most_values" {
  command   = apply
  state_key = "most"

  variables {
    query_log_configs    = { a = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-query-log-config/rqlc-0123456789abcdef0", b = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-query-log-config/rqlc-0123456789abcdef1" }
    firewall_rule_groups = { for index in range(5) : "g${index}" => { arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef${index}", priority = 100 + index } }
  }

  assert {
    condition     = length(aws_route53profiles_resource_association.this) == 2 && length(aws_route53profiles_resource_association.firewall) == 5
    error_message = "The highest numbers must work."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  variables {
    resolver_rules = { a = "arn:aws-cn:route53resolver:cn-north-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0" }
  }

  assert {
    condition     = length(aws_route53profiles_resource_association.this) == 1
    error_message = "ARNs of other partitions must work."
  }
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "application_digit_fails" {
  command = plan

  variables {
    application = "1a"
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
    name = join("", [for index in range(64) : "a"])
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

run "tags_key_fails" {
  command = plan

  variables {
    tags = { "a*" = "v" }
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

run "existing_profile_fails" {
  command = plan

  variables {
    existing_profile = { id = "x" }
  }

  expect_failures = [var.existing_profile]
}

run "vpcs_fails" {
  command = plan

  variables {
    vpcs = { a = "x" }
  }

  expect_failures = [var.vpcs]
}

run "vpcs_twice_fails" {
  command = plan

  variables {
    vpcs = { a = "vpc-0123456789abcdef0", b = "vpc-0123456789abcdef0" }
  }

  expect_failures = [var.vpcs]
}

run "private_zones_fails" {
  command = plan

  variables {
    private_zones = { a = "x" }
  }

  expect_failures = [var.private_zones]
}

run "private_zones_twice_fails" {
  command = plan

  variables {
    private_zones = { a = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ", b = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ" }
  }

  expect_failures = [var.private_zones]
}

run "resolver_rules_fails" {
  command = plan

  variables {
    resolver_rules = { a = "x" }
  }

  expect_failures = [var.resolver_rules]
}

run "resolver_rules_twice_fails" {
  command = plan

  variables {
    resolver_rules = { a = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0", b = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0" }
  }

  expect_failures = [var.resolver_rules]
}

run "vpc_endpoints_fails" {
  command = plan

  variables {
    vpc_endpoints = { a = "x" }
  }

  expect_failures = [var.vpc_endpoints]
}

run "vpc_endpoints_twice_fails" {
  command = plan

  variables {
    vpc_endpoints = { a = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint/vpce-0123456789abcdef0", b = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint/vpce-0123456789abcdef0" }
  }

  expect_failures = [var.vpc_endpoints]
}

run "query_log_configs_fails" {
  command = plan

  variables {
    query_log_configs = { a = "x" }
  }

  expect_failures = [var.query_log_configs]
}

run "query_log_configs_twice_fails" {
  command = plan

  variables {
    query_log_configs = { a = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-query-log-config/rqlc-0123456789abcdef", b = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-query-log-config/rqlc-0123456789abcdef" }
  }

  expect_failures = [var.query_log_configs]
}

run "query_log_configs_count_fails" {
  command = plan

  variables {
    query_log_configs = { for index in range(3) : "a${index}" => "arn:aws:route53resolver:eu-west-1:111122223333:resolver-query-log-config/rqlc-0123456789abcdef${index}" }
  }

  expect_failures = [var.query_log_configs]
}

run "firewall_count_fails" {
  command = plan

  variables {
    firewall_rule_groups = { for index in range(6) : "g${index}" => { arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef${index}", priority = 100 + index } }
  }

  expect_failures = [var.firewall_rule_groups]
}

run "firewall_arn_fails" {
  command = plan

  variables {
    firewall_rule_groups = { a = { arn = "x", priority = 100 } }
  }

  expect_failures = [var.firewall_rule_groups]
}

run "firewall_priority_low_fails" {
  command = plan

  variables {
    firewall_rule_groups = { a = { arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef", priority = 99 } }
  }

  expect_failures = [var.firewall_rule_groups]
}

run "firewall_priority_high_fails" {
  command = plan

  variables {
    firewall_rule_groups = { a = { arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef", priority = 9901 } }
  }

  expect_failures = [var.firewall_rule_groups]
}

run "firewall_same_priority_fails" {
  command = plan

  variables {
    firewall_rule_groups = { a = { arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef0", priority = 100 }, b = { arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef1", priority = 100 } }
  }

  expect_failures = [var.firewall_rule_groups]
}

run "firewall_same_arn_fails" {
  command = plan

  variables {
    firewall_rule_groups = { a = { arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef", priority = 100 }, b = { arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef", priority = 101 } }
  }

  expect_failures = [var.firewall_rule_groups]
}

run "other_region_fails" {
  command = plan

  variables {
    resolver_rules = { a = "arn:aws:route53resolver:us-east-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0" }
  }

  expect_failures = [aws_route53profiles_resource_association.this]
}

run "firewall_other_region_fails" {
  command = plan

  variables {
    firewall_rule_groups = { a = { arn = "arn:aws:route53resolver:us-east-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef", priority = 100 } }
  }

  expect_failures = [aws_route53profiles_resource_association.firewall]
}
