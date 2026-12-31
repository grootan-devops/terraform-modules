variables {
  application = "shop"
  environment = "dev"
  name        = "net"
}

mock_provider "aws" {
  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_resource "aws_vpc_ipam" {
    defaults = {
      id                       = "ipam-0123456789abcdef0"
      arn                      = "arn:aws:ec2::111122223333:ipam/ipam-0123456789abcdef0"
      private_default_scope_id = "ipam-scope-0aaaaaaaaaaaaaaaa"
      public_default_scope_id  = "ipam-scope-0bbbbbbbbbbbbbbbb"
    }
  }

  mock_resource "aws_vpc_ipam_scope" {
    defaults = { id = "ipam-scope-0cccccccccccccccc" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_vpc_ipam.this[0].tier == "free" && aws_vpc_ipam.this[0].metered_account == "ipam-owner" && aws_vpc_ipam.this[0].enable_private_gua == false
    error_message = "The free plan must be sent to AWS, with the defaults."
  }

  assert {
    condition     = toset([for region in aws_vpc_ipam.this[0].operating_regions : region.region_name]) == toset(["eu-west-1"])
    error_message = "Only the Region of the provider must be watched."
  }

  assert {
    condition     = aws_vpc_ipam.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-net", ManagedBy = "Terraform" })
    error_message = "The four governance tags must be set."
  }

  assert {
    condition     = length(aws_vpc_ipam_scope.this) + length(aws_vpc_ipam_pool.top) + length(aws_vpc_ipam_pool.second) + length(aws_vpc_ipam_pool.third) + length(aws_vpc_ipam_pool_cidr.top) + length(aws_vpc_ipam_pool_cidr.second) + length(aws_vpc_ipam_pool_cidr.third) + length(aws_vpc_ipam_pool_cidr_allocation.this) + length(aws_vpc_ipam_resource_discovery.this) + length(aws_vpc_ipam_resource_discovery_association.this) + length(aws_vpc_ipam_organization_admin_account.this) + length(module.alarms.alarm_arns) == 0
    error_message = "Nothing optional may exist by default."
  }

  assert {
    condition     = aws_vpc_ipam.this[0].cascade == null
    error_message = "A delete must never take used ranges with it."
  }
}

run "nulls_are_defaults" {
  command = apply

  variables {
    tags                       = null
    enabled                    = null
    delegated_admin_account_id = null
    tier                       = null
    description                = null
    operating_regions          = null
    metered_account            = null
    allow_private_ipv6_gua     = null
    scopes                     = null
    pools                      = null
    reservations               = null
    resource_discovery_ids     = null
    resource_discovery         = null
    alarms                     = null
  }

  assert {
    condition     = aws_vpc_ipam.this[0].tier == "free" && aws_vpc_ipam.this[0].metered_account == "ipam-owner" && aws_vpc_ipam.this[0].enable_private_gua == false
    error_message = "The free plan must be sent to AWS, with the defaults."
  }

  assert {
    condition     = toset([for region in aws_vpc_ipam.this[0].operating_regions : region.region_name]) == toset(["eu-west-1"])
    error_message = "Only the Region of the provider must be watched."
  }

  assert {
    condition     = aws_vpc_ipam.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-net", ManagedBy = "Terraform" })
    error_message = "The four governance tags must be set."
  }

  assert {
    condition     = length(aws_vpc_ipam_scope.this) + length(aws_vpc_ipam_pool.top) + length(aws_vpc_ipam_pool.second) + length(aws_vpc_ipam_pool.third) + length(aws_vpc_ipam_pool_cidr.top) + length(aws_vpc_ipam_pool_cidr.second) + length(aws_vpc_ipam_pool_cidr.third) + length(aws_vpc_ipam_pool_cidr_allocation.this) + length(aws_vpc_ipam_resource_discovery.this) + length(aws_vpc_ipam_resource_discovery_association.this) + length(aws_vpc_ipam_organization_admin_account.this) + length(module.alarms.alarm_arns) == 0
    error_message = "Nothing optional may exist by default."
  }
}

run "null_fields_are_defaults" {
  command = apply

  variables {
    tier   = "advanced"
    scopes = { lab = { description = null } }
    pools = {
      private = {
        parent                = null
        cidrs                 = null
        locale                = null
        description           = null
        scope                 = null
        address_family        = null
        amazon_netmask_length = null
        publicly_advertisable = null
        allocation_rules      = null
      }

      rules = {
        allocation_rules = {
          min_netmask_length     = null
          default_netmask_length = null
          max_netmask_length     = null
          required_tags          = null
          auto_import            = null
        }
      }
    }
    alarms = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = alltrue([for pool in values(aws_vpc_ipam_pool.top) : pool.address_family == "ipv4" && pool.auto_import == false && pool.publicly_advertisable == null && pool.aws_service == null && pool.public_ip_source == null && pool.ipam_scope_id == "ipam-scope-0aaaaaaaaaaaaaaaa"])
    error_message = "A null field must behave as if it was not set."
  }

  assert {
    condition     = length(aws_vpc_ipam_pool_cidr.top) == 0 && length(module.alarms.alarm_arns) == 0
    error_message = "No range and no alarm without a value."
  }
}

run "everything" {
  command = apply

  state_key = "full"

  variables {
    tags                   = { Team = "network", Name = "other" }
    tier                   = "advanced"
    description            = "Address plan"
    operating_regions      = ["eu-west-1", "us-east-1"]
    metered_account        = "resource-owner"
    allow_private_ipv6_gua = true
    scopes                 = { lab = { description = "Never connected" } }
    pools = {
      private = { cidrs = ["10.0.0.0/8", "172.16.0.0/12"], description = "All" }
      eu      = { parent = "private", locale = "eu-west-1", cidrs = ["10.16.0.0/12"] }
      us      = { parent = "private", locale = "us-east-1", cidrs = ["10.0.0.0/12"] }
      lab     = { scope = "lab", cidrs = ["10.0.0.0/8"] }

      prod = {
        parent = "eu"
        cidrs  = ["10.16.0.0/14"]

        allocation_rules = {
          min_netmask_length     = 16
          default_netmask_length = 20
          max_netmask_length     = 24
          required_tags          = { Environment = "prod" }
          auto_import            = true
        }
      }
    }
    reservations = {
      data-centre = { pool = "private", cidr = "10.200.0.0/16", description = "Frankfurt" }
      legacy      = { pool = "us", cidr = "10.1.0.0/16" }
    }
    resource_discovery_ids = { partner = "ipam-res-disco-0123456789abcdef0" }
  }

  assert {
    condition     = aws_vpc_ipam.this[0].tier == "advanced" && aws_vpc_ipam.this[0].description == "Address plan" && aws_vpc_ipam.this[0].metered_account == "resource-owner" && aws_vpc_ipam.this[0].enable_private_gua == true
    error_message = "Every IPAM input must reach AWS."
  }

  assert {
    condition     = toset([for region in aws_vpc_ipam.this[0].operating_regions : region.region_name]) == toset(["eu-west-1", "us-east-1"])
    error_message = "Every operating Region must be set."
  }

  assert {
    condition     = aws_vpc_ipam.this[0].tags["Team"] == "network" && aws_vpc_ipam.this[0].tags["Name"] == "shop-dev-net"
    error_message = "Own tags are added, and governance tags win."
  }

  assert {
    condition     = aws_vpc_ipam_scope.this["lab"].ipam_id == aws_vpc_ipam.this[0].id && aws_vpc_ipam_scope.this["lab"].description == "Never connected" && aws_vpc_ipam_scope.this["lab"].tags["Name"] == "shop-dev-net-lab"
    error_message = "The scope must belong to the IPAM."
  }

  assert {
    condition     = coalesce(aws_vpc_ipam_pool.top["private"].locale, "None") == "None" && aws_vpc_ipam_pool.top["private"].source_ipam_pool_id == null && aws_vpc_ipam_pool.top["private"].description == "All" && aws_vpc_ipam_pool.top["private"].ipam_scope_id == aws_vpc_ipam.this[0].private_default_scope_id
    error_message = "The top pool has no Region and no parent."
  }

  assert {
    condition     = aws_vpc_ipam_pool.top["lab"].ipam_scope_id == aws_vpc_ipam_scope.this["lab"].id
    error_message = "A pool must go into its scope, where the same addresses are allowed."
  }

  assert {
    condition     = aws_vpc_ipam_pool.second["eu"].source_ipam_pool_id == aws_vpc_ipam_pool.top["private"].id && aws_vpc_ipam_pool.second["eu"].locale == "eu-west-1" && aws_vpc_ipam_pool.second["us"].locale == "us-east-1"
    error_message = "The second level must hang below the top pool."
  }

  assert {
    condition     = aws_vpc_ipam_pool.third["prod"].source_ipam_pool_id == aws_vpc_ipam_pool.second["eu"].id && aws_vpc_ipam_pool.third["prod"].locale == "eu-west-1" && aws_vpc_ipam_pool.third["prod"].ipam_scope_id == aws_vpc_ipam.this[0].private_default_scope_id
    error_message = "The third level must hang below the second, and take over locale and scope."
  }

  assert {
    condition     = aws_vpc_ipam_pool.third["prod"].allocation_min_netmask_length == 16 && aws_vpc_ipam_pool.third["prod"].allocation_default_netmask_length == 20 && aws_vpc_ipam_pool.third["prod"].allocation_max_netmask_length == 24 && aws_vpc_ipam_pool.third["prod"].allocation_resource_tags == tomap({ Environment = "prod" }) && aws_vpc_ipam_pool.third["prod"].auto_import == true
    error_message = "Every allocation rule must reach the pool."
  }

  assert {
    condition     = aws_vpc_ipam_pool.third["prod"].tags["Name"] == "shop-dev-net-prod" && aws_vpc_ipam_pool.third["prod"].tags["ManagedBy"] == "Terraform"
    error_message = "Pools need their own name and tags."
  }

  assert {
    condition     = toset(keys(aws_vpc_ipam_pool_cidr.top)) == toset(["private/10.0.0.0/8", "private/172.16.0.0/12", "lab/10.0.0.0/8"]) && toset(keys(aws_vpc_ipam_pool_cidr.second)) == toset(["eu/10.16.0.0/12", "us/10.0.0.0/12"]) && toset(keys(aws_vpc_ipam_pool_cidr.third)) == toset(["prod/10.16.0.0/14"])
    error_message = "Every range must be provisioned once, at its level."
  }

  assert {
    condition     = aws_vpc_ipam_pool_cidr.third["prod/10.16.0.0/14"].cidr == "10.16.0.0/14" && aws_vpc_ipam_pool_cidr.third["prod/10.16.0.0/14"].ipam_pool_id == aws_vpc_ipam_pool.third["prod"].id
    error_message = "A range must go into its pool."
  }

  assert {
    condition     = aws_vpc_ipam_pool_cidr_allocation.this["data-centre"].ipam_pool_id == aws_vpc_ipam_pool.top["private"].id && aws_vpc_ipam_pool_cidr_allocation.this["data-centre"].cidr == "10.200.0.0/16" && aws_vpc_ipam_pool_cidr_allocation.this["data-centre"].description == "Frankfurt" && aws_vpc_ipam_pool_cidr_allocation.this["data-centre"].tags["Name"] == "shop-dev-net-data-centre"
    error_message = "A reservation must hold its range."
  }

  assert {
    condition     = aws_vpc_ipam_pool_cidr_allocation.this["legacy"].region == "us-east-1" && aws_vpc_ipam_pool_cidr_allocation.this["legacy"].ipam_pool_id == aws_vpc_ipam_pool.second["us"].id
    error_message = "A reservation must be made in the Region of its pool."
  }

  assert {
    condition     = aws_vpc_ipam_resource_discovery_association.this["partner"].ipam_id == aws_vpc_ipam.this[0].id && aws_vpc_ipam_resource_discovery_association.this["partner"].ipam_resource_discovery_id == "ipam-res-disco-0123456789abcdef0" && aws_vpc_ipam_resource_discovery_association.this["partner"].tags["Name"] == "shop-dev-net-partner"
    error_message = "The discovery of the partner must be used."
  }

  assert {
    condition     = output.id == aws_vpc_ipam.this[0].id && output.arn == aws_vpc_ipam.this[0].arn
    error_message = "The ID and ARN of the IPAM must be given out."
  }

  assert {
    condition     = output.scope_ids == tomap({ private = "ipam-scope-0aaaaaaaaaaaaaaaa", public = "ipam-scope-0bbbbbbbbbbbbbbbb", lab = "ipam-scope-0cccccccccccccccc" })
    error_message = "Every scope must be given out by key."
  }

  assert {
    condition     = toset(keys(output.pool_ids)) == toset(["private", "eu", "us", "lab", "prod"]) && output.pool_ids["prod"] == aws_vpc_ipam_pool.third["prod"].id && output.pool_arns["eu"] == aws_vpc_ipam_pool.second["eu"].arn && output.pool_arns["private"] == aws_vpc_ipam_pool.top["private"].arn
    error_message = "Pools of every level must be given out by key."
  }
}

run "everything_removed" {
  command = apply

  state_key = "full"

  variables {
    tier = "advanced"
  }

  assert {
    condition     = length(aws_vpc_ipam_scope.this) + length(aws_vpc_ipam_pool.top) + length(aws_vpc_ipam_pool.second) + length(aws_vpc_ipam_pool.third) + length(aws_vpc_ipam_pool_cidr.top) + length(aws_vpc_ipam_pool_cidr.second) + length(aws_vpc_ipam_pool_cidr.third) + length(aws_vpc_ipam_pool_cidr_allocation.this) + length(aws_vpc_ipam_resource_discovery.this) + length(aws_vpc_ipam_resource_discovery_association.this) + length(aws_vpc_ipam_organization_admin_account.this) + length(module.alarms.alarm_arns) == 0
    error_message = "Everything optional must go."
  }

  assert {
    condition     = length(aws_vpc_ipam.this) == 1
    error_message = "The IPAM must stay."
  }
}

run "back_to_free" {
  command = apply

  state_key = "full"

  assert {
    condition     = aws_vpc_ipam.this[0].tier == "free"
    error_message = "The way back to the free plan must work."
  }
}

run "management_account" {
  command = apply

  variables {
    enabled                    = false
    delegated_admin_account_id = "444455556666"
  }

  assert {
    condition     = aws_vpc_ipam_organization_admin_account.this[0].delegated_admin_account_id == "444455556666" && length(aws_vpc_ipam.this) == 0
    error_message = "The management account must only name the network account."
  }

  assert {
    condition     = output.id == null && output.arn == null && length(output.scope_ids) + length(output.pool_ids) + length(output.pool_arns) + length(output.alarm_arns) == 0 && output.resource_discovery_id == null
    error_message = "Without an IPAM the outputs must be empty."
  }
}

run "outside_account" {
  command = apply

  variables {
    enabled            = false
    description        = "For the platform team"
    operating_regions  = ["eu-west-1", "us-east-1"]
    resource_discovery = { excluded_organizational_units = ["o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/*", "o-a1b2c3d4e5/r-ab12/ou-ab12-22222222/ou-ab12-33333333/"] }
  }

  assert {
    condition     = length(aws_vpc_ipam.this) == 0 && aws_vpc_ipam_resource_discovery.this[0].description == "For the platform team" && aws_vpc_ipam_resource_discovery.this[0].tags["Name"] == "shop-dev-net"
    error_message = "Only the resource discovery must exist."
  }

  assert {
    condition     = toset([for region in aws_vpc_ipam_resource_discovery.this[0].operating_regions : region.region_name]) == toset(["eu-west-1", "us-east-1"]) && toset([for unit in aws_vpc_ipam_resource_discovery.this[0].organizational_unit_exclusion : unit.organizations_entity_path]) == toset(["o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/*", "o-a1b2c3d4e5/r-ab12/ou-ab12-22222222/ou-ab12-33333333/"])
    error_message = "Regions and exclusions must reach the discovery."
  }

  assert {
    condition     = output.resource_discovery_id == aws_vpc_ipam_resource_discovery.this[0].id && output.resource_discovery_arn == aws_vpc_ipam_resource_discovery.this[0].arn
    error_message = "The discovery must be given out, to share it."
  }
}

run "outside_account_no_exclusions" {
  command = plan

  variables {
    enabled            = false
    resource_discovery = {}
  }

  assert {
    condition     = length(aws_vpc_ipam_resource_discovery.this) == 1 && length(aws_vpc_ipam_resource_discovery.this[0].organizational_unit_exclusion) == 0
    error_message = "An empty object must create the discovery."
  }
}

run "free_public_and_private_ipv6" {
  command = apply

  variables {
    pools = {
      amazon-v6 = { scope = "public", address_family = "ipv6", locale = "eu-west-1", amazon_netmask_length = 52 }
      amazon-v4 = { scope = "public", locale = "eu-west-1", amazon_netmask_length = 28 }
      own       = { scope = "public", address_family = "ipv6", publicly_advertisable = true }
      own-eu    = { parent = "own", locale = "eu-west-1", cidrs = ["2001:db8:409::/48"] }
      ula       = { address_family = "ipv6", cidrs = ["fd80:1234::/48"] }
      ula-eu    = { parent = "ula", locale = "eu-west-1", cidrs = ["fd80:1234:0:1000::/52"] }
    }
  }

  assert {
    condition     = aws_vpc_ipam_pool.top["amazon-v6"].public_ip_source == "amazon" && aws_vpc_ipam_pool.top["amazon-v6"].aws_service == "ec2" && aws_vpc_ipam_pool.top["amazon-v6"].publicly_advertisable == null && aws_vpc_ipam_pool.top["amazon-v6"].ipam_scope_id == aws_vpc_ipam.this[0].public_default_scope_id
    error_message = "A pool of Amazon addresses must say so."
  }

  assert {
    condition     = aws_vpc_ipam_pool_cidr.top["amazon-v6/amazon"].netmask_length == 52 && aws_vpc_ipam_pool_cidr.top["amazon-v4/amazon"].netmask_length == 28
    error_message = "Amazon must choose a range of this size."
  }

  assert {
    condition     = aws_vpc_ipam_pool.top["own"].publicly_advertisable == true && aws_vpc_ipam_pool.top["own"].aws_service == null && aws_vpc_ipam_pool.second["own-eu"].publicly_advertisable == true && aws_vpc_ipam_pool.second["own-eu"].aws_service == "ec2"
    error_message = "AWS returns the setting of the top pool for the pool below."
  }

  assert {
    condition     = aws_vpc_ipam_pool.second["ula-eu"].address_family == "ipv6" && aws_vpc_ipam_pool.second["ula-eu"].aws_service == null && aws_vpc_ipam_pool_cidr.second["ula-eu/fd80:1234:0:1000::/52"].cidr == "fd80:1234:0:1000::/52"
    error_message = "Private IPv6 pools must work on the free plan."
  }
}

run "private_ipv6_gua" {
  command = plan

  variables {
    allow_private_ipv6_gua = true
    pools                  = { gua = { address_family = "ipv6", cidrs = ["2001:db8::/32"] } }
  }

  assert {
    condition     = length(aws_vpc_ipam_pool_cidr.top) == 1
    error_message = "An own public range must be allowed when asked for."
  }
}

run "limits_low" {
  command = plan

  variables {
    tier = "advanced"
    pools = {
      a = { cidrs = ["10.0.0.0/8"], allocation_rules = { min_netmask_length = 1, max_netmask_length = 32 } }
      b = { scope = "public", address_family = "ipv6", locale = "eu-west-1", amazon_netmask_length = 40 }
      c = { scope = "public", locale = "eu-west-1", amazon_netmask_length = 30 }
    }
  }

  assert {
    condition     = length(aws_vpc_ipam_pool.top) == 3
    error_message = "The limits must be accepted."
  }
}

run "neighbours_do_not_overlap" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { cidrs = ["10.0.0.0/9"] }, b = { cidrs = ["10.128.0.0/9"] }, c = { parent = "a", cidrs = ["10.0.0.0/9"] } }
  }

  assert {
    condition     = length(aws_vpc_ipam_pool_cidr.top) == 2
    error_message = "Neighbours and a child as large as its parent must be accepted."
  }
}

run "name_at_limit" {
  command = plan

  variables {
    name = join("", [for number in range(168) : "n"])
  }

  assert {
    condition     = length(aws_vpc_ipam.this[0].tags["Name"]) == 177
    error_message = "177 characters must be accepted."
  }
}

run "alarms_need_create" {
  command = plan

  variables {
    tier   = "advanced"
    alarms = { thresholds = { private_overlaps = 5 } }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "Alarms are off by default."
  }
}

run "alarms_defaults" {
  command = apply

  variables {
    tier   = "advanced"
    scopes = { lab = {} }
    pools  = { private = { cidrs = ["10.0.0.0/8"] } }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["private_overlaps", "private_noncompliant", "private_subnet_usage", "private_space_low", "lab_overlaps", "lab_noncompliant", "lab_subnet_usage"]) && toset(keys(output.alarm_arns)) == toset(["private_overlaps", "private_noncompliant", "private_subnet_usage", "private_space_low", "lab_overlaps", "lab_noncompliant", "lab_subnet_usage"])
    error_message = "Only alarms with a default must exist."
  }

  assert {
    condition     = local.alarms["private_space_low"].threshold == 20 && local.alarms["private_subnet_usage"].threshold == 0.8
    error_message = "Little free space in a pool or subnet must raise an alarm by default."
  }

  assert {
    condition     = local.alarms["private_overlaps"].threshold == 1 && local.alarms["private_overlaps"].comparison_operator == "GreaterThanOrEqualToThreshold" && local.alarms["private_overlaps"].metric_queries.q1.expression == "SELECT MAX(OverlappingResourceCidrs) FROM \"AWS/IPAM\" WHERE ScopeID = 'ipam-scope-0aaaaaaaaaaaaaaaa'"
    error_message = "The first overlap must raise the alarm of its scope."
  }

  assert {
    condition     = local.alarms["lab_noncompliant"].metric_queries.q1.expression == "SELECT MAX(NoncompliantResourceCidrs) FROM \"AWS/IPAM\" WHERE ScopeID = 'ipam-scope-0cccccccccccccccc'"
    error_message = "The alarm must watch its own scope."
  }
}

run "alarms_all" {
  command = apply

  state_key = "alarms"

  variables {
    tier   = "advanced"
    pools  = { private = { cidrs = ["10.0.0.0/8"] } }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", disabled = ["private_noncompliant"], thresholds = { private_overlaps = 3, private_noncompliant = 2, private_subnet_usage = 80, private_space_low = 20, unused_public_ips = 5 } }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["private_overlaps", "private_subnet_usage", "private_space_low", "unused_public_ips"])
    error_message = "A threshold must add an alarm, and disabled must win."
  }

  assert {
    condition     = local.alarms["private_overlaps"].threshold == 3 && local.alarms["private_subnet_usage"].threshold == 80 && local.alarms["unused_public_ips"].threshold == 5
    error_message = "The thresholds must be used."
  }

  assert {
    condition     = local.alarms["private_space_low"].threshold == 20 && local.alarms["private_space_low"].comparison_operator == "LessThanOrEqualToThreshold" && startswith(local.alarms["private_space_low"].metric_queries.q1.expression, "SELECT MIN(PercentAvailable) FROM \"AWS/IPAM\" WHERE PoolID = ")
    error_message = "A pool alarm must fire when little space is left."
  }

  assert {
    condition     = local.alarms["unused_public_ips"].metric_queries.q1.expression == "SELECT MAX(UnassociatedAmazonOwnedElasticIPs) FROM \"AWS/IPAM\" WHERE IpamId = 'ipam-0123456789abcdef0'" && startswith(local.alarms["private_subnet_usage"].metric_queries.q1.expression, "SELECT MAX(SubnetIPUsage) FROM ")
    error_message = "Each alarm must watch its own metric."
  }
}

run "alarms_divided_pool" {
  command = plan

  variables {
    tier   = "advanced"
    pools  = { all = { cidrs = ["10.0.0.0/8"] }, prod = { parent = "all", cidrs = ["10.0.0.0/12"] } }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }
  }

  assert {
    condition     = contains(keys(local.alarms), "prod_space_low") && !contains(keys(local.alarms), "all_space_low")
    error_message = "A pool with pools below it must have no alarm without a threshold."
  }
}

run "alarms_off_again" {
  command = apply

  state_key = "alarms"

  variables {
    tier  = "advanced"
    pools = { private = { cidrs = ["10.0.0.0/8"] } }
  }

  assert {
    condition     = length(output.alarm_arns) == 0 && length(aws_vpc_ipam_pool.top) == 1
    error_message = "The alarms must go, and the pool must stay."
  }
}

run "alarms_free" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", thresholds = { unused_public_ips = 1 } }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["unused_public_ips"])
    error_message = "The free plan has only the alarm on public addresses."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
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
    name = join("", [for number in range(169) : "n"])
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for number in range(47) : "k${number}" => "v" }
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

run "admin_not_an_account" {
  command = plan

  variables {
    enabled                    = false
    delegated_admin_account_id = "123"
  }

  expect_failures = [var.delegated_admin_account_id]
}

run "admin_with_ipam" {
  command = plan

  variables {
    delegated_admin_account_id = "444455556666"
  }

  expect_failures = [var.delegated_admin_account_id]
}

run "admin_is_this_account" {
  command = plan

  variables {
    enabled                    = false
    delegated_admin_account_id = "111122223333"
  }

  expect_failures = [aws_vpc_ipam_organization_admin_account.this]
}

run "tier_unknown" {
  command = plan

  variables {
    tier = "paid"
  }

  expect_failures = [var.tier]
}

run "regions_bad_name" {
  command = plan

  variables {
    operating_regions = ["Ireland"]
  }

  expect_failures = [var.operating_regions]
}

run "regions_too_many" {
  command = plan

  variables {
    operating_regions = [for number in range(51) : "eu-${join("", [for step in range(number + 1) : "a"])}-1"]
  }

  expect_failures = [var.operating_regions]
}

run "regions_without_home" {
  command = plan

  variables {
    operating_regions = ["us-east-1"]
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "discovery_regions_without_home" {
  command = plan

  variables {
    enabled            = false
    resource_discovery = {}
    operating_regions  = ["us-east-1"]
  }

  expect_failures = [aws_vpc_ipam_resource_discovery.this]
}

run "metered_unknown" {
  command = plan

  variables {
    metered_account = "me"
  }

  expect_failures = [var.metered_account]
}

run "metered_owner_on_free" {
  command = plan

  variables {
    metered_account = "resource-owner"
  }

  expect_failures = [var.metered_account]
}

run "scopes_bad_key" {
  command = plan

  variables {
    tier   = "advanced"
    scopes = { Lab = {} }
  }

  expect_failures = [var.scopes]
}

run "scopes_null" {
  command = plan

  variables {
    tier   = "advanced"
    scopes = { lab = null }
  }

  expect_failures = [var.scopes]
}

run "scopes_reserved_key" {
  command = plan

  variables {
    tier   = "advanced"
    scopes = { private = {} }
  }

  expect_failures = [var.scopes]
}

run "scopes_disabled" {
  command = plan

  variables {
    tier    = "advanced"
    enabled = false
    scopes  = { lab = {} }
  }

  expect_failures = [var.scopes]
}

run "scopes_on_free" {
  command = plan

  variables {
    scopes = { lab = {} }
  }

  expect_failures = [var.scopes]
}

run "pools_bad_key" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { Prod = {} }
  }

  expect_failures = [var.pools]
}

run "pools_null" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = null }
  }

  expect_failures = [var.pools]
}

run "pools_disabled" {
  command = plan

  variables {
    tier    = "advanced"
    enabled = false
    pools   = { a = {} }
  }

  expect_failures = [var.pools]
}

run "pools_parent_unknown" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { parent = "b" } }
  }

  expect_failures = [var.pools]
}

run "pools_four_levels" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = {}, b = { parent = "a" }, c = { parent = "b" }, d = { parent = "c" } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_circle" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { parent = "b" }, b = { parent = "a" } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_scope_below_top" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = {}, b = { parent = "a", scope = "private" } }
  }

  expect_failures = [var.pools]
}

run "pools_family_below_top" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = {}, b = { parent = "a", address_family = "ipv4" } }
  }

  expect_failures = [var.pools]
}

run "pools_amazon_below_top" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { scope = "public" }, b = { parent = "a", locale = "eu-west-1", amazon_netmask_length = 28 } }
  }

  expect_failures = [var.pools]
}

run "pools_advertisable_below_top" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { scope = "public", address_family = "ipv6" }, b = { parent = "a", publicly_advertisable = true } }
  }

  expect_failures = [var.pools]
}

run "pools_scope_unknown" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { scope = "lab" } }
  }

  expect_failures = [var.pools]
}

run "pools_family_unknown" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { address_family = "ipv5" } }
  }

  expect_failures = [var.pools]
}

run "pools_locale_bad" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { locale = "Ireland" } }
  }

  expect_failures = [var.pools]
}

run "pools_locale_not_watched" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { locale = "us-east-1" } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_locale_other_than_parent" {
  command = plan

  variables {
    tier              = "advanced"
    operating_regions = ["eu-west-1", "us-east-1"]
    pools             = { a = { locale = "eu-west-1" }, b = { parent = "a", locale = "us-east-1" } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_cidr_not_a_range" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { cidrs = ["10.0.0.0"] } }
  }

  expect_failures = [var.pools]
}

run "pools_cidr_wrong_start" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { cidrs = ["10.0.0.1/8"] } }
  }

  expect_failures = [var.pools]
}

run "pools_cidr_wrong_family" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { cidrs = ["fd80::/9"] } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_private_ipv6_public_range" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { address_family = "ipv6", cidrs = ["2001:db8::/32"] } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_cidr_outside_parent" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { cidrs = ["10.0.0.0/9"] }, b = { parent = "a", cidrs = ["10.128.0.0/16"] } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_cidr_larger_than_parent" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { cidrs = ["10.0.0.0/9"] }, b = { parent = "a", cidrs = ["10.0.0.0/8"] } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_parent_without_range" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = {}, b = { parent = "a", cidrs = ["10.0.0.0/16"] } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_overlap_below_parent" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { cidrs = ["10.0.0.0/8"] }, b = { parent = "a", cidrs = ["10.0.0.0/12"] }, c = { parent = "a", cidrs = ["10.1.0.0/16"] } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_overlap_in_scope" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { cidrs = ["10.0.0.0/8"] }, b = { cidrs = ["10.1.0.0/16"] } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_overlap_in_pool" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { cidrs = ["10.0.0.0/8", "10.1.0.0/16"] } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_public_range_by_hand" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { scope = "public", cidrs = ["203.0.113.0/24"] } }
  }

  expect_failures = [var.pools]
}

run "pools_amazon_private" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { locale = "eu-west-1", amazon_netmask_length = 28 } }
  }

  expect_failures = [var.pools]
}

run "pools_amazon_without_locale" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { scope = "public", amazon_netmask_length = 28 } }
  }

  expect_failures = [var.pools]
}

run "pools_amazon_advertisable" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { scope = "public", address_family = "ipv6", locale = "eu-west-1", amazon_netmask_length = 52, publicly_advertisable = true } }
  }

  expect_failures = [var.pools]
}

run "pools_amazon_ipv4_too_large" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { scope = "public", address_family = "ipv4", locale = "eu-west-1", amazon_netmask_length = 27 } }
  }

  expect_failures = [var.pools]
}

run "pools_amazon_ipv4_too_small" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { scope = "public", address_family = "ipv4", locale = "eu-west-1", amazon_netmask_length = 31 } }
  }

  expect_failures = [var.pools]
}

run "pools_amazon_ipv6_too_large" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { scope = "public", address_family = "ipv6", locale = "eu-west-1", amazon_netmask_length = 39 } }
  }

  expect_failures = [var.pools]
}

run "pools_amazon_ipv6_too_small" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { scope = "public", address_family = "ipv6", locale = "eu-west-1", amazon_netmask_length = 53 } }
  }

  expect_failures = [var.pools]
}

run "pools_below_amazon" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { scope = "public", address_family = "ipv6", locale = "eu-west-1", amazon_netmask_length = 52 }, b = { parent = "a" } }
  }

  expect_failures = [var.pools]
}

run "pools_advertisable_ipv4" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { scope = "public", publicly_advertisable = true } }
  }

  expect_failures = [var.pools]
}

run "pools_netmask_zero" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { allocation_rules = { min_netmask_length = 0 } } }
  }

  expect_failures = [var.pools]
}

run "pools_netmask_above_128" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { address_family = "ipv6", allocation_rules = { max_netmask_length = 129 } } }
  }

  expect_failures = [var.pools]
}

run "pools_netmask_above_32" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { allocation_rules = { max_netmask_length = 33 } } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_netmask_min_not_below_max" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { allocation_rules = { min_netmask_length = 20, max_netmask_length = 20 } } }
  }

  expect_failures = [var.pools]
}

run "pools_netmask_default_below_min" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { allocation_rules = { min_netmask_length = 20, default_netmask_length = 16 } } }
  }

  expect_failures = [var.pools]
}

run "pools_netmask_default_above_max" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { allocation_rules = { max_netmask_length = 20, default_netmask_length = 24 } } }
  }

  expect_failures = [var.pools]
}

run "pools_auto_import_without_locale" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { allocation_rules = { auto_import = true } } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_required_tag_reserved" {
  command = plan

  variables {
    tier  = "advanced"
    pools = { a = { allocation_rules = { required_tags = { "aws:x" = "v" } } } }
  }

  expect_failures = [var.pools]
}

run "pools_private_ipv4_on_free" {
  command = plan

  variables {
    pools = { a = {} }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "pools_other_region_on_free" {
  command = plan

  variables {
    operating_regions = ["eu-west-1", "us-east-1"]
    pools             = { a = { scope = "public", address_family = "ipv6", locale = "us-east-1", amazon_netmask_length = 52 } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "reservations_bad_key" {
  command = plan

  variables {
    tier         = "advanced"
    pools        = { a = { cidrs = ["10.0.0.0/8"] }, b = { parent = "a", cidrs = ["10.0.0.0/12"] }, six = { address_family = "ipv6", cidrs = ["fd80:1234::/48"] }, pub = { scope = "public" } }
    reservations = { Office = { pool = "a", cidr = "10.200.0.0/16" } }
  }

  expect_failures = [var.reservations]
}

run "reservations_null" {
  command = plan

  variables {
    tier         = "advanced"
    pools        = { a = { cidrs = ["10.0.0.0/8"] }, b = { parent = "a", cidrs = ["10.0.0.0/12"] }, six = { address_family = "ipv6", cidrs = ["fd80:1234::/48"] }, pub = { scope = "public" } }
    reservations = { x = null }
  }

  expect_failures = [var.reservations]
}

run "reservations_pool_unknown" {
  command = plan

  variables {
    tier         = "advanced"
    pools        = { a = { cidrs = ["10.0.0.0/8"] }, b = { parent = "a", cidrs = ["10.0.0.0/12"] }, six = { address_family = "ipv6", cidrs = ["fd80:1234::/48"] }, pub = { scope = "public" } }
    reservations = { x = { pool = "z", cidr = "10.200.0.0/16" } }
  }

  expect_failures = [var.reservations]
}

run "reservations_pool_ipv6" {
  command = plan

  variables {
    tier         = "advanced"
    pools        = { a = { cidrs = ["10.0.0.0/8"] }, b = { parent = "a", cidrs = ["10.0.0.0/12"] }, six = { address_family = "ipv6", cidrs = ["fd80:1234::/48"] }, pub = { scope = "public" } }
    reservations = { x = { pool = "six", cidr = "10.200.0.0/16" } }
  }

  expect_failures = [var.reservations]
}

run "reservations_pool_public" {
  command = plan

  variables {
    tier         = "advanced"
    pools        = { a = { cidrs = ["10.0.0.0/8"] }, b = { parent = "a", cidrs = ["10.0.0.0/12"] }, six = { address_family = "ipv6", cidrs = ["fd80:1234::/48"] }, pub = { scope = "public" } }
    reservations = { x = { pool = "pub", cidr = "10.200.0.0/16" } }
  }

  expect_failures = [var.reservations]
}

run "reservations_cidr_bad" {
  command = plan

  variables {
    tier         = "advanced"
    pools        = { a = { cidrs = ["10.0.0.0/8"] }, b = { parent = "a", cidrs = ["10.0.0.0/12"] }, six = { address_family = "ipv6", cidrs = ["fd80:1234::/48"] }, pub = { scope = "public" } }
    reservations = { x = { pool = "a", cidr = "10.200.0.1/16" } }
  }

  expect_failures = [var.reservations]
}

run "reservations_cidr_ipv6" {
  command = plan

  variables {
    tier         = "advanced"
    pools        = { a = { cidrs = ["10.0.0.0/8"] }, b = { parent = "a", cidrs = ["10.0.0.0/12"] }, six = { address_family = "ipv6", cidrs = ["fd80:1234::/48"] }, pub = { scope = "public" } }
    reservations = { x = { pool = "a", cidr = "fd80::/9" } }
  }

  expect_failures = [var.reservations]
}

run "reservations_disabled" {
  command = plan

  variables {
    enabled      = false
    reservations = { x = { pool = "a", cidr = "10.0.0.0/16" } }
  }

  expect_failures = [var.reservations]
}

run "reservations_outside_pool" {
  command = plan

  variables {
    tier         = "advanced"
    pools        = { a = { cidrs = ["10.0.0.0/8"] }, b = { parent = "a", cidrs = ["10.0.0.0/12"] }, six = { address_family = "ipv6", cidrs = ["fd80:1234::/48"] }, pub = { scope = "public" } }
    reservations = { x = { pool = "a", cidr = "11.0.0.0/16" } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "reservations_overlap_pool" {
  command = plan

  variables {
    tier         = "advanced"
    pools        = { a = { cidrs = ["10.0.0.0/8"] }, b = { parent = "a", cidrs = ["10.0.0.0/12"] }, six = { address_family = "ipv6", cidrs = ["fd80:1234::/48"] }, pub = { scope = "public" } }
    reservations = { x = { pool = "a", cidr = "10.1.0.0/16" } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "reservations_overlap_each_other" {
  command = plan

  variables {
    tier         = "advanced"
    pools        = { a = { cidrs = ["10.0.0.0/8"] }, b = { parent = "a", cidrs = ["10.0.0.0/12"] }, six = { address_family = "ipv6", cidrs = ["fd80:1234::/48"] }, pub = { scope = "public" } }
    reservations = { x = { pool = "a", cidr = "10.200.0.0/16" }, y = { pool = "a", cidr = "10.200.1.0/24" } }
  }

  expect_failures = [aws_vpc_ipam.this]
}

run "discovery_ids_bad_key" {
  command = plan

  variables {
    tier                   = "advanced"
    resource_discovery_ids = { Partner = "ipam-res-disco-0123456789abcdef0" }
  }

  expect_failures = [var.resource_discovery_ids]
}

run "discovery_ids_bad_id" {
  command = plan

  variables {
    tier                   = "advanced"
    resource_discovery_ids = { partner = "x" }
  }

  expect_failures = [var.resource_discovery_ids]
}

run "discovery_ids_null" {
  command = plan

  variables {
    tier                   = "advanced"
    resource_discovery_ids = { partner = null }
  }

  expect_failures = [var.resource_discovery_ids]
}

run "discovery_ids_disabled" {
  command = plan

  variables {
    tier                   = "advanced"
    enabled                = false
    resource_discovery_ids = { partner = "ipam-res-disco-0123456789abcdef0" }
  }

  expect_failures = [var.resource_discovery_ids]
}

run "discovery_ids_on_free" {
  command = plan

  variables {
    resource_discovery_ids = { partner = "ipam-res-disco-0123456789abcdef0" }
  }

  expect_failures = [var.resource_discovery_ids]
}

run "discovery_with_ipam" {
  command = plan

  variables {
    resource_discovery = {}
  }

  expect_failures = [var.resource_discovery]
}

run "discovery_bad_path" {
  command = plan

  variables {
    enabled            = false
    resource_discovery = { excluded_organizational_units = ["ou-ab12-11111111"] }
  }

  expect_failures = [var.resource_discovery]
}

run "alarms_disabled_ipam" {
  command = plan

  variables {
    enabled = false
    alarms  = { create = true }
  }

  expect_failures = [var.alarms]
}

run "alarms_bad_topic" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold" {
  command = plan

  variables {
    tier   = "advanced"
    alarms = { create = true, thresholds = { other = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled" {
  command = plan

  variables {
    tier   = "advanced"
    alarms = { create = true, disabled = ["other"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_scope_on_free" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { private_overlaps = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_zero" {
  command = plan

  variables {
    tier   = "advanced"
    alarms = { create = true, thresholds = { private_overlaps = 0 } }
  }

  expect_failures = [var.alarms]
}
