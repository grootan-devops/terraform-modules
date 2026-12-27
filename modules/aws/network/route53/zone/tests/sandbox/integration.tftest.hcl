variable "sandbox_zone" {
  type = string
}

variable "sandbox_domain" {
  type = string
}

provider "aws" {}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

variables {
  application = "zone-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../vpc"
  }

  variables {
    cidr_block = "10.91.0.0/24"
    encryption = "aws_key"
    subnets    = { data = { type = "isolated", cidr_blocks = { (var.sandbox_zone) = "10.91.0.0/28" } } }
  }
}

run "setup_second_vpc" {
  state_key = "second_vpc"

  module {
    source = "../../vpc"
  }

  variables {
    name       = "second"
    cidr_block = "10.92.0.0/24"
    encryption = "aws_key"
    subnets    = { data = { type = "isolated", cidr_blocks = { (var.sandbox_zone) = "10.92.0.0/28" } } }
  }
}

run "setup_signing_key" {
  state_key = "signing_key"

  module {
    source = "../../../security/kms"
  }

  providers = { aws = aws.us_east_1 }

  variables {
    key_spec                = "ECC_NIST_P256"
    key_usage               = "SIGN_VERIFY"
    deletion_window_in_days = 7

    service_principals = {
      dnssec = {
        service         = "dnssec-route53.amazonaws.com"
        actions         = ["kms:DescribeKey", "kms:GetPublicKey", "kms:Sign", "kms:CreateGrant"]
        source_accounts = [split(":", run.setup_vpc.arn)[4]]
      }
    }
  }
}

run "public_zone" {
  state_key = "public"

  variables {
    domain_name       = var.sandbox_domain
    type              = "public"
    encryption        = "aws_key"
    query_logs        = { create = true }
    dnssec            = { create = true, key_signing_keys = { first = { kms_key_arn = run.setup_signing_key.arn } } }
    delegation_set    = { create = true }
    exclusive_records = true
    cidr_collections  = { networks = { locations = { office = ["203.0.113.0/24"] } } }

    health_checks = {
      site = { endpoint = { domain_name = "aws.amazon.com" } }
      both = { calculated = { health_checks = ["site"], healthy_threshold = 1 } }
    }

    records = {
      text      = { description = "A value above 255 characters", protected = true, name = "long", type = "TXT", values = [join("", [for index in range(300) : "a"])] }
      primary   = { description = "Failover, first", name = "failover", type = "A", values = ["203.0.113.1"], routing = { failover = "PRIMARY" }, health_check = "site" }
      secondary = { description = "Failover, second", name = "failover", type = "A", values = ["203.0.113.2"], routing = { failover = "SECONDARY" } }
      office    = { description = "Office network", name = "ip", type = "A", values = ["203.0.113.3"], routing = { ip_based = { collection = "networks", location = "office" } } }
      others    = { description = "Other networks", name = "ip", type = "A", values = ["203.0.113.4"], routing = { ip_based = { collection = "networks", location = "*" } } }
    }

    alarms = { create = true }
  }

  assert {
    condition     = can(regex("^Z", output.id)) && length(output.name_servers) == 4 && can(regex("^[0-9]+ 13 2 ", output.ds_records["first"]))
    error_message = "AWS must accept the zone and sign it."
  }

  assert {
    condition     = length(aws_route53_query_log.this) == 1 && length(output.alarm_arns) == 4
    error_message = "AWS must accept the query log with the policy on the log group, and the alarms."
  }
}

run "public_zone_again" {
  state_key = "public"
  command   = plan

  variables {
    domain_name       = var.sandbox_domain
    type              = "public"
    encryption        = "aws_key"
    query_logs        = { create = true }
    dnssec            = { create = true, signing_status = "NOT_SIGNING", key_signing_keys = { first = { kms_key_arn = run.setup_signing_key.arn } } }
    delegation_set    = { create = true }
    exclusive_records = true
  }

  assert {
    condition     = length(aws_route53_zone.this) == 1
    error_message = "The zone must stay when the records go."
  }
}

run "private_zone" {
  state_key = "private"

  variables {
    domain_name = "zone-sbx.internal"
    type        = "private"
    main_vpc    = { id = run.setup_vpc.id }
    vpcs        = { second = { id = run.setup_second_vpc.id } }
    records     = { app = { description = "An app in the VPC", protected = true, name = "app", type = "A", values = ["10.91.0.5"] } }
  }

  assert {
    condition     = aws_route53_zone_association.this["second"].vpc_id == run.setup_second_vpc.id && aws_route53_record.this["app"].fqdn == "app.zone-sbx.internal"
    error_message = "AWS must join both VPCs to the zone."
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.protection) == 1 && aws_cloudcontrolapi_resource.protection["app.zone-sbx.internal A"].id != ""
    error_message = "AWS must protect the record."
  }
}

run "private_zone_unlock_and_change" {
  state_key = "private"

  variables {
    domain_name = "zone-sbx.internal"
    type        = "private"
    main_vpc    = { id = run.setup_vpc.id }
    vpcs        = { second = { id = run.setup_second_vpc.id } }
    records     = { app = { description = "An app in the VPC", name = "app", type = "A", values = ["10.91.0.6"] } }
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.protection) == 0 && one(aws_route53_record.this["app"].records) == "10.91.0.6"
    error_message = "One apply must take the protection away first, and then change the record."
  }
}

run "setup_source_vpc" {
  state_key = "source_vpc"

  module {
    source = "../../vpc"
  }

  variables {
    name       = "source"
    cidr_block = "10.93.0.0/24"
    encryption = "aws_key"
    subnets = { data = { type = "isolated", cidr_blocks = {
      "${substr(var.sandbox_zone, 0, length(var.sandbox_zone) - 1)}a" = "10.93.0.0/28"
      "${substr(var.sandbox_zone, 0, length(var.sandbox_zone) - 1)}b" = "10.93.0.16/28"
      "${substr(var.sandbox_zone, 0, length(var.sandbox_zone) - 1)}c" = "10.93.0.32/28"
    } } }
  }
}

run "setup_source_security_group" {
  state_key = "source_security_group"

  module {
    source = "../../security-group"
  }

  variables {
    description = "Route 53 sandbox test"
    vpc_id      = run.setup_source_vpc.id
    egress      = { all = { cidr_ipv4 = "10.93.0.0/24", from_port = 443, to_port = 443 } }
  }
}

run "private_health_check" {
  state_key = "source"

  variables {
    name        = "checks"
    domain_name = "checks-sbx.internal"
    type        = "private"
    main_vpc    = { id = run.setup_source_vpc.id }

    health_check_sources = {
      test = { subnet_ids = run.setup_source_vpc.subnet_ids["data"], security_group_ids = [run.setup_source_security_group.id] }
    }

    health_checks = {
      app = { endpoint = { ip_address = "10.93.0.5", private = { source = "test" } } }
    }

    records = {
      main  = { description = "Failover, first", name = "app", type = "A", values = ["10.93.0.5"], routing = { failover = "PRIMARY" }, health_check = "app" }
      spare = { description = "Failover, second", name = "app", type = "A", values = ["10.93.0.6"], routing = { failover = "SECONDARY" } }
    }

    alarms = { create = true }
  }

  assert {
    condition     = output.health_check_source_ids["test"] != "" && output.health_check_ids["app"] != "" && length(module.private_alarms.alarm_arns) == 1
    error_message = "AWS must accept the source, a health check that uses it, and its alarm."
  }
}
