variables {
  application = "shop"
  environment = "dev"
  name        = "main"
  domain_name = "example.com"
  type        = "public"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_subnet" {
    defaults = { vpc_id = "vpc-0123456789abcdef0", availability_zone_id = "euw1-az1" }
  }

  mock_resource "aws_cloudcontrolapi_resource" {
    defaults = { id = "arn:aws:route53:::healthchecksource/source-1" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_route53_zone" {
    defaults = {
      zone_id      = "Z0123456789ABCDEFGHIJ"
      arn          = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
      name_servers = ["ns-1.awsdns-01.org", "ns-2.awsdns-02.com"]
    }
  }

  mock_resource "aws_route53_key_signing_key" {
    defaults = { ds_record = "12345 13 2 ABCDEF" }
  }
}

mock_provider "aws" {
  alias = "us_east_1"

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = length(aws_cloudcontrolapi_resource.protection) + length(aws_cloudcontrolapi_resource.health_check_source) + length(aws_cloudcontrolapi_resource.private_health_check) + length(output.health_check_source_ids) == 0
    error_message = "Protection and private health checks must be off."
  }

  assert {
    condition     = aws_route53_zone.this[0].name == "example.com" && !aws_route53_zone.this[0].force_destroy && !aws_route53_zone.this[0].enable_accelerated_recovery && length(aws_route53_zone.this[0].vpc) == 0
    error_message = "The zone must be public, protected by its records and without paid or optional settings."
  }

  assert {
    condition     = aws_route53_zone.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-main", ManagedBy = "Terraform" })
    error_message = "The governance tags must be set."
  }

  assert {
    condition     = length(aws_route53_record.this) + length(aws_route53_records_exclusive.this) + length(aws_route53_health_check.this) + length(aws_route53_health_check.calculated) + length(aws_route53_cidr_collection.this) + length(aws_route53_key_signing_key.this) + length(aws_route53_hosted_zone_dnssec.this) + length(aws_route53_query_log.this) + length(aws_route53_delegation_set.this) + length(aws_route53_zone_association.this) + length(aws_route53_vpc_association_authorization.this) + length(terraform_data.descriptions) + length(terraform_data.main_vpc) + length(output.alarm_arns) == 0
    error_message = "Nothing but the zone may be created by default."
  }

  assert {
    condition     = output.id == "Z0123456789ABCDEFGHIJ" && output.arn == "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ" && length(output.name_servers) == 2 && output.delegation_set_id == null
    error_message = "The outputs must describe the zone."
  }
}

run "records_and_health_checks" {
  command = apply

  variables {
    records = {
      website     = { description = "Website on CloudFront", type = "A", alias = { name = "d111111abcdef8.cloudfront.net", zone_id = "Z2FDTNDATAQYW2" } }
      www         = { description = "Old address of the website", name = "WWW.Example.com.", type = "CNAME", ttl = 60, values = ["example.com"] }
      dkim        = { description = "Signature of our mail", name = "mail._domainkey", type = "TXT", values = [join("", [for index in range(300) : "a"])] }
      split       = { description = "Already split by the caller", name = "split", type = "TXT", values = ["${join("", [for index in range(200) : "a"])}\"\"${join("", [for index in range(100) : "b"])}"] }
      internal    = { description = "Alias in this zone", name = "app", type = "A", alias = { name = "api.example.com", evaluate_target_health = true } }
      blue        = { description = "Old version of the API", name = "api", type = "A", values = ["203.0.113.1"], routing = { weight = 90 }, health_check = "api" }
      green       = { description = "New version of the API", name = "api", type = "A", values = ["203.0.113.2"], routing = { weight = 10 }, health_check = "both" }
      primary     = { description = "Main Region", name = "shop", type = "A", values = ["203.0.113.3"], routing = { failover = "PRIMARY" }, health_check_id = "abc" }
      secondary   = { description = "Spare Region", name = "shop", type = "A", values = ["203.0.113.4"], routing = { failover = "SECONDARY" }, set_identifier = "spare" }
      germany     = { description = "Visitors from Germany", name = "geo", type = "A", values = ["203.0.113.5"], routing = { geolocation = { country = "DE" } } }
      bavaria     = { description = "A part of a country", name = "geo", type = "A", values = ["203.0.113.5"], routing = { geolocation = { country = "US", subdivision = "CA" } } }
      europe      = { description = "Visitors from Europe", name = "geo", type = "A", values = ["203.0.113.5"], routing = { geolocation = { continent = "EU" } } }
      everybody   = { description = "Everybody else", name = "geo", type = "A", values = ["203.0.113.6"], routing = { geolocation = { country = "*" } } }
      near_berlin = { description = "Data centre in Berlin", name = "near", type = "A", values = ["203.0.113.7"], routing = { geoproximity = { coordinates = { latitude = "52.52", longitude = "13.40" }, bias = 10 } } }
      near_aws    = { description = "Region Ireland", name = "near", type = "A", values = ["203.0.113.8"], routing = { geoproximity = { aws_region = "eu-west-1" } } }
      office      = { description = "Our office network", name = "ip", type = "A", values = ["203.0.113.9"], routing = { ip_based = { collection = "networks", location = "office" } } }
      others      = { description = "All other networks", name = "ip", type = "A", values = ["203.0.113.10"], routing = { ip_based = { collection = "networks", location = "*" } } }
      many        = { description = "One of several servers", name = "many", type = "A", values = ["203.0.113.11"], routing = { multivalue = true } }
      fast        = { description = "Nearest Region", name = "fast", type = "A", values = ["203.0.113.12"], routing = { latency_region = "eu-west-1" } }
    }
    health_checks = {
      api    = { endpoint = { domain_name = "api.example.com", path = "/health", search_string = "ok", interval_seconds = 10, failure_threshold = 2, measure_latency = true, regions = ["us-east-1", "eu-west-1", "sa-east-1"] } }
      plain  = { endpoint = { protocol = "HTTP", ip_address = "203.0.113.20" }, inverted = true }
      tcp    = { endpoint = { protocol = "TCP", ip_address = "203.0.113.21", port = 5432 }, disabled = true }
      server = { alarm = { name = "cpu", region = "eu-west-1", triggers = { threshold = "80" } } }
      both   = { calculated = { health_checks = ["api", "server"], health_check_ids = ["external"], healthy_threshold = 2 } }
      switch = { routing_control = { arn = "arn:aws:route53-recovery-control::111122223333:controlpanel/0123456789abcdef0123456789abcdef/routingcontrol/0123456789abcdef" } }
    }
    cidr_collections  = { networks = { locations = { office = ["203.0.113.0/24", "2001:db8::/32"] } } }
    exclusive_records = true
  }

  assert {
    condition     = aws_route53_record.this["website"].name == "example.com" && aws_route53_record.this["website"].ttl == null && aws_route53_record.this["website"].alias[0].zone_id == "Z2FDTNDATAQYW2" && !aws_route53_record.this["website"].alias[0].evaluate_target_health
    error_message = "An alias on the domain itself has no TTL."
  }

  assert {
    condition     = aws_route53_record.this["www"].name == "www.example.com" && aws_route53_record.this["www"].ttl == 60 && aws_route53_record.this["blue"].name == "api.example.com" && aws_route53_record.this["blue"].ttl == 300
    error_message = "Short and full names must both work, and the TTL is 300 by default."
  }

  assert {
    condition     = length(one(aws_route53_record.this["dkim"].records)) == 302 && substr(one(aws_route53_record.this["dkim"].records), 255, 2) == "\"\"" && length(one(aws_route53_record.this["split"].records)) == 302
    error_message = "A long TXT value is split after 255 characters, and only once."
  }

  assert {
    condition     = aws_route53_record.this["internal"].alias[0].zone_id == "Z0123456789ABCDEFGHIJ"
    error_message = "An alias without zone_id points into this zone."
  }

  assert {
    condition     = aws_route53_record.this["blue"].weighted_routing_policy[0].weight == 90 && aws_route53_record.this["blue"].set_identifier == "blue" && aws_route53_record.this["blue"].health_check_id == output.health_check_ids["api"]
    error_message = "A weighted record takes its label and its health check."
  }

  assert {
    condition     = aws_route53_record.this["green"].health_check_id == output.health_check_ids["both"] && aws_route53_record.this["primary"].health_check_id == "abc" && aws_route53_record.this["secondary"].set_identifier == "spare" && aws_route53_record.this["secondary"].failover_routing_policy[0].type == "SECONDARY"
    error_message = "Calculated and foreign health checks, and an own set_identifier, must work."
  }

  assert {
    condition     = aws_route53_record.this["bavaria"].geolocation_routing_policy[0].subdivision == "CA" && aws_route53_record.this["europe"].geolocation_routing_policy[0].continent == "EU" && aws_route53_record.this["everybody"].geolocation_routing_policy[0].country == "*"
    error_message = "Geolocation must reach AWS."
  }

  assert {
    condition     = one(aws_route53_record.this["near_berlin"].geoproximity_routing_policy[0].coordinates).latitude == "52.52" && aws_route53_record.this["near_berlin"].geoproximity_routing_policy[0].bias == 10 && aws_route53_record.this["near_aws"].geoproximity_routing_policy[0].aws_region == "eu-west-1"
    error_message = "Geoproximity must reach AWS."
  }

  assert {
    condition     = aws_route53_record.this["office"].cidr_routing_policy[0].location_name == "office" && aws_route53_record.this["others"].cidr_routing_policy[0].location_name == "*" && aws_route53_record.this["office"].cidr_routing_policy[0].collection_id == output.cidr_collection_ids["networks"]
    error_message = "IP-based routing must use the collection."
  }

  assert {
    condition     = aws_route53_record.this["many"].multivalue_answer_routing_policy && aws_route53_record.this["fast"].latency_routing_policy[0].region == "eu-west-1" && aws_route53_record.this["blue"].multivalue_answer_routing_policy == null
    error_message = "Multivalue and latency must reach AWS."
  }

  assert {
    condition     = terraform_data.descriptions[0].input["blue"] == "api.example.com A: Old version of the API" && length(terraform_data.descriptions[0].input) == length(aws_route53_record.this)
    error_message = "The state must keep the description of every record."
  }

  assert {
    condition     = aws_route53_health_check.this["api"].type == "HTTPS_STR_MATCH" && aws_route53_health_check.this["api"].port == 443 && aws_route53_health_check.this["api"].enable_sni && aws_route53_health_check.this["api"].request_interval == 10 && aws_route53_health_check.this["api"].failure_threshold == 2 && aws_route53_health_check.this["api"].measure_latency && length(aws_route53_health_check.this["api"].regions) == 3
    error_message = "Every field of an endpoint must reach AWS."
  }

  assert {
    condition     = aws_route53_health_check.this["plain"].type == "HTTP" && aws_route53_health_check.this["plain"].port == 80 && aws_route53_health_check.this["plain"].invert_healthcheck && aws_route53_health_check.this["tcp"].type == "TCP" && aws_route53_health_check.this["tcp"].resource_path == null && aws_route53_health_check.this["tcp"].disabled
    error_message = "HTTP, TCP, inverted and disabled must work."
  }

  assert {
    condition     = aws_route53_health_check.this["server"].type == "CLOUDWATCH_METRIC" && aws_route53_health_check.this["server"].insufficient_data_health_status == "LastKnownStatus" && aws_route53_health_check.this["server"].triggers["threshold"] == "80" && aws_route53_health_check.this["switch"].type == "RECOVERY_CONTROL" && length(aws_route53_health_check.calculated["both"].child_healthchecks) == 3 && aws_route53_health_check.calculated["both"].child_health_threshold == 2
    error_message = "Alarms, routing controls and calculated checks must work."
  }

  assert {
    condition     = length(aws_route53_records_exclusive.this[0].resource_record_set) == length(aws_route53_record.this) && length([for set in aws_route53_records_exclusive.this[0].resource_record_set : set if set.type == "TXT" && startswith(set.resource_records[0].value, "\"") && endswith(set.resource_records[0].value, "\"")]) == 2
    error_message = "exclusive_records must hold every record, and TXT values with quotes."
  }

  assert {
    condition     = length(aws_route53_cidr_location.this["networks/office"].cidr_blocks) == 2
    error_message = "A location must hold its ranges."
  }
}

override_data {
  target = data.aws_kms_key.signing["first"]
  values = {
    arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    key_state      = "Enabled"
    enabled        = true
    key_manager    = "CUSTOMER"
    key_spec       = "ECC_NIST_P256"
    key_usage      = "SIGN_VERIFY"
    aws_account_id = "111122223333"
  }
}

run "public_extras" {
  command = apply

  variables {
    accelerated_recovery = true
    comment              = "Shop"
    delegation_set       = { create = true }
    dnssec               = { create = true, key_signing_keys = { first = { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } } }
    query_logs           = { create = true, retention_in_days = 7 }
    kms_key_arn          = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    health_checks        = { api = { endpoint = { domain_name = "api.example.com" } } }
    alarms               = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", thresholds = { dns_queries = 1000 }, disabled = ["dnssec_internal_failure"] }
  }

  assert {
    condition     = aws_route53_zone.this[0].enable_accelerated_recovery && aws_route53_zone.this[0].comment == "Shop" && aws_route53_zone.this[0].delegation_set_id == output.delegation_set_id
    error_message = "Public settings must reach the zone."
  }

  assert {
    condition     = aws_route53_hosted_zone_dnssec.this[0].signing_status == "SIGNING" && aws_route53_key_signing_key.this["first"].status == "ACTIVE" && output.ds_records["first"] == "12345 13 2 ABCDEF"
    error_message = "DNSSEC must sign and give the DS record."
  }

  assert {
    condition     = length(module.query_log_group) == 1 && length(aws_route53_query_log.this) == 1 && module.query_log_group[0].name == "/aws/route53/shop-dev-main/query-logs"
    error_message = "The query log must have a log group."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["api_unhealthy", "dnssec_key_needs_action", "dns_queries"])
    error_message = "Alarms: every default, the one with a threshold, and not the disabled one."
  }
}

run "logs_with_aws_key" {
  command = apply

  variables {
    query_logs = { create = true }
    encryption = "aws_key"
  }

  assert {
    condition     = length(data.aws_kms_key.this) == 0 && length(module.query_log_group) == 1
    error_message = "aws_key needs no key."
  }
}

run "delegation_set_by_id" {
  command = apply

  variables {
    delegation_set = { id = "N0123456789" }
  }

  assert {
    condition     = aws_route53_zone.this[0].delegation_set_id == "N0123456789" && length(aws_route53_delegation_set.this) == 0
    error_message = "A set of another call must be used."
  }
}

run "private" {
  command   = apply
  state_key = "private"

  variables {
    type            = "private"
    domain_name     = "corp.internal"
    main_vpc        = { id = "vpc-0123456789abcdef0" }
    vpcs            = { app = { id = "vpc-0123456789abcdef1", region = "eu-west-1" } }
    authorized_vpcs = { partner = { id = "vpc-0123456789abcdef2", region = "eu-central-1" } }
  }

  assert {
    condition     = one(aws_route53_zone.this[0].vpc).vpc_id == "vpc-0123456789abcdef0" && aws_route53_zone_association.this["app"].vpc_id == "vpc-0123456789abcdef1" && aws_route53_zone_association.this["app"].vpc_region == "eu-west-1"
    error_message = "The VPCs must join the zone."
  }

  assert {
    condition     = aws_route53_vpc_association_authorization.this["partner"].vpc_id == "vpc-0123456789abcdef2" && aws_route53_vpc_association_authorization.this["partner"].vpc_region == "eu-central-1"
    error_message = "Only the named VPC of the other account may join."
  }
}

run "private_main_vpc_cannot_change" {
  command   = plan
  state_key = "private"

  variables {
    type            = "private"
    domain_name     = "corp.internal"
    main_vpc        = { id = "vpc-0123456789abcdef9" }
    vpcs            = { app = { id = "vpc-0123456789abcdef1", region = "eu-west-1" } }
    authorized_vpcs = { partner = { id = "vpc-0123456789abcdef2", region = "eu-central-1" } }
  }

  expect_failures = [aws_route53_zone.this]
}

run "private_without_more_vpcs" {
  command   = apply
  state_key = "private"

  variables {
    type        = "private"
    domain_name = "corp.internal"
    main_vpc    = { id = "vpc-0123456789abcdef0" }
  }

  assert {
    condition     = length(aws_route53_zone_association.this) + length(aws_route53_vpc_association_authorization.this) == 0 && length(aws_route53_zone.this) == 1
    error_message = "The other VPCs go and the zone stays."
  }
}

run "existing_zone" {
  command = apply

  variables {
    type          = "private"
    domain_name   = "corp.internal"
    existing_zone = { id = "Z9999999999" }
    vpcs          = { app = { id = "vpc-0123456789abcdef1" } }
    records       = { db = { description = "Database of the app", name = "db", type = "CNAME", values = ["db.example.com"] } }
  }

  assert {
    condition     = length(aws_route53_zone.this) == 0 && aws_route53_zone_association.this["app"].zone_id == "Z9999999999" && aws_route53_record.this["db"].zone_id == "Z9999999999" && output.id == "Z9999999999" && output.arn == null && length(output.name_servers) == 0
    error_message = "Records and VPCs must go into the zone that exists."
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
    name = join("", [for index in range(200) : "a"])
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

run "domain_name_fails" {
  command = plan

  variables {
    domain_name = "Example.com."
  }

  expect_failures = [var.domain_name]
}

run "type_fails" {
  command = plan

  variables {
    type = "internal"
  }

  expect_failures = [var.type]
}

run "existing_zone_id_fails" {
  command = plan

  variables {
    existing_zone = { id = "example" }
  }

  expect_failures = [var.existing_zone]
}

run "existing_zone_settings_fails" {
  command = plan

  variables {
    existing_zone = { id = "Z9999999999" }
    comment       = "x"
  }

  expect_failures = [var.existing_zone]
}

run "comment_fails" {
  command = plan

  variables {
    comment = join("", [for index in range(257) : "a"])
  }

  expect_failures = [var.comment]
}

run "main_vpc_missing_fails" {
  command = plan

  variables {
    type = "private"
  }

  expect_failures = [var.main_vpc]
}

run "main_vpc_public_fails" {
  command = plan

  variables {
    main_vpc = { id = "vpc-0123456789abcdef0" }
  }

  expect_failures = [var.main_vpc]
}

run "main_vpc_id_fails" {
  command = plan

  variables {
    type     = "private"
    main_vpc = { id = "x" }
  }

  expect_failures = [var.main_vpc]
}

run "vpcs_public_fails" {
  command = plan

  variables {
    vpcs = { a = { id = "vpc-0123456789abcdef0" } }
  }

  expect_failures = [var.vpcs]
}

run "vpcs_id_fails" {
  command = plan

  variables {
    type     = "private"
    main_vpc = { id = "vpc-0123456789abcdef0" }
    vpcs     = { a = { id = "x" } }
  }

  expect_failures = [var.vpcs]
}

run "vpcs_twice_fails" {
  command = plan

  variables {
    type     = "private"
    main_vpc = { id = "vpc-0123456789abcdef0" }
    vpcs     = { a = { id = "vpc-0123456789abcdef0" } }
  }

  expect_failures = [var.vpcs]
}

run "authorized_vpcs_public_fails" {
  command = plan

  variables {
    authorized_vpcs = { a = { id = "vpc-0123456789abcdef0" } }
  }

  expect_failures = [var.authorized_vpcs]
}

run "authorized_vpcs_id_fails" {
  command = plan

  variables {
    type            = "private"
    main_vpc        = { id = "vpc-0123456789abcdef0" }
    authorized_vpcs = { a = { id = "x" } }
  }

  expect_failures = [var.authorized_vpcs]
}

run "delegation_set_both_fails" {
  command = plan

  variables {
    delegation_set = { create = true, id = "N1" }
  }

  expect_failures = [var.delegation_set]
}

run "delegation_set_private_fails" {
  command = plan

  variables {
    type           = "private"
    main_vpc       = { id = "vpc-0123456789abcdef0" }
    delegation_set = { create = true }
  }

  expect_failures = [var.delegation_set]
}

run "accelerated_recovery_private_fails" {
  command = plan

  variables {
    type                 = "private"
    main_vpc             = { id = "vpc-0123456789abcdef0" }
    accelerated_recovery = true
  }

  expect_failures = [var.accelerated_recovery]
}

run "record_description_fails" {
  command = plan

  variables {
    records = { a = { description = " ", type = "A", values = ["203.0.113.1"] } }
  }

  expect_failures = [var.records]
}

run "record_type_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "SPF", values = ["x"] } }
  }

  expect_failures = [var.records]
}

run "record_name_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], name = "a b" } }
  }

  expect_failures = [var.records]
}

run "record_values_and_alias_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], alias = { name = "x.example.com" } } }
  }

  expect_failures = [var.records]
}

run "record_alias_ttl_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", ttl = 5, alias = { name = "x.example.com" } } }
  }

  expect_failures = [var.records]
}

run "record_ttl_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], ttl = -1 } }
  }

  expect_failures = [var.records]
}

run "record_too_many_values_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = [for index in range(401) : "203.0.113.1"] } }
  }

  expect_failures = [var.records]
}

run "record_cname_values_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", name = "x", type = "CNAME", values = ["a.example.com", "b.example.com"] } }
  }

  expect_failures = [var.records]
}

run "record_cname_apex_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "CNAME", values = ["a.example.com"] } }
  }

  expect_failures = [var.records]
}

run "record_two_health_checks_fails" {
  command = plan

  variables {
    health_checks = { h = { endpoint = { domain_name = "a.example.com" } } }
    records       = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], health_check = "h", health_check_id = "x" } }
  }

  expect_failures = [var.records]
}

run "record_unknown_health_check_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], health_check = "h" } }
  }

  expect_failures = [var.records]
}

run "record_private_health_check_fails" {
  command = plan

  variables {
    type     = "private"
    main_vpc = { id = "vpc-0123456789abcdef0" }
    records  = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], health_check_id = "x" } }
  }

  expect_failures = [var.records]
}

run "routing_two_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { weight = 1, latency_region = "eu-west-1" } } }
  }

  expect_failures = [var.records]
}

run "set_identifier_without_routing_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], set_identifier = "x" } }
  }

  expect_failures = [var.records]
}

run "set_identifier_length_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { weight = 1 }, set_identifier = join("", [for index in range(129) : "a"]) } }
  }

  expect_failures = [var.records]
}

run "routing_ns_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", name = "x", type = "NS", values = ["ns.example.com"], routing = { weight = 1 } } }
  }

  expect_failures = [var.records]
}

run "multivalue_alias_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", alias = { name = "x.example.com" }, routing = { multivalue = true } } }
  }

  expect_failures = [var.records]
}

run "weight_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { weight = 256 } } }
  }

  expect_failures = [var.records]
}

run "failover_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { failover = "FIRST" } } }
  }

  expect_failures = [var.records]
}

run "failover_without_health_check_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { failover = "PRIMARY" } } }
  }

  expect_failures = [var.records]
}

run "latency_region_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { latency_region = "europe" } } }
  }

  expect_failures = [var.records]
}

run "geolocation_two_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { geolocation = { continent = "EU", country = "DE" } } } }
  }

  expect_failures = [var.records]
}

run "geolocation_continent_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { geolocation = { continent = "XX" } } } }
  }

  expect_failures = [var.records]
}

run "geoproximity_two_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { geoproximity = { aws_region = "eu-west-1", local_zone_group = "x" } } } }
  }

  expect_failures = [var.records]
}

run "geoproximity_bias_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { geoproximity = { aws_region = "eu-west-1", bias = 100 } } } }
  }

  expect_failures = [var.records]
}

run "geoproximity_coordinates_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { geoproximity = { coordinates = { latitude = "52.5200", longitude = "13.40" } } } } }
  }

  expect_failures = [var.records]
}

run "ip_based_two_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { ip_based = { location = "x" } } } }
  }

  expect_failures = [var.records]
}

run "ip_based_collection_fails" {
  command = plan

  variables {
    records = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { ip_based = { collection = "x", location = "x" } } } }
  }

  expect_failures = [var.records]
}

run "ip_based_private_fails" {
  command = plan

  variables {
    type     = "private"
    main_vpc = { id = "vpc-0123456789abcdef0" }
    records  = { a = { description = "A test record", type = "A", values = ["203.0.113.1"], routing = { ip_based = { collection_id = "x", location = "x" } } } }
  }

  expect_failures = [var.records]
}

run "records_twice_fails" {
  command = plan

  variables {
    records = { a = { description = "One", type = "A", values = ["203.0.113.1"] }, b = { description = "Two", type = "A", values = ["203.0.113.1"] } }
  }

  expect_failures = [terraform_data.descriptions]
}

run "records_mixed_routing_fails" {
  command = plan

  variables {
    records = { a = { description = "First one", type = "A", values = ["203.0.113.1"], routing = { weight = 1 } }, b = { description = "Second one", type = "A", values = ["203.0.113.1"], routing = { latency_region = "eu-west-1" } } }
  }

  expect_failures = [terraform_data.descriptions]
}

run "health_check_key_fails" {
  command = plan

  variables {
    health_checks = { A = { endpoint = { domain_name = "a.example.com" } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_two_fails" {
  command = plan

  variables {
    health_checks = { a = { endpoint = { domain_name = "a.example.com" }, alarm = { name = "x", region = "eu-west-1" } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_protocol_fails" {
  command = plan

  variables {
    health_checks = { a = { endpoint = { protocol = "UDP", domain_name = "a.example.com" } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_no_address_fails" {
  command = plan

  variables {
    health_checks = { a = { endpoint = {} } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_private_address_fails" {
  command = plan

  variables {
    health_checks = { a = { endpoint = { ip_address = "10.0.0.1" } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_tcp_port_fails" {
  command = plan

  variables {
    health_checks = { a = { endpoint = { protocol = "TCP", ip_address = "203.0.113.1" } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_port_fails" {
  command = plan

  variables {
    health_checks = { a = { endpoint = { domain_name = "a.example.com", port = 70000 } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_path_fails" {
  command = plan

  variables {
    health_checks = { a = { endpoint = { domain_name = "a.example.com", path = "x" } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_interval_fails" {
  command = plan

  variables {
    health_checks = { a = { endpoint = { domain_name = "a.example.com", interval_seconds = 20 } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_regions_fails" {
  command = plan

  variables {
    health_checks = { a = { endpoint = { domain_name = "a.example.com", regions = ["us-east-1"] } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_alarm_fails" {
  command = plan

  variables {
    health_checks = { a = { alarm = { name = "x", region = "eu-west-1", when_no_data = "Maybe" } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_nested_fails" {
  command = plan

  variables {
    health_checks = { a = { calculated = { health_check_ids = ["x"], healthy_threshold = 1 } }, b = { calculated = { health_checks = ["a"], healthy_threshold = 1 } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_no_children_fails" {
  command = plan

  variables {
    health_checks = { a = { calculated = { healthy_threshold = 1 } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_threshold_fails" {
  command = plan

  variables {
    health_checks = { a = { calculated = { health_check_ids = ["x"], healthy_threshold = 257 } } }
  }

  expect_failures = [var.health_checks]
}

run "health_check_routing_control_fails" {
  command = plan

  variables {
    health_checks = { a = { routing_control = { arn = "x" } } }
  }

  expect_failures = [var.health_checks]
}

run "cidr_key_fails" {
  command = plan

  variables {
    cidr_collections = { A = { locations = {} } }
  }

  expect_failures = [var.cidr_collections]
}

run "cidr_location_fails" {
  command = plan

  variables {
    cidr_collections = { a = { locations = { "a location too long" = ["203.0.113.0/24"] } } }
  }

  expect_failures = [var.cidr_collections]
}

run "cidr_range_fails" {
  command = plan

  variables {
    cidr_collections = { a = { locations = { x = ["203.0.113.0/25"] } } }
  }

  expect_failures = [var.cidr_collections]
}

run "dnssec_private_fails" {
  command = plan

  variables {
    type     = "private"
    main_vpc = { id = "vpc-0123456789abcdef0" }
    dnssec   = { create = true, key_signing_keys = { first = { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } } }
  }

  expect_failures = [var.dnssec]
}

run "dnssec_no_key_fails" {
  command = plan

  variables {
    dnssec = { create = true }
  }

  expect_failures = [var.dnssec]
}

run "dnssec_status_fails" {
  command = plan

  variables {
    dnssec = { create = true, signing_status = "ON", key_signing_keys = { first = { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } } }
  }

  expect_failures = [var.dnssec]
}

run "dnssec_key_region_fails" {
  command = plan

  variables {
    dnssec = { create = true, key_signing_keys = { first = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111" } } }
  }

  expect_failures = [var.dnssec]
}

run "dnssec_inactive_fails" {
  command = plan

  variables {
    dnssec = { create = true, key_signing_keys = { first = { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", status = "INACTIVE" } } }
  }

  expect_failures = [var.dnssec]
}

run "query_logs_private_fails" {
  command = plan

  variables {
    type       = "private"
    main_vpc   = { id = "vpc-0123456789abcdef0" }
    query_logs = { create = true }
    encryption = "aws_key"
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
    alarms = { thresholds = { dns_queries = 0 } }
  }

  expect_failures = [var.alarms]
}

run "protected_records" {
  command   = apply
  state_key = "protected"

  variables {
    exclusive_records = true

    records = {
      mail  = { description = "Mail, ask the network team", type = "MX", values = ["10 mx1.example.net"], protected = true }
      blue  = { description = "Old version of the API", name = "api", type = "A", values = ["203.0.113.1"], routing = { weight = 90 }, protected = true }
      green = { description = "New version of the API", name = "api", type = "A", values = ["203.0.113.2"], routing = { weight = 10 }, protected = true }
      open  = { description = "Can change at any time", name = "open", type = "A", values = ["203.0.113.3"] }
    }
  }

  assert {
    condition = { for name, protection in aws_cloudcontrolapi_resource.protection : name => jsondecode(protection.desired_state) } == {
      "example.com MX"    = { HostedZoneId = "Z0123456789ABCDEFGHIJ", RecordName = "example.com", RecordType = "MX", Comment = "Mail, ask the network team" }
      "api.example.com A" = { HostedZoneId = "Z0123456789ABCDEFGHIJ", RecordName = "api.example.com", RecordType = "A", Comment = "Old version of the API" }
    }
    error_message = "Each protected name and type needs one protection, with a description that AWS shows to who is refused."
  }

  assert {
    condition     = aws_cloudcontrolapi_resource.protection["example.com MX"].type_name == "AWS::Route53::RecordSetProtection"
    error_message = "The protection must be made through Cloud Control."
  }
}

run "protection_goes_and_the_record_stays" {
  command   = apply
  state_key = "protected"

  variables {
    records = { mail = { description = "Mail, ask the network team", type = "MX", values = ["10 mx9.example.net"] } }
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.protection) == 0 && one(aws_route53_record.this["mail"].records) == "10 mx9.example.net"
    error_message = "protected = false must take the protection away."
  }
}

run "protection_in_an_existing_zone" {
  command = apply

  variables {
    existing_zone = { id = "Z9999999999" }
    records       = { db = { description = "Database of the app", name = "DB", type = "CNAME", values = ["db.example.net"], protected = true } }
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.protection["db.example.com CNAME"].desired_state).HostedZoneId == "Z9999999999"
    error_message = "A record in the zone of another team can be protected too."
  }
}

run "protected_twice_different_fails" {
  command = plan

  variables {
    records = {
      blue  = { description = "Old version of the API", name = "api", type = "A", values = ["203.0.113.1"], routing = { weight = 90 }, protected = true }
      green = { description = "New version of the API", name = "api", type = "A", values = ["203.0.113.2"], routing = { weight = 10 } }
    }
  }

  expect_failures = [terraform_data.descriptions]
}

run "private_health_checks" {
  command   = apply
  state_key = "private_checks"

  variables {
    health_check_sources = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"], security_group_ids = ["sg-0a1b2c3d4e5f60002", "sg-0a1b2c3d4e5f60001"] } }
    health_checks = {
      app    = { endpoint = { domain_name = "app.corp.internal", path = "/health", search_string = "ok", interval_seconds = 10, failure_threshold = 2, measure_latency = true, private = { source = "main" } }, inverted = true }
      db     = { endpoint = { protocol = "TCP", ip_address = "10.0.0.5", port = 5432, private = { source_id = "source-of-another-call" } } }
      web    = { endpoint = { protocol = "HTTP", ip_address = "10.0.0.6", private = { source = "main" } } }
      public = { endpoint = { domain_name = "api.example.com" } }
    }
    records = { app = { description = "App in the VPC", name = "app", type = "A", values = ["10.0.0.4"], routing = { failover = "PRIMARY" }, health_check = "app" } }
    alarms  = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", private_sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:ops", disabled = ["web_unhealthy"] }
  }

  override_data {
    target = data.aws_subnet.source["main/0"]
    values = { vpc_id = "vpc-0123456789abcdef0", availability_zone_id = "euw1-az1" }
  }

  override_data {
    target = data.aws_subnet.source["main/1"]
    values = { vpc_id = "vpc-0123456789abcdef0", availability_zone_id = "euw1-az2" }
  }

  override_data {
    target = data.aws_subnet.source["main/2"]
    values = { vpc_id = "vpc-0123456789abcdef0", availability_zone_id = "euw1-az3" }
  }

  assert {
    condition = jsondecode(aws_cloudcontrolapi_resource.health_check_source["main"].desired_state) == {
      HealthCheckSourceConfig = {
        VpcId = "vpc-0123456789abcdef0"
        SubnetConfigurationList = [
          { SubnetId = "subnet-0a1b2c3d4e5f60001", AvailabilityZoneId = "euw1-az1", SecurityGroupIdList = ["sg-0a1b2c3d4e5f60001", "sg-0a1b2c3d4e5f60002"] },
          { SubnetId = "subnet-0a1b2c3d4e5f60002", AvailabilityZoneId = "euw1-az2", SecurityGroupIdList = ["sg-0a1b2c3d4e5f60001", "sg-0a1b2c3d4e5f60002"] },
          { SubnetId = "subnet-0a1b2c3d4e5f60003", AvailabilityZoneId = "euw1-az3", SecurityGroupIdList = ["sg-0a1b2c3d4e5f60001", "sg-0a1b2c3d4e5f60002"] },
        ]
      }
      Tags = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-main-main" }]
    }
    error_message = "The source must take its VPC and zones from the subnets."
  }

  assert {
    condition = jsondecode(aws_cloudcontrolapi_resource.private_health_check["app"].desired_state) == {
      HealthCheckConfig = { EndpointType = "PRIVATE", HealthCheckSourceId = "source-1", Type = "HTTPS_STR_MATCH", FullyQualifiedDomainName = "app.corp.internal", Port = 443, ResourcePath = "/health", SearchString = "ok", EnableSNI = true, RequestInterval = 10, FailureThreshold = 2, MeasureLatency = true, Inverted = true }
      HealthCheckTags   = [{ Key = "Application", Value = "shop" }, { Key = "Environment", Value = "dev" }, { Key = "ManagedBy", Value = "Terraform" }, { Key = "Name", Value = "shop-dev-main-app" }]
    }
    error_message = "Each field of a private endpoint must reach AWS."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.private_health_check["db"].desired_state).HealthCheckConfig == { EndpointType = "PRIVATE", HealthCheckSourceId = "source-of-another-call", Type = "TCP", IPAddress = "10.0.0.5", Port = 5432, EnableSNI = false, RequestInterval = 30, FailureThreshold = 3, MeasureLatency = false, Inverted = false }
    error_message = "TCP has no path, and the source can come from another call."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.private_health_check["web"].desired_state).HealthCheckConfig.Port == 80 && jsonencode(keys(aws_route53_health_check.this)) == jsonencode(["public"])
    error_message = "Only private checks go through Cloud Control, and HTTP takes port 80."
  }

  assert {
    condition     = output.health_check_source_ids["main"] == "source-1" && length(output.health_check_ids) == 4 && aws_route53_record.this["app"].health_check_id == output.health_check_ids["app"]
    error_message = "Records must use private checks like all others."
  }

  assert {
    condition     = jsonencode(keys(module.private_alarms.alarm_arns)) == jsonencode(["app_unhealthy", "db_unhealthy"]) && jsonencode(keys(module.alarms.alarm_arns)) == jsonencode(["public_unhealthy"]) && strcontains(module.private_alarms.alarm_arns["app_unhealthy"], ":eu-west-1:") && length(output.alarm_arns) == 3
    error_message = "The metrics of private checks are in the Region of the source, so their alarms must be there."
  }
}

run "private_health_checks_off_again" {
  command   = apply
  state_key = "private_checks"

  assert {
    condition     = length(aws_cloudcontrolapi_resource.health_check_source) + length(aws_cloudcontrolapi_resource.private_health_check) + length(module.private_alarms.alarm_arns) == 0
    error_message = "Without the inputs nothing may stay."
  }
}

run "source_with_two_subnets_in_one_zone_fails" {
  command = plan

  variables {
    health_check_sources = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"], security_group_ids = ["sg-0a1b2c3d4e5f60002", "sg-0a1b2c3d4e5f60001"] } }
  }

  expect_failures = [aws_cloudcontrolapi_resource.health_check_source]
}

run "source_with_two_subnets_outside_of_california_fails" {
  command = plan

  variables {
    health_check_sources = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
  }

  override_data {
    target = data.aws_subnet.source["main/1"]
    values = { vpc_id = "vpc-0123456789abcdef0", availability_zone_id = "euw1-az2" }
  }

  expect_failures = [aws_cloudcontrolapi_resource.health_check_source]
}

run "source_in_california_has_two_subnets" {
  command = plan

  variables {
    health_check_sources = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "us-west-1" }
  }

  override_data {
    target = data.aws_subnet.source["main/1"]
    values = { vpc_id = "vpc-0123456789abcdef0", availability_zone_id = "usw1-az3" }
  }

  assert {
    condition     = length(jsondecode(aws_cloudcontrolapi_resource.health_check_source["main"].desired_state).HealthCheckSourceConfig.SubnetConfigurationList) == 2
    error_message = "us-west-1 has only two zones."
  }
}

run "source_in_two_vpcs_fails" {
  command = plan

  variables {
    health_check_sources = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"], security_group_ids = ["sg-0a1b2c3d4e5f60002", "sg-0a1b2c3d4e5f60001"] } }
  }

  override_data {
    target = data.aws_subnet.source["main/0"]
    values = { vpc_id = "vpc-0123456789abcdef1", availability_zone_id = "euw1-az1" }
  }

  override_data {
    target = data.aws_subnet.source["main/1"]
    values = { vpc_id = "vpc-0123456789abcdef0", availability_zone_id = "euw1-az2" }
  }

  override_data {
    target = data.aws_subnet.source["main/2"]
    values = { vpc_id = "vpc-0123456789abcdef0", availability_zone_id = "euw1-az3" }
  }

  expect_failures = [aws_cloudcontrolapi_resource.health_check_source]
}

run "source_key_fails" {
  command = plan

  variables {
    health_check_sources = { Main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
  }

  expect_failures = [var.health_check_sources]
}

run "source_one_subnet_fails" {
  command = plan

  variables {
    health_check_sources = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
  }

  expect_failures = [var.health_check_sources]
}

run "source_no_security_group_fails" {
  command = plan

  variables {
    health_check_sources = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"], security_group_ids = [] } }
  }

  expect_failures = [var.health_check_sources]
}

run "source_too_many_tags_fails" {
  command = plan

  variables {
    tags                 = { for number in range(7) : "tag${number}" => "x" }
    health_check_sources = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"], security_group_ids = ["sg-0a1b2c3d4e5f60002", "sg-0a1b2c3d4e5f60001"] } }
  }

  expect_failures = [var.health_check_sources]
}

run "private_unknown_source_fails" {
  command = plan

  variables {
    health_checks = { app = { endpoint = { ip_address = "10.0.0.5", private = { source = "x" } } } }
  }

  expect_failures = [var.health_checks]
}

run "private_without_source_fails" {
  command = plan

  variables {
    health_checks = { app = { endpoint = { ip_address = "10.0.0.5", private = {} } } }
  }

  expect_failures = [var.health_checks]
}

run "private_source_arn_fails" {
  command = plan

  variables {
    health_checks = { app = { endpoint = { ip_address = "10.0.0.5", private = { source_id = "arn:aws:route53:::healthchecksource/source-1" } } } }
  }

  expect_failures = [var.health_checks]
}

run "private_disabled_fails" {
  command = plan

  variables {
    health_checks = { app = { endpoint = { ip_address = "10.0.0.5", private = { source_id = "source-1" } }, disabled = true } }
  }

  expect_failures = [var.health_checks]
}

run "private_regions_fails" {
  command = plan

  variables {
    health_checks = { app = { endpoint = { ip_address = "10.0.0.5", private = { source_id = "source-1" }, regions = ["us-east-1", "eu-west-1", "sa-east-1"] } } }
  }

  expect_failures = [var.health_checks]
}

run "private_loopback_fails" {
  command = plan

  variables {
    health_checks = { app = { endpoint = { ip_address = "127.0.0.1", private = { source_id = "source-1" } } } }
  }

  expect_failures = [var.health_checks]
}

run "private_metadata_ipv6_fails" {
  command = plan

  variables {
    health_checks = { app = { endpoint = { ip_address = "fd00:ec2::254", private = { source_id = "source-1" } } } }
  }

  expect_failures = [var.health_checks]
}

run "private_in_calculated_fails" {
  command = plan

  variables {
    health_checks = {
      app = { endpoint = { ip_address = "10.0.0.5", private = { source_id = "source-1" } } }
      all = { calculated = { health_checks = ["app"], healthy_threshold = 1 } }
    }
  }

  expect_failures = [var.health_checks]
}

run "private_alarm_topic_fails" {
  command = plan

  variables {
    alarms = { private_sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "private_alarm_without_topic_fails" {
  command = plan

  variables {
    alarms        = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" }
    health_checks = { app = { endpoint = { ip_address = "10.0.0.5", private = { source_id = "source-1" } } } }
  }

  expect_failures = [var.alarms]
}
