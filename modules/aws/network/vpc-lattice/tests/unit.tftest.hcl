variables {
  application = "shop"
  environment = "dev"
  name        = "lattice"
}

mock_provider "aws" {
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

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_ec2_managed_prefix_list" {
    defaults = { id = "pl-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_vpclattice_service_network" {
    defaults = {
      id  = "sn-0123456789abcdef0"
      arn = "arn:aws:vpc-lattice:us-east-1:111122223333:servicenetwork/sn-0123456789abcdef0"
    }
  }

  mock_resource "aws_vpclattice_service_network_vpc_association" {
    defaults = { id = "snva-0123456789abcdef0" }
  }

  mock_resource "aws_vpclattice_service_network_service_association" {
    defaults = { dns_entry = [{ domain_name = "prices.example.vpc-lattice-svcs.us-east-1.on.aws", hosted_zone_id = "Z1" }] }
  }

  mock_resource "aws_vpclattice_service_network_resource_association" {
    defaults = { dns_entry = [{ domain_name = "orders.example.vpc-lattice-rsc.us-east-1.on.aws", hosted_zone_id = "Z1" }] }
  }

  mock_resource "aws_vpclattice_service" {
    defaults = {
      id        = "svc-0123456789abcdef0"
      arn       = "arn:aws:vpc-lattice:us-east-1:111122223333:service/svc-0123456789abcdef0"
      dns_entry = [{ domain_name = "prices.example.vpc-lattice-svcs.us-east-1.on.aws", hosted_zone_id = "Z0123456789ABCDEFGHIJ" }]
    }
  }

  mock_resource "aws_vpclattice_target_group" {
    defaults = {
      id  = "tg-0123456789abcdef0"
      arn = "arn:aws:vpc-lattice:us-east-1:111122223333:targetgroup/tg-0123456789abcdef0"
    }
  }

  mock_resource "aws_vpclattice_listener" {
    defaults = { listener_id = "listener-0123456789abcdef0" }
  }

  mock_resource "aws_vpclattice_resource_gateway" {
    defaults = {
      id  = "rgw-0123456789abcdef0"
      arn = "arn:aws:vpc-lattice:us-east-1:111122223333:resourcegateway/rgw-0123456789abcdef0"
    }
  }

  mock_resource "aws_vpclattice_resource_configuration" {
    defaults = {
      id  = "rcfg-0123456789abcdef0"
      arn = "arn:aws:vpc-lattice:us-east-1:111122223333:resourceconfiguration/rcfg-0123456789abcdef0"
    }
  }

  mock_resource "aws_vpclattice_domain_verification" {
    defaults = {
      id               = "dv-0123456789abcdef0"
      status           = "PENDING"
      txt_record_name  = "_11111aaaaaaaaa"
      txt_record_value = "vpc-lattice:1111aaaaaaa"
    }
  }
}

run "nothing_to_make" {
  command = plan

  expect_failures = [var.resource_gateways]
}

run "network_defaults" {
  command = plan

  variables {
    service_network = {}
  }

  assert {
    condition     = aws_vpclattice_service_network.this[0].name == "shop-dev-lattice" && aws_vpclattice_service_network.this[0].auth_type == "AWS_IAM" && length(aws_vpclattice_auth_policy.service_network) == 1
    error_message = "The network must be named after the inputs and check every request."
  }

  assert {
    condition     = length(aws_vpclattice_service.this) + length(aws_vpclattice_resource_gateway.this) + length(aws_vpclattice_service_network_vpc_association.this) + length(aws_vpclattice_service_network_service_association.this) + length(aws_vpclattice_service_network_service_association.other_service) + length(aws_vpclattice_service_network_resource_association.this) + length(aws_vpclattice_service_network_resource_association.other_resource) + length(aws_vpclattice_access_log_subscription.service_network) + length(module.log_group) + length(output.alarm_arns) == 0
    error_message = "Nothing else may exist by default."
  }

  assert {
    condition     = aws_vpclattice_service_network.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-lattice", ManagedBy = "Terraform" })
    error_message = "The network needs the four governance tags."
  }
}

run "service_defaults" {
  command = plan

  variables {
    services = { prices = { listeners = { https = {} } } }
  }

  assert {
    condition     = aws_vpclattice_service.this["prices"].name == "shop-dev-lattice-prices" && aws_vpclattice_service.this["prices"].auth_type == "AWS_IAM" && aws_vpclattice_service.this["prices"].idle_timeout_seconds == 60 && aws_vpclattice_service.this["prices"].custom_domain_name == null
    error_message = "The service must be named after the inputs and its label, and check every request."
  }

  assert {
    condition     = aws_vpclattice_listener.this["prices/https"].name == "https" && aws_vpclattice_listener.this["prices/https"].protocol == "HTTPS" && aws_vpclattice_listener.this["prices/https"].port == 443 && aws_vpclattice_listener.this["prices/https"].default_action[0].fixed_response[0].status_code == 404 && length(aws_vpclattice_listener.this["prices/https"].default_action[0].forward) == 0
    error_message = "A listener must be HTTPS on 443 and answer 404."
  }

  assert {
    condition     = length(aws_vpclattice_service_network.this) + length(aws_vpclattice_resource_gateway.this) + length(aws_vpclattice_target_group.this) + length(aws_vpclattice_listener_rule.this) + length(aws_vpclattice_target_group_attachment.this) + length(aws_lambda_permission.this) + length(aws_route53_record.service) + length(aws_vpclattice_service_network_service_association.this) + length(aws_vpclattice_service_network_service_association.other_network) + length(aws_vpclattice_access_log_subscription.service) + length(module.log_group) + length(output.alarm_arns) == 0
    error_message = "An app team must be able to make only its service, and nothing else may exist by default."
  }

  assert {
    condition     = output.service_network_id == null && output.service_network_arn == null
    error_message = "Without a network its outputs must be null."
  }
}

run "resource_gateway_defaults" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_gateway.this["data"].name == "shop-dev-lattice-data" && aws_vpclattice_resource_gateway.this["data"].ip_address_type == "IPV4" && aws_vpclattice_resource_gateway.this["data"].ipv4_addresses_per_eni == 16 && aws_vpclattice_resource_gateway.this["data"].resource_config_dns_resolution == "PUBLIC"
    error_message = "The gateway must have the defaults of AWS, sent as values."
  }

  assert {
    condition     = aws_vpclattice_resource_gateway.this["data"].vpc_id == "vpc-0123456789abcdef0" && length(aws_vpclattice_resource_gateway.this["data"].subnet_ids) == 2 && aws_vpclattice_resource_gateway.this["data"].security_group_ids == toset(["sg-0123456789abcdef0"]) && aws_vpclattice_resource_gateway.this["data"].tags["Name"] == "shop-dev-lattice-data"
    error_message = "The network of the gateway must follow the inputs."
  }

  assert {
    condition     = length(aws_vpclattice_service_network.this) + length(aws_vpclattice_service.this) + length(aws_vpclattice_resource_configuration.this) + length(aws_vpclattice_resource_configuration.member) + length(aws_vpclattice_service_network_resource_association.this) + length(aws_vpclattice_service_network_resource_association.other_network) + length(aws_vpclattice_domain_verification.this) + length(aws_route53_record.verification) + length(aws_vpclattice_access_log_subscription.resource) + length(module.log_group) + length(output.alarm_arns) == 0
    error_message = "A database team must be able to make only its gateway, and nothing else may exist by default."
  }
}

run "everything_joins" {
  command   = apply
  state_key = "joined"

  variables {
    service_network = {
      other_services  = { billing = "arn:aws:vpc-lattice:us-east-1:444455556666:service/svc-0123456789abcdef1" }
      other_resources = { reports = { id = "arn:aws:vpc-lattice:us-east-1:444455556666:resourceconfiguration/rcfg-0123456789abcdef1" } }
    }

    services = {
      prices = { listeners = { https = {} }, other_service_networks = { partner = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef1" } }
      stock  = { listeners = { https = {} } }
    }

    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { orders = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"], private_dns_enabled = false } }
      }
      office = {
        vpc_id             = "vpc-0123456789abcdef1"
        subnet_ids         = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { printer = { ip = { address = "10.1.0.10" }, port_ranges = ["9100"] } }
      }
    }
  }

  assert {
    condition     = toset(keys(aws_vpclattice_service_network_service_association.this)) == toset(["prices", "stock"]) && aws_vpclattice_service_network_service_association.this["prices"].service_network_identifier == "sn-0123456789abcdef0" && aws_vpclattice_service_network_service_association.this["prices"].service_identifier == "svc-0123456789abcdef0"
    error_message = "Every service of the call must join its network by itself."
  }

  assert {
    condition     = toset(keys(aws_vpclattice_service_network_resource_association.this)) == toset(["orders", "printer"]) && aws_vpclattice_service_network_resource_association.this["orders"].service_network_identifier == "sn-0123456789abcdef0" && aws_vpclattice_service_network_resource_association.this["orders"].resource_configuration_identifier == "rcfg-0123456789abcdef0" && !aws_vpclattice_service_network_resource_association.this["orders"].private_dns_enabled
    error_message = "Every resource of every gateway must join the network by itself, with its DNS choice."
  }

  assert {
    condition     = join(",", keys(aws_vpclattice_service_network_service_association.other_network)) == "prices/partner" && join(",", keys(aws_vpclattice_service_network_service_association.other_service)) == "billing" && join(",", keys(aws_vpclattice_service_network_resource_association.other_resource)) == "reports"
    error_message = "Services and resources from outside, and networks from outside, must have their own association."
  }

  assert {
    condition     = aws_vpclattice_resource_gateway.this["office"].vpc_id == "vpc-0123456789abcdef1" && aws_vpclattice_resource_configuration.this["printer"].name == "shop-dev-lattice-printer" && toset(keys(output.resource_gateway_arns)) == toset(["data", "office"])
    error_message = "One call must take gateways in several VPCs."
  }

  assert {
    condition     = toset(keys(output.service_dns_names)) == toset(["prices", "stock", "billing"]) && toset(keys(output.resource_dns_names)) == toset(["orders", "printer", "reports"])
    error_message = "The DNS names must be outputs by label, also for things from outside."
  }
}

run "some_stay_out" {
  command   = apply
  state_key = "joined"

  variables {
    service_network = {}

    services = {
      prices = { listeners = { https = {} }, join_service_network = false }
      stock  = { listeners = { https = {} } }
    }

    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { orders = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"], join_service_network = false } }
      }
    }
  }

  assert {
    condition     = join(",", keys(aws_vpclattice_service_network_service_association.this)) == "stock" && length(aws_vpclattice_service_network_resource_association.this) == 0 && length(aws_vpclattice_service.this) == 2 && length(aws_vpclattice_resource_configuration.this) == 1
    error_message = "join_service_network = false must keep a service or resource out of the network."
  }
}

run "network_removed" {
  command   = apply
  state_key = "joined"

  variables {
    services = { stock = { listeners = { https = {} } } }
  }

  assert {
    condition     = length(aws_vpclattice_service_network.this) == 0 && length(aws_vpclattice_service_network_service_association.this) == 0 && length(aws_vpclattice_resource_gateway.this) == 0 && output.service_ids["stock"] == "svc-0123456789abcdef0"
    error_message = "The network and the gateway must go and the service must stay."
  }
}

run "same_group_label_in_two_services" {
  command = plan

  variables {
    services = {
      prices     = { target_groups = { old-api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }, listeners = { https = { forward = { old-api = 100 } } } }
      prices-old = { target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }, listeners = { https = { forward = { api = 100 } } } }
    }
  }

  assert {
    condition     = length(distinct([for group in aws_vpclattice_target_group.this : group.name])) == 2 && startswith(aws_vpclattice_target_group.this["prices/old-api"].name, "shop-dev-lattice-prices-old-api-") && startswith(aws_vpclattice_target_group.this["prices-old/api"].name, "shop-dev-lattice-prices-old-api-")
    error_message = "Target groups of two services must have different names, also when their labels read the same."
  }
}

run "service_label_used_outside" {
  command = plan

  variables {
    service_network = { other_services = { prices = "svc-0123456789abcdef1" } }
    services        = { prices = { listeners = { https = {} } } }
  }

  expect_failures = [var.services]
}

run "resource_label_used_outside" {
  command = plan

  variables {
    service_network = { other_resources = { orders = { id = "rcfg-0123456789abcdef1" } } }
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { orders = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_label_in_two_gateways" {
  command = plan

  variables {
    resource_gateways = {
      a = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { orders = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"] } }
      }
      b = {
        vpc_id             = "vpc-0123456789abcdef1"
        subnet_ids         = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { orders = { ip = { address = "10.1.0.10" }, port_ranges = ["5432"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_network_twice" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { orders = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"], other_service_networks = { a = { id = "sn-0123456789abcdef0" }, b = { id = "arn:aws:vpc-lattice:us-east-1:111122223333:servicenetwork/sn-0123456789abcdef0" } } } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_private_dns_for_every_network" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { orders = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"], private_dns_enabled = false, other_service_networks = { a = { id = "sn-0123456789abcdef0" }, b = { id = "sn-0123456789abcdef1", private_dns_enabled = true } } } }
      }
    }
  }

  assert {
    condition     = !aws_vpclattice_service_network_resource_association.other_network["orders/a"].private_dns_enabled && aws_vpclattice_service_network_resource_association.other_network["orders/b"].private_dns_enabled
    error_message = "The DNS choice of the resource must count for each network that has none of its own."
  }
}

run "resource_gateway_label_wrong" {
  command = plan

  variables {
    resource_gateways = {
      "A B" = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_gateway_null" {
  command = plan

  variables {
    resource_gateways = { data = null }
  }

  expect_failures = [var.resource_gateways]
}

run "service_null" {
  command = plan

  variables {
    services = { prices = null }
  }

  expect_failures = [var.services]
}

run "service_label_wrong" {
  command = plan

  variables {
    services = { "A B" = { listeners = { https = {} } } }
  }

  expect_failures = [var.services]
}

run "service_name_at_limit" {
  command = plan

  variables {
    services = { (replace(format("%23s", ""), " ", "x")) = { listeners = { https = {} } } }
  }

  assert {
    condition     = length(one(values(aws_vpclattice_service.this)).name) == 40
    error_message = "40 characters must be accepted."
  }
}

run "service_name_too_long" {
  command = plan

  variables {
    services = { (replace(format("%24s", ""), " ", "x")) = { listeners = { https = {} } } }
  }

  expect_failures = [var.services]
}

run "service_without_listener" {
  command = plan

  variables {
    services = { prices = { listeners = {} } }
  }

  expect_failures = [var.services]
}

run "service_network_twice" {
  command = plan

  variables {
    services = { prices = { listeners = { https = {} }, other_service_networks = { a = "sn-0123456789abcdef0", b = "arn:aws:vpc-lattice:us-east-1:111122223333:servicenetwork/sn-0123456789abcdef0" } } }
  }

  expect_failures = [var.services]
}

run "service_domain_twice" {
  command = plan

  variables {
    services = {
      a = { listeners = { http = { protocol = "HTTP" } }, custom_domain = { name = "api.example.com", route53 = { zone_id = "Z0123456789ABCDEFGHIJ" } } }
      b = { listeners = { http = { protocol = "HTTP" } }, custom_domain = { name = "api.example.com", route53 = { zone_id = "Z0123456789ABCDEFGHIJ" } } }
    }
  }

  expect_failures = [var.services]
}

run "tls_service_in_checked_network" {
  command = plan

  variables {
    service_network = {}
    services = {
      prices = {
        auth_type     = "NONE"
        custom_domain = { name = "prices.example.com" }
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", protocol = "TCP" } }
        listeners     = { https = { protocol = "TLS_PASSTHROUGH", forward = { api = 100 } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "tls_service_in_open_network" {
  command = plan

  variables {
    service_network = { auth_type = "NONE" }
    services = {
      prices = {
        auth_type     = "NONE"
        custom_domain = { name = "prices.example.com" }
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", protocol = "TCP" } }
        listeners     = { https = { protocol = "TLS_PASSTHROUGH", forward = { api = 100 } } }
      }
    }
  }

  assert {
    condition     = length(aws_vpclattice_service_network_service_association.this) == 1
    error_message = "A network without check must take a service with TLS passthrough."
  }
}

run "tls_service_outside_the_network" {
  command = plan

  variables {
    service_network = {}
    services = {
      prices = {
        auth_type            = "NONE"
        join_service_network = false
        custom_domain        = { name = "prices.example.com" }
        target_groups        = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", protocol = "TCP" } }
        listeners            = { https = { protocol = "TLS_PASSTHROUGH", forward = { api = 100 } } }
      }
    }
  }

  assert {
    condition     = length(aws_vpclattice_service.this) == 1 && length(aws_vpclattice_service_network_service_association.this) == 0
    error_message = "The check of the network must not matter for a service that stays out."
  }
}

run "other_service_twice" {
  command = plan

  variables {
    service_network = { other_services = { a = "svc-0123456789abcdef0", b = "arn:aws:vpc-lattice:us-east-1:111122223333:service/svc-0123456789abcdef0" } }
  }

  expect_failures = [var.service_network]
}

run "other_resource_twice" {
  command = plan

  variables {
    service_network = { other_resources = { a = { id = "rcfg-0123456789abcdef0" }, b = { id = "rcfg-0123456789abcdef0" } } }
  }

  expect_failures = [var.service_network]
}

run "access_differs_by_part" {
  command   = apply
  state_key = "access"

  variables {
    service_network = { access = { organization_ids = ["o-secondorgid", "o-exampleorgid"] } }
    services = {
      prices = { listeners = { https = {} } }
      stock  = { listeners = { https = {} }, access = { account_ids = ["444455556666"] } }
      open   = { listeners = { https = {} }, auth_type = "NONE" }
    }
  }

  assert {
    condition     = jsondecode(aws_vpclattice_auth_policy.service_network[0].policy).Statement[0].Sid == "AllowOrganizations" && jsonencode(jsondecode(aws_vpclattice_auth_policy.service["prices"].policy).Statement[0].Principal.AWS) == jsonencode(["arn:aws:iam::111122223333:root"]) && jsonencode(jsondecode(aws_vpclattice_auth_policy.service["stock"].policy).Statement[0].Principal.AWS) == jsonencode(["arn:aws:iam::444455556666:root"])
    error_message = "The network and each service must have their own access."
  }

  assert {
    condition     = aws_vpclattice_service_network.this[0].auth_type == "AWS_IAM" && aws_vpclattice_service.this["open"].auth_type == "NONE" && aws_vpclattice_service.this["prices"].auth_type == "AWS_IAM"
    error_message = "The check must be switched for one service only."
  }
}

run "outputs" {
  command   = apply
  state_key = "outputs"

  variables {
    services = { prices = { listeners = { https = {} } } }
  }

  assert {
    condition     = output.service_ids["prices"] == "svc-0123456789abcdef0" && endswith(output.service_arns["prices"], ":service/svc-0123456789abcdef0") && output.service_dns_names["prices"] == "prices.example.vpc-lattice-svcs.us-east-1.on.aws" && output.service_dns_zone_ids["prices"] == "Z0123456789ABCDEFGHIJ"
    error_message = "The ID, ARN and DNS name of a service must be outputs."
  }

  assert {
    condition     = output.prefix_list_id == "pl-0123456789abcdef0"
    error_message = "The prefix list of Lattice must be an output."
  }

  assert {
    condition     = jsondecode(output.client_policies_json["prices"]).Statement[0].Action == "vpc-lattice-svcs:Invoke" && jsondecode(output.client_policies_json["prices"]).Statement[0].Resource == "arn:aws:vpc-lattice:us-east-1:111122223333:service/svc-0123456789abcdef0/*"
    error_message = "The client policy must allow only this service."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                 = null
    domain_verifications = null
    access_logs          = null
    encryption           = null
    kms_key_arn          = null
    alarms               = null

    service_network = { auth_type = null, access = null, auth_policy_json = null, vpcs = null, other_services = null, other_resources = null }

    services = {
      prices = {
        auth_type              = null
        access                 = null
        auth_policy_json       = null
        idle_timeout_seconds   = null
        custom_domain          = null
        target_groups          = null
        join_service_network   = null
        other_service_networks = null
        listeners              = { https = { protocol = null, port = null, forward = null, fixed_response = null, rules = null } }
      }
    }

    resource_gateways = {
      data = {
        vpc_id                 = "vpc-0123456789abcdef0"
        subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids     = ["sg-0123456789abcdef0"]
        ip_address_type        = null
        ipv4_addresses_per_eni = null
        dns_resolution         = null
        resources              = null
      }
    }
  }

  assert {
    condition     = aws_vpclattice_service_network.this[0].auth_type == "AWS_IAM" && aws_vpclattice_service.this["prices"].auth_type == "AWS_IAM" && aws_vpclattice_listener.this["prices/https"].port == 443 && length(aws_vpclattice_service_network_service_association.this) == 1 && aws_vpclattice_resource_gateway.this["data"].ipv4_addresses_per_eni == 16
    error_message = "Null must mean the default."
  }
}

run "null_parts" {
  command = plan

  variables {
    service_network   = null
    services          = null
    resource_gateways = null
  }

  expect_failures = [var.resource_gateways]
}

run "application_empty" {
  command = plan

  variables {
    application     = ""
    service_network = {}
  }

  expect_failures = [var.application]
}

run "application_capital" {
  command = plan

  variables {
    application     = "Shop"
    service_network = {}
  }

  expect_failures = [var.application]
}

run "application_double_hyphen" {
  command = plan

  variables {
    application     = "my--shop"
    service_network = {}
  }

  expect_failures = [var.application]
}

run "application_reserved" {
  command = plan

  variables {
    application     = "svc"
    service_network = {}
  }

  expect_failures = [var.application]
}

run "application_reserved_with_more" {
  command = plan

  variables {
    application     = "rcfg-shop"
    service_network = {}
  }

  expect_failures = [var.application]
}

run "environment_unknown" {
  command = plan

  variables {
    environment     = "production"
    service_network = {}
  }

  expect_failures = [var.environment]
}

run "environment_prod" {
  command = plan

  variables {
    environment     = "prod"
    service_network = {}
  }

  assert {
    condition     = aws_vpclattice_service_network.this[0].name == "shop-prod-lattice" && aws_vpclattice_service_network.this[0].auth_type == "AWS_IAM"
    error_message = "The environment must only change the name."
  }
}

run "name_empty" {
  command = plan

  variables {
    name            = ""
    service_network = {}
  }

  expect_failures = [var.name]
}

run "name_hyphen_at_end" {
  command = plan

  variables {
    name            = "main-"
    service_network = {}
  }

  expect_failures = [var.name]
}

run "name_at_limit" {
  command = plan

  variables {
    name            = replace(format("%54s", ""), " ", "x")
    service_network = {}
  }

  assert {
    condition     = length(aws_vpclattice_service_network.this[0].name) == 63
    error_message = "63 characters must be accepted for a network."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name            = replace(format("%55s", ""), " ", "x")
    service_network = {}
  }

  expect_failures = [var.name]
}

run "tags_merge" {
  command = plan

  variables {
    tags            = { Team = "net", Name = "other" }
    service_network = {}
    services        = { prices = { listeners = { https = {} } } }
  }

  assert {
    condition     = aws_vpclattice_service_network.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-lattice", ManagedBy = "Terraform", Team = "net" }) && aws_vpclattice_service.this["prices"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-lattice-prices", ManagedBy = "Terraform", Team = "net" })
    error_message = "Caller tags must be kept and governance tags must win."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    tags            = { for i in range(46) : "key${i}" => replace(format("%256s", ""), " ", "v") }
    service_network = {}
  }

  assert {
    condition     = length(aws_vpclattice_service_network.this[0].tags) == 50
    error_message = "46 caller tags must be accepted."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags            = { for i in range(47) : "key${i}" => "v" }
    service_network = {}
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags            = { "a*b" = "v" }
    service_network = {}
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags            = { "AWS:owner" = "v" }
    service_network = {}
  }

  expect_failures = [var.tags]
}

run "logs_of_every_part" {
  command   = apply
  state_key = "logs"

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    access_logs     = { cloudwatch = { enabled = true } }
    service_network = {}
    services        = { prices = { listeners = { https = {} } }, stock = { listeners = { https = {} } } }
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { orders = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"] }, prices = { ip = { address = "10.0.0.11" }, port_ranges = ["5432"] } }
      }
    }
  }

  assert {
    condition = output.log_group_names == tomap({
      service_network   = "/aws/vendedlogs/vpc-lattice/shop-dev-lattice/service-network"
      prices            = "/aws/vendedlogs/vpc-lattice/shop-dev-lattice/service-prices"
      stock             = "/aws/vendedlogs/vpc-lattice/shop-dev-lattice/service-stock"
      resource_gateways = "/aws/vendedlogs/vpc-lattice/shop-dev-lattice/resources"
    })
    error_message = "The network, each service and the resources need one log group each, with different names."
  }

  assert {
    condition     = toset(keys(aws_vpclattice_access_log_subscription.service_network)) == toset(["cloudwatch/service", "cloudwatch/resource"]) && toset(keys(aws_vpclattice_access_log_subscription.service)) == toset(["prices/cloudwatch", "stock/cloudwatch"]) && toset(keys(aws_vpclattice_access_log_subscription.resource)) == toset(["orders/cloudwatch", "prices/cloudwatch"])
    error_message = "Each part must write to its log group, also when a service and a resource have the same label."
  }

  assert {
    condition     = aws_vpclattice_access_log_subscription.service_network["cloudwatch/service"].resource_identifier == "sn-0123456789abcdef0" && aws_vpclattice_access_log_subscription.service["prices/cloudwatch"].resource_identifier == "svc-0123456789abcdef0" && aws_vpclattice_access_log_subscription.resource["orders/cloudwatch"].resource_identifier == "rcfg-0123456789abcdef0"
    error_message = "Each subscription must belong to its own part."
  }
}

run "logs_off_again" {
  command   = apply
  state_key = "logs"

  variables {
    service_network = {}
    services        = { prices = { listeners = { https = {} } } }
  }

  assert {
    condition     = length(module.log_group) + length(aws_vpclattice_access_log_subscription.service_network) + length(aws_vpclattice_access_log_subscription.service) + length(aws_vpclattice_access_log_subscription.resource) + length(output.log_group_names) == 0 && length(aws_vpclattice_service.this) == 1
    error_message = "Turning the logs off must remove the groups and the subscriptions."
  }
}

run "logs_every_destination" {
  command = plan

  variables {
    encryption = "aws_key"
    access_logs = {
      cloudwatch = { enabled = true }
      s3         = { bucket_arn = "arn:aws:s3:::shop-logs/lattice" }
      firehose   = { stream_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/logs" }
    }
    service_network = {}
    services        = { prices = { listeners = { https = {} } } }
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { orders = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"] } }
      }
    }
  }

  assert {
    condition     = toset(keys(aws_vpclattice_access_log_subscription.service_network)) == toset(["cloudwatch/service", "cloudwatch/resource", "s3/service", "s3/resource", "firehose/service", "firehose/resource"]) && toset(keys(aws_vpclattice_access_log_subscription.service)) == toset(["prices/cloudwatch", "prices/s3", "prices/firehose"]) && toset(keys(aws_vpclattice_access_log_subscription.resource)) == toset(["orders/cloudwatch", "orders/s3", "orders/firehose"])
    error_message = "Each part needs one subscription for each destination, and the network one for each type."
  }

  assert {
    condition     = aws_vpclattice_access_log_subscription.service_network["s3/resource"].service_network_log_type == "RESOURCE" && aws_vpclattice_access_log_subscription.service_network["s3/resource"].destination_arn == "arn:aws:s3:::shop-logs/lattice" && aws_vpclattice_access_log_subscription.service["prices/firehose"].destination_arn == "arn:aws:firehose:us-east-1:111122223333:deliverystream/logs" && aws_vpclattice_access_log_subscription.resource["orders/s3"].destination_arn == "arn:aws:s3:::shop-logs/lattice"
    error_message = "The type and the destination must reach the subscription."
  }
}

run "logs_of_one_part" {
  command = plan

  variables {
    encryption      = "aws_key"
    access_logs     = { parts = ["service_network"], types = ["SERVICE"], cloudwatch = { enabled = true, retention_in_days = 0 } }
    service_network = {}
    services        = { prices = { listeners = { https = {} } } }
  }

  assert {
    condition     = join(",", keys(module.log_group)) == "service_network" && join(",", keys(aws_vpclattice_access_log_subscription.service_network)) == "cloudwatch/service" && length(aws_vpclattice_access_log_subscription.service) == 0
    error_message = "Only the chosen part and type may be logged."
  }
}

run "logs_of_services_only" {
  command = plan

  variables {
    encryption      = "aws_key"
    access_logs     = { parts = ["services"], cloudwatch = { enabled = true } }
    service_network = {}
    services        = { prices = { listeners = { https = {} } } }
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { orders = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"] } }
      }
    }
  }

  assert {
    condition     = join(",", keys(module.log_group)) == "prices" && length(aws_vpclattice_access_log_subscription.service_network) == 0 && length(aws_vpclattice_access_log_subscription.resource) == 0
    error_message = "The network and the resources must write no logs."
  }
}

run "logs_without_key" {
  command = plan

  variables {
    service_network = {}
    access_logs     = { cloudwatch = { enabled = true } }
  }

  expect_failures = [var.kms_key_arn]
}

run "aws_key_with_key" {
  command = plan

  variables {
    service_network = {}
    encryption      = "aws_key"
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_alias" {
  command = plan

  variables {
    service_network = {}
    kms_key_arn     = "alias/logs"
  }

  expect_failures = [var.kms_key_arn]
}

run "encryption_off" {
  command = plan

  variables {
    service_network = {}
    encryption      = "off"
  }

  expect_failures = [var.encryption]
}

run "logs_retention_wrong" {
  command = plan

  variables {
    service_network = {}
    encryption      = "aws_key"
    access_logs     = { cloudwatch = { enabled = true, retention_in_days = 4 } }
  }

  expect_failures = [var.access_logs]
}

run "logs_bucket_wrong" {
  command = plan

  variables {
    service_network = {}
    access_logs     = { s3 = { bucket_arn = "shop-logs" } }
  }

  expect_failures = [var.access_logs]
}

run "logs_bucket_reserved_folder" {
  command = plan

  variables {
    service_network = {}
    access_logs     = { s3 = { bucket_arn = "arn:aws:s3:::shop-logs/AWSLogs/x" } }
  }

  expect_failures = [var.access_logs]
}

run "logs_stream_wrong" {
  command = plan

  variables {
    service_network = {}
    access_logs     = { firehose = { stream_arn = "arn:aws:kinesis:us-east-1:111122223333:stream/x" } }
  }

  expect_failures = [var.access_logs]
}

run "logs_type_wrong" {
  command = plan

  variables {
    service_network = {}
    access_logs     = { types = ["ALL"] }
  }

  expect_failures = [var.access_logs]
}

run "logs_type_empty" {
  command = plan

  variables {
    service_network = {}
    access_logs     = { types = [] }
  }

  expect_failures = [var.access_logs]
}

run "logs_part_wrong" {
  command = plan

  variables {
    service_network = {}
    access_logs     = { parts = ["network"] }
  }

  expect_failures = [var.access_logs]
}

run "logs_part_empty" {
  command = plan

  variables {
    service_network = {}
    access_logs     = { parts = [] }
  }

  expect_failures = [var.access_logs]
}

run "alarms_defaults" {
  command   = apply
  state_key = "alarms"

  variables {
    service_network = { vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = ["sg-0123456789abcdef0"] } } }
    services        = { prices = { target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }, listeners = { https = { forward = { api = 100 } } } } }
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { orders = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"] } }
      }
    }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["prices_server_errors", "prices_rate_limited", "data_gateway_port_allocation_errors"]) && local.alarms["prices_server_errors"].threshold == 5 && local.alarms["prices_rate_limited"].threshold == 1 && local.alarms["data_gateway_port_allocation_errors"].threshold == 1
    error_message = "Only the alarms with a default threshold may exist."
  }

  assert {
    condition     = local.alarms["prices_rate_limited"].metric_queries["all_zones"].expression == "SELECT SUM(HTTPCode_VpcLattice_429_Count) FROM \"AWS/VpcLattice\" WHERE Service = 'svc-0123456789abcdef0'" && local.alarms["data_gateway_port_allocation_errors"].dimensions["Resource Gateway Id"] == "rgw-0123456789abcdef0"
    error_message = "Each alarm must watch the thing of its label."
  }

  assert {
    condition     = local.alarms["prices_server_errors"].metric_queries["all_zones"].expression == "SELECT SUM(HTTPCode_5XX_Count) FROM \"AWS/VpcLattice\" WHERE Service = 'svc-0123456789abcdef0'" && local.alarms["prices_server_errors"].metric_queries["all_zones"].period == 300 && local.alarms["prices_server_errors"].namespace == null && length(local.alarms["prices_server_errors"].dimensions) == 0
    error_message = "The metrics of a service exist only for each zone, so the alarm must add up all zones."
  }
}

run "alarms_all" {
  command   = apply
  state_key = "alarms"

  variables {
    service_network = { vpcs = { orders = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = ["sg-0123456789abcdef0"] } } }
    services = {
      prices = {
        target_groups = {
          api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" }
          fn  = { type = "LAMBDA" }
        }
        listeners = { https = { forward = { api = 100 } } }
      }
      stock = { listeners = { https = {} } }
    }
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { orders = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"] } }
      }
    }
    alarms = {
      create   = true
      disabled = ["rate_limited", "stock_server_errors", "prices_api_target_tls_errors"]
      thresholds = {
        request_timeouts                    = 1
        latency                             = 500
        stock_latency                       = 900
        denied_requests                     = 10
        prices_request_count                = 1000
        target_connection_errors            = 2
        prices_api_target_connection_errors = 9
        target_connection_timeouts          = 2
        target_tls_errors                   = 2
        gateway_bytes_processed             = 1000
        resource_packets_dropped            = 5
        resource_active_flows               = 100
        orders_resource_active_flows        = 50
        vpc_packets_dropped                 = 100
        vpc_active_flows                    = 500
        orders_vpc_active_flows             = 60
        vpc_bytes_processed                 = 2000
      }
    }
  }

  assert {
    condition = toset(keys(output.alarm_arns)) == toset([
      "prices_server_errors", "prices_request_timeouts", "prices_latency", "prices_denied_requests", "prices_request_count",
      "stock_request_timeouts", "stock_latency", "stock_denied_requests",
      "prices_api_target_connection_errors", "prices_api_target_connection_timeouts",
      "data_gateway_port_allocation_errors", "data_gateway_bytes_processed",
      "orders_resource_packets_dropped", "orders_resource_active_flows",
      "orders_vpc_packets_dropped", "orders_vpc_active_flows", "orders_vpc_bytes_processed",
    ])
    error_message = "Every alarm with a threshold must exist, without the disabled ones and without groups of functions."
  }

  assert {
    condition     = local.alarms["prices_latency"].threshold == 500 && local.alarms["stock_latency"].threshold == 900 && local.alarms["prices_api_target_connection_errors"].threshold == 9 && local.alarms["orders_resource_active_flows"].threshold == 50 && local.alarms["orders_vpc_active_flows"].threshold == 60
    error_message = "A threshold with a label must win."
  }

  assert {
    condition     = local.alarms["prices_api_target_connection_errors"].metric_queries["all_zones"].expression == "SELECT SUM(ConnectionErrorCount) FROM \"AWS/VpcLattice\" WHERE TargetGroup = 'tg-0123456789abcdef0'" && local.alarms["orders_resource_active_flows"].dimensions["Resource Configuration Id"] == "rcfg-0123456789abcdef0" && local.alarms["orders_vpc_active_flows"].dimensions["Service Network VPC Association Id"] == "snva-0123456789abcdef0"
    error_message = "A VPC and a resource with the same label must each have their own alarm."
  }

  assert {
    condition     = local.alarms["prices_latency"].metric_queries["all_zones"].expression == "SELECT AVG(RequestTime) FROM \"AWS/VpcLattice\" WHERE Service = 'svc-0123456789abcdef0'" && local.alarms["prices_latency"].metric_queries["all_zones"].period == 300 && local.alarms["orders_resource_active_flows"].statistic == "Maximum" && local.alarms["prices_request_count"].metric_queries["all_zones"].period == 3600
    error_message = "The statistic and the period must fit the kind of alarm."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  variables {
    services = { prices = { listeners = { https = {} } } }
  }

  assert {
    condition     = length(output.alarm_arns) == 0 && length(aws_vpclattice_service.this) == 1
    error_message = "The alarms must go and the service must stay."
  }
}

run "alarms_topic_wrong" {
  command = plan

  variables {
    service_network = {}
    alarms          = { create = true, sns_topic_arn = "topic" }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold" {
  command = plan

  variables {
    service_network = {}
    alarms          = { create = true, thresholds = { cpu = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled" {
  command = plan

  variables {
    services = { prices = { listeners = { https = {} } } }
    alarms   = { create = true, disabled = ["stock_server_errors"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_zero" {
  command = plan

  variables {
    service_network = {}
    alarms          = { create = true, thresholds = { request_count = 0 } }
  }

  expect_failures = [var.alarms]
}

run "network_auth_own_account_by_default" {
  command   = plan
  state_key = "network_auth"

  variables {
    service_network = {
    }
  }

  assert {
    condition     = length(jsondecode(aws_vpclattice_auth_policy.service_network[0].policy).Statement) == 1 && jsonencode(jsondecode(aws_vpclattice_auth_policy.service_network[0].policy).Statement[0]) == jsonencode({ Sid = "AllowPrincipals", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::111122223333:root"] }, Action = "vpc-lattice-svcs:Invoke", Resource = "*" })
    error_message = "Without access, exactly this account may call."
  }
}

run "network_auth_organization" {
  command   = plan
  state_key = "network_auth"

  variables {
    service_network = {
      access = { organization_ids = ["o-secondorgid", "o-exampleorgid"] }
    }
  }

  assert {
    condition     = length(jsondecode(aws_vpclattice_auth_policy.service_network[0].policy).Statement) == 1 && jsonencode(jsondecode(aws_vpclattice_auth_policy.service_network[0].policy).Statement[0]) == jsonencode({ Sid = "AllowOrganizations", Effect = "Allow", Principal = "*", Action = "vpc-lattice-svcs:Invoke", Resource = "*", Condition = { StringEquals = { "aws:PrincipalOrgID" = ["o-exampleorgid", "o-secondorgid"] } } })
    error_message = "The organization must be the only one with access."
  }
}

run "network_auth_accounts_and_roles" {
  command   = plan
  state_key = "network_auth"

  variables {
    service_network = {
      access = { account_ids = ["444455556666"], principal_arns = ["arn:aws:iam::111122223333:role/app"] }
    }
  }

  assert {
    condition     = length(jsondecode(aws_vpclattice_auth_policy.service_network[0].policy).Statement) == 1 && jsonencode(jsondecode(aws_vpclattice_auth_policy.service_network[0].policy).Statement[0].Principal.AWS) == jsonencode(["arn:aws:iam::444455556666:root", "arn:aws:iam::111122223333:role/app"])
    error_message = "Only the written accounts and roles may have access, not the own account."
  }
}

run "network_auth_everything_together" {
  command   = plan
  state_key = "network_auth"

  variables {
    service_network = {
      access = { organization_ids = ["o-exampleorgid"], account_ids = ["444455556666"] }
    }
  }

  assert {
    condition     = length(jsondecode(aws_vpclattice_auth_policy.service_network[0].policy).Statement) == 2
    error_message = "The organization and the account need one statement each."
  }
}

run "network_auth_own_policy" {
  command   = plan
  state_key = "network_auth"

  variables {
    service_network = {
      auth_policy_json = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Deny", Principal = "*", Action = "*", Resource = "*" }] })
    }
  }

  assert {
    condition     = length(jsondecode(aws_vpclattice_auth_policy.service_network[0].policy).Statement) == 1 && jsondecode(aws_vpclattice_auth_policy.service_network[0].policy).Statement[0].Effect == "Deny"
    error_message = "The policy of the caller must replace the built one."
  }
}

run "network_auth_partition" {
  command   = plan
  state_key = "network_auth_cn"

  variables {
    service_network = {
    }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_vpclattice_auth_policy.service_network[0].policy).Statement[0].Principal.AWS) == jsonencode(["arn:aws-cn:iam::111122223333:root"])
    error_message = "The ARN must use the partition of the account."
  }
}

run "network_auth_policy_too_long" {
  command = plan

  variables {
    service_network = {
      auth_policy_json = jsonencode({ Statement = [for i in range(200) : { Sid = "Statement${i}", Effect = "Allow", Principal = "*", Action = "*", Resource = "*" }] })
    }
  }

  expect_failures = [aws_vpclattice_auth_policy.service_network[0]]
}

run "network_auth_type_unknown" {
  command = plan

  variables {
    service_network = {
      auth_type = "IAM"
    }
  }

  expect_failures = [var.service_network]
}

run "network_access_with_none" {
  command = plan

  variables {
    service_network = {
      auth_type = "NONE"
      access    = { account_ids = ["444455556666"] }
    }
  }

  expect_failures = [var.service_network]
}

run "network_access_organization_wrong" {
  command = plan

  variables {
    service_network = {
      access = { organization_ids = ["444455556666"] }
    }
  }

  expect_failures = [var.service_network]
}

run "network_access_account_wrong" {
  command = plan

  variables {
    service_network = {
      access = { account_ids = ["4444"] }
    }
  }

  expect_failures = [var.service_network]
}

run "network_access_principal_wildcard" {
  command = plan

  variables {
    service_network = {
      access = { principal_arns = ["arn:aws:iam::111122223333:role/*"] }
    }
  }

  expect_failures = [var.service_network]
}

run "network_own_policy_not_json" {
  command = plan

  variables {
    service_network = {
      auth_policy_json = "allow"
    }
  }

  expect_failures = [var.service_network]
}

run "network_own_policy_with_access" {
  command = plan

  variables {
    service_network = {
      access           = { account_ids = ["444455556666"] }
      auth_policy_json = jsonencode({ Statement = [] })
    }
  }

  expect_failures = [var.service_network]
}

run "network_own_policy_with_none" {
  command = plan

  variables {
    service_network = {
      auth_type        = "NONE"
      auth_policy_json = jsonencode({ Statement = [] })
    }
  }

  expect_failures = [var.service_network]
}

run "network_auth_none" {
  command = plan

  variables {
    service_network = {
      auth_type = "NONE"
    }
  }

  assert {
    condition     = aws_vpclattice_service_network.this[0].auth_type == "NONE" && length(aws_vpclattice_auth_policy.service_network[0].policy) > 0
    error_message = "NONE must turn the check off and keep the sleeping policy."
  }
}

run "network_vpc_association_defaults" {
  command = plan

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = ["sg-0123456789abcdef0"] } }
    }
  }

  assert {
    condition     = aws_vpclattice_service_network_vpc_association.this["app"].vpc_identifier == "vpc-0123456789abcdef0" && aws_vpclattice_service_network_vpc_association.this["app"].security_group_ids == tolist(["sg-0123456789abcdef0"]) && aws_vpclattice_service_network_vpc_association.this["app"].tags["Name"] == "shop-dev-lattice-app"
    error_message = "The VPC, its security groups and the Name tag must follow the inputs."
  }

  assert {
    condition     = aws_vpclattice_service_network_vpc_association.this["app"].private_dns_enabled && aws_vpclattice_service_network_vpc_association.this["app"].dns_options[0].private_dns_preference == "VERIFIED_DOMAINS_ONLY"
    error_message = "Private DNS must be on, for verified domains only."
  }
}

run "network_vpc_association_dns_off" {
  command = plan

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = [], private_dns = { enabled = false } } }
    }
  }

  assert {
    condition     = !aws_vpclattice_service_network_vpc_association.this["app"].private_dns_enabled && length(aws_vpclattice_service_network_vpc_association.this["app"].dns_options) == 0
    error_message = "Without private DNS no options may be sent."
  }
}

run "network_vpc_association_domains" {
  command = plan

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = [], private_dns = { preference = "SPECIFIED_DOMAINS_ONLY", domains = ["*.example.com", "db.example.org"] } } }
    }
  }

  assert {
    condition     = aws_vpclattice_service_network_vpc_association.this["app"].dns_options[0].private_dns_preference == "SPECIFIED_DOMAINS_ONLY" && aws_vpclattice_service_network_vpc_association.this["app"].dns_options[0].private_dns_specified_domains == toset(["*.example.com", "db.example.org"])
    error_message = "The domains must reach the association."
  }
}

run "network_vpc_label_wrong" {
  command = plan

  variables {
    service_network = {
      vpcs = { "App 1" = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = [] } }
    }
  }

  expect_failures = [var.service_network]
}

run "network_vpc_id_wrong" {
  command = plan

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "app", security_group_ids = [] } }
    }
  }

  expect_failures = [var.service_network]
}

run "network_vpc_groups_null" {
  command = plan

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = null } }
    }
  }

  expect_failures = [var.service_network]
}

run "network_vpc_groups_too_many" {
  command = plan

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = [for i in range(6) : "sg-0${i}"] } }
    }
  }

  expect_failures = [var.service_network]
}

run "network_vpc_group_wrong" {
  command = plan

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = ["web"] } }
    }
  }

  expect_failures = [var.service_network]
}

run "network_vpc_dns_preference_wrong" {
  command = plan

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = [], private_dns = { preference = "ALL" } } }
    }
  }

  expect_failures = [var.service_network]
}

run "network_vpc_dns_domains_missing" {
  command = plan

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = [], private_dns = { preference = "SPECIFIED_DOMAINS_ONLY" } } }
    }
  }

  expect_failures = [var.service_network]
}

run "network_vpc_dns_domains_not_allowed" {
  command = plan

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = [], private_dns = { domains = ["*.example.com"] } } }
    }
  }

  expect_failures = [var.service_network]
}

run "network_vpc_dns_domain_wrong" {
  command = plan

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = [], private_dns = { preference = "SPECIFIED_DOMAINS_ONLY", domains = ["example .com"] } } }
    }
  }

  expect_failures = [var.service_network]
}

run "network_vpc_dns_off_with_preference" {
  command = plan

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = [], private_dns = { enabled = false, preference = "ALL_DOMAINS" } } }
    }
  }

  expect_failures = [var.service_network]
}

run "network_vpc_twice" {
  command = plan

  variables {
    service_network = {
      vpcs = { a = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = [] }, b = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = [] } }
    }
  }

  expect_failures = [var.service_network]
}

run "network_associations_on" {
  command   = apply
  state_key = "network_associations"

  variables {
    service_network = {
      vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = ["sg-0123456789abcdef0"] } }
      other_services = {
        own   = "svc-0123456789abcdef0"
        other = "arn:aws:vpc-lattice:us-east-1:444455556666:service/svc-0123456789abcdef1"
      }
      other_resources = {
        orders  = { id = "rcfg-0123456789abcdef0" }
        reports = { id = "arn:aws:vpc-lattice:us-east-1:444455556666:resourceconfiguration/rcfg-0123456789abcdef1", private_dns_enabled = false }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_service_network_service_association.other_service["own"].service_identifier == "svc-0123456789abcdef0" && startswith(aws_vpclattice_service_network_service_association.other_service["other"].service_identifier, "arn:aws:vpc-lattice:us-east-1:444455556666:") && aws_vpclattice_service_network_service_association.other_service["own"].service_network_identifier == "sn-0123456789abcdef0"
    error_message = "Own and shared services must join this network."
  }

  assert {
    condition     = aws_vpclattice_service_network_resource_association.other_resource["orders"].resource_configuration_identifier == "rcfg-0123456789abcdef0" && !aws_vpclattice_service_network_resource_association.other_resource["reports"].private_dns_enabled
    error_message = "Resources must join with their private DNS choice."
  }

  assert {
    condition     = output.service_dns_names["own"] == "prices.example.vpc-lattice-svcs.us-east-1.on.aws" && output.resource_dns_names["orders"] == "orders.example.vpc-lattice-rsc.us-east-1.on.aws"
    error_message = "The DNS names must be outputs by label."
  }

  assert {
    condition     = output.service_network_id == "sn-0123456789abcdef0" && endswith(output.service_network_arn, ":servicenetwork/sn-0123456789abcdef0")
    error_message = "The ID and the ARN must be outputs."
  }
}

run "network_associations_off" {
  command   = apply
  state_key = "network_associations"

  variables {
    service_network = {
    }
  }

  assert {
    condition     = length(aws_vpclattice_service_network_vpc_association.this) + length(aws_vpclattice_service_network_service_association.other_service) + length(aws_vpclattice_service_network_resource_association.other_resource) == 0 && output.service_network_id == "sn-0123456789abcdef0"
    error_message = "The associations must go and the network must stay."
  }
}

run "network_service_label_wrong" {
  command = plan

  variables {
    service_network = {
      other_services = { "A B" = "svc-0123456789abcdef0" }
    }
  }

  expect_failures = [var.service_network]
}

run "network_service_id_wrong" {
  command = plan

  variables {
    service_network = {
      other_services = { own = "sn-0123456789abcdef0" }
    }
  }

  expect_failures = [var.service_network]
}

run "network_resource_label_wrong" {
  command = plan

  variables {
    service_network = {
      other_resources = { "A B" = { id = "rcfg-0123456789abcdef0" } }
    }
  }

  expect_failures = [var.service_network]
}

run "network_resource_id_wrong" {
  command = plan

  variables {
    service_network = {
      other_resources = { own = { id = "rgw-0123456789abcdef0" } }
    }
  }

  expect_failures = [var.service_network]
}

run "service_auth_own_account_by_default" {
  command   = apply
  state_key = "service_auth"

  variables {
    services = {
      prices = {
        listeners = { https = {} }
      }
    }
  }

  assert {
    condition     = length(jsondecode(aws_vpclattice_auth_policy.service["prices"].policy).Statement) == 1 && jsonencode(jsondecode(aws_vpclattice_auth_policy.service["prices"].policy).Statement[0]) == jsonencode({ Sid = "AllowPrincipals", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::111122223333:root"] }, Action = "vpc-lattice-svcs:Invoke", Resource = "arn:aws:vpc-lattice:us-east-1:111122223333:service/svc-0123456789abcdef0/*" })
    error_message = "Without access, exactly this account may call."
  }
}

run "service_auth_organization" {
  command   = apply
  state_key = "service_auth"

  variables {
    services = {
      prices = {
        access    = { organization_ids = ["o-secondorgid", "o-exampleorgid"] }
        listeners = { https = {} }
      }
    }
  }

  assert {
    condition     = length(jsondecode(aws_vpclattice_auth_policy.service["prices"].policy).Statement) == 1 && jsonencode(jsondecode(aws_vpclattice_auth_policy.service["prices"].policy).Statement[0]) == jsonencode({ Sid = "AllowOrganizations", Effect = "Allow", Principal = "*", Action = "vpc-lattice-svcs:Invoke", Resource = "arn:aws:vpc-lattice:us-east-1:111122223333:service/svc-0123456789abcdef0/*", Condition = { StringEquals = { "aws:PrincipalOrgID" = ["o-exampleorgid", "o-secondorgid"] } } })
    error_message = "The organization must be the only one with access."
  }
}

run "service_auth_accounts_and_roles" {
  command   = apply
  state_key = "service_auth"

  variables {
    services = {
      prices = {
        access    = { account_ids = ["444455556666"], principal_arns = ["arn:aws:iam::111122223333:role/app"] }
        listeners = { https = {} }
      }
    }
  }

  assert {
    condition     = length(jsondecode(aws_vpclattice_auth_policy.service["prices"].policy).Statement) == 1 && jsonencode(jsondecode(aws_vpclattice_auth_policy.service["prices"].policy).Statement[0].Principal.AWS) == jsonencode(["arn:aws:iam::444455556666:root", "arn:aws:iam::111122223333:role/app"])
    error_message = "Only the written accounts and roles may have access, not the own account."
  }
}

run "service_auth_everything_together" {
  command   = apply
  state_key = "service_auth"

  variables {
    services = {
      prices = {
        access    = { organization_ids = ["o-exampleorgid"], account_ids = ["444455556666"] }
        listeners = { https = {} }
      }
    }
  }

  assert {
    condition     = length(jsondecode(aws_vpclattice_auth_policy.service["prices"].policy).Statement) == 2
    error_message = "The organization and the account need one statement each."
  }
}

run "service_auth_own_policy" {
  command   = apply
  state_key = "service_auth"

  variables {
    services = {
      prices = {
        auth_policy_json = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Deny", Principal = "*", Action = "*", Resource = "*" }] })
        listeners        = { https = {} }
      }
    }
  }

  assert {
    condition     = length(jsondecode(aws_vpclattice_auth_policy.service["prices"].policy).Statement) == 1 && jsondecode(aws_vpclattice_auth_policy.service["prices"].policy).Statement[0].Effect == "Deny"
    error_message = "The policy of the caller must replace the built one."
  }
}

run "service_auth_partition" {
  command   = apply
  state_key = "service_auth_cn"

  variables {
    services = {
      prices = {
        listeners = { https = {} }
      }
    }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_vpclattice_auth_policy.service["prices"].policy).Statement[0].Principal.AWS) == jsonencode(["arn:aws-cn:iam::111122223333:root"])
    error_message = "The ARN must use the partition of the account."
  }
}

run "service_auth_policy_too_long" {
  command = plan

  variables {
    services = {
      prices = {
        auth_policy_json = jsonencode({ Statement = [for i in range(200) : { Sid = "Statement${i}", Effect = "Allow", Principal = "*", Action = "*", Resource = "*" }] })
        listeners        = { https = {} }
      }
    }
  }

  expect_failures = [aws_vpclattice_auth_policy.service["prices"]]
}

run "service_auth_type_unknown" {
  command = plan

  variables {
    services = {
      prices = {
        auth_type = "IAM"
        listeners = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_access_with_none" {
  command = plan

  variables {
    services = {
      prices = {
        auth_type = "NONE"
        access    = { account_ids = ["444455556666"] }
        listeners = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_access_organization_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        access    = { organization_ids = ["444455556666"] }
        listeners = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_access_account_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        access    = { account_ids = ["4444"] }
        listeners = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_access_principal_wildcard" {
  command = plan

  variables {
    services = {
      prices = {
        access    = { principal_arns = ["arn:aws:iam::111122223333:role/*"] }
        listeners = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_own_policy_not_json" {
  command = plan

  variables {
    services = {
      prices = {
        auth_policy_json = "allow"
        listeners        = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_own_policy_with_access" {
  command = plan

  variables {
    services = {
      prices = {
        access           = { account_ids = ["444455556666"] }
        auth_policy_json = jsonencode({ Statement = [] })
        listeners        = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_own_policy_with_none" {
  command = plan

  variables {
    services = {
      prices = {
        auth_type        = "NONE"
        auth_policy_json = jsonencode({ Statement = [] })
        listeners        = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_auth_none" {
  command = plan

  variables {
    services = {
      prices = {
        auth_type = "NONE"
        listeners = { https = {} }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_service.this["prices"].auth_type == "NONE"
    error_message = "NONE must turn the check off."
  }
}

run "service_idle_timeout_highest" {
  command = plan

  variables {
    services = {
      prices = {
        idle_timeout_seconds = 600
        listeners            = { https = {} }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_service.this["prices"].idle_timeout_seconds == 600
    error_message = "600 must be accepted."
  }
}

run "service_idle_timeout_too_low" {
  command = plan

  variables {
    services = {
      prices = {
        idle_timeout_seconds = 59
        listeners            = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_idle_timeout_too_high" {
  command = plan

  variables {
    services = {
      prices = {
        idle_timeout_seconds = 601
        listeners            = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_custom_domain_on" {
  command   = apply
  state_key = "service_domain"

  variables {
    services = {
      prices = {
        custom_domain = { name = "prices.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", route53 = { zone_id = "Z0123456789ABCDEFGHIJ" } }
        listeners     = { https = {} }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_service.this["prices"].custom_domain_name == "prices.example.com" && aws_vpclattice_service.this["prices"].certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    error_message = "The name and the certificate must reach the service."
  }

  assert {
    condition     = toset(keys(aws_route53_record.service)) == toset(["prices/A", "prices/AAAA"]) && aws_route53_record.service["prices/A"].name == "prices.example.com" && aws_route53_record.service["prices/A"].alias[0].name == "prices.example.vpc-lattice-svcs.us-east-1.on.aws"
    error_message = "The records must point to the name of AWS."
  }
}

run "service_custom_domain_own_records" {
  command   = apply
  state_key = "service_domain"

  variables {
    services = {
      prices = {
        custom_domain = { name = "prices.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
        listeners     = { https = {} }
      }
    }
  }

  assert {
    condition     = length(aws_route53_record.service) == 0
    error_message = "Without route53 the module makes no record."
  }
}

run "service_custom_domain_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        custom_domain = { name = "Prices", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_custom_domain_certificate_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        custom_domain = { name = "prices.example.com", certificate_arn = "cert" }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_custom_domain_zone_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        custom_domain = { name = "prices.example.com", certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", route53 = { zone_id = "example.com" } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_custom_domain_without_certificate" {
  command = plan

  variables {
    services = {
      prices = {
        custom_domain = { name = "prices.example.com" }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_group_ip" {
  command   = apply
  state_key = "service_ip"

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", targets = { a = { id = "10.0.0.10", port = 8443 }, b = { id = "10.0.0.11" } } } }
        listeners     = { https = { forward = { api = 100 } } }
      }
    }
  }

  assert {
    condition     = startswith(aws_vpclattice_target_group.this["prices/api"].name, "shop-dev-lattice-prices-api-") && aws_vpclattice_target_group.this["prices/api"].config[0].protocol == "HTTPS" && aws_vpclattice_target_group.this["prices/api"].config[0].port == 443 && aws_vpclattice_target_group.this["prices/api"].config[0].protocol_version == "HTTP1" && aws_vpclattice_target_group.this["prices/api"].config[0].ip_address_type == "IPV4"
    error_message = "The defaults must be HTTPS, 443, HTTP1 and IPV4."
  }

  assert {
    condition     = aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].enabled && aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].protocol == "HTTPS" && aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].path == "/" && aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].matcher[0].value == "200"
    error_message = "The health check must be on, with the protocol of the target."
  }

  assert {
    condition     = aws_vpclattice_target_group_attachment.this["prices/api/a"].target[0].id == "10.0.0.10" && aws_vpclattice_target_group_attachment.this["prices/api/a"].target[0].port == 8443 && length(aws_vpclattice_target_group_attachment.this) == 2
    error_message = "Each target must be registered."
  }

  assert {
    condition     = aws_vpclattice_listener.this["prices/https"].default_action[0].forward[0].target_groups[0].target_group_identifier == "tg-0123456789abcdef0" && aws_vpclattice_listener.this["prices/https"].default_action[0].forward[0].target_groups[0].weight == 100 && length(aws_vpclattice_listener.this["prices/https"].default_action[0].fixed_response) == 0
    error_message = "The listener must forward to the group."
  }

  assert {
    condition     = output.target_group_arns["prices/api"] == "arn:aws:vpc-lattice:us-east-1:111122223333:targetgroup/tg-0123456789abcdef0"
    error_message = "The ARN of the group must be an output."
  }
}

run "service_target_group_change_gets_new_name" {
  command   = apply
  state_key = "service_ip"

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", port = 9443 } }
        listeners     = { https = { forward = { api = 100 } } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_target_group.this["prices/api"].name == "shop-dev-lattice-prices-api-${substr(md5(jsonencode(["shop-dev-lattice", "prices/api", "IP", "vpc-0123456789abcdef0", 9443, "HTTPS", "HTTP1", "IPV4", null])), 0, 6)}"
    error_message = "The name must follow the fixed settings, so that a new group can exist next to the old one."
  }
}

run "service_target_group_http" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", protocol = "HTTP" } }
        listeners     = { https = { forward = { api = 100 } } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_target_group.this["prices/api"].config[0].port == 80 && aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].protocol == "HTTP"
    error_message = "HTTP must use port 80 and check with HTTP."
  }
}

run "service_target_group_http2_check_off" {
  command   = apply
  state_key = "service_http2"

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "INSTANCE", vpc_id = "vpc-0123456789abcdef0", protocol_version = "HTTP2", targets = { a = { id = "i-0123456789abcdef0" } } } }
        listeners     = { https = { forward = { api = 100 } } }
      }
    }
  }

  assert {
    condition     = !aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].enabled && local.target_groups["prices/api"].ip_address_type == null
    error_message = "HTTP2 has no health check until you ask for it."
  }
}

run "service_target_group_health_check" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", health_check = { enabled = true, path = "/health", port = 9000, protocol = "HTTP", protocol_version = "HTTP2", success_codes = "200-299", interval_seconds = 5, timeout_seconds = 1, healthy_threshold = 2, unhealthy_threshold = 10 } } }
        listeners     = { https = { forward = { api = 100 } } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].path == "/health" && aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].port == 9000 && aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].protocol == "HTTP" && aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].protocol_version == "HTTP2" && aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].matcher[0].value == "200-299"
    error_message = "The request of the health check must follow the inputs."
  }

  assert {
    condition     = aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].health_check_interval_seconds == 5 && aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].health_check_timeout_seconds == 1 && aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].healthy_threshold_count == 2 && aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].unhealthy_threshold_count == 10
    error_message = "The numbers of the health check must follow the inputs."
  }
}

run "service_target_group_lambda_alias" {
  command   = apply
  state_key = "service_lambda"

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "LAMBDA", targets = { live = { id = "arn:aws:lambda:us-east-1:111122223333:function:prices:live" } } } }
        listeners     = { https = { forward = { api = 100 } } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_target_group.this["prices/api"].config[0].lambda_event_structure_version == "V2" && aws_vpclattice_target_group.this["prices/api"].config[0].vpc_identifier == null && length(aws_vpclattice_target_group.this["prices/api"].config[0].health_check) == 0
    error_message = "A function group has the new event format, no VPC and no health check."
  }

  assert {
    condition     = aws_lambda_permission.this["prices/api/live"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:prices" && aws_lambda_permission.this["prices/api/live"].qualifier == "live" && aws_lambda_permission.this["prices/api/live"].principal == "vpc-lattice.amazonaws.com" && aws_lambda_permission.this["prices/api/live"].source_arn == "arn:aws:vpc-lattice:us-east-1:111122223333:targetgroup/tg-0123456789abcdef0"
    error_message = "Only this target group may call the alias."
  }
}

run "service_target_group_lambda_without_alias" {
  command   = apply
  state_key = "service_lambda_plain"

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "LAMBDA", lambda_event_version = "V1", targets = { live = { id = "arn:aws:lambda:us-east-1:111122223333:function:prices" } } } }
        listeners     = { https = { forward = { api = 100 } } }
      }
    }
  }

  assert {
    condition     = aws_lambda_permission.this["prices/api/live"].qualifier == null && aws_vpclattice_target_group.this["prices/api"].config[0].lambda_event_structure_version == "V1"
    error_message = "A function ARN without alias must work."
  }
}

run "service_target_group_alb" {
  command   = apply
  state_key = "service_alb"

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "ALB", vpc_id = "vpc-0123456789abcdef0", targets = { alb = { id = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/site/0123456789abcdef" } } } }
        listeners     = { https = { forward = { api = 100 } } }
      }
    }
  }

  assert {
    condition     = length(aws_vpclattice_target_group.this["prices/api"].config[0].health_check) == 0 && length(aws_lambda_permission.this) == 0 && length(aws_vpclattice_target_group_attachment.this) == 1
    error_message = "A load balancer has no health check and needs no permission."
  }
}

run "service_target_group_label_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { "A B" = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_group_type_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "ECS", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_group_vpc_missing" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP" } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_group_lambda_vpc" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "LAMBDA", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_group_lambda_port" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "LAMBDA", port = 443 } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_group_protocol_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", protocol = "UDP" } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_group_port_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", port = 70000 } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_group_version_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", protocol_version = "HTTP3" } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_group_alb_grpc" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "ALB", vpc_id = "vpc-0123456789abcdef0", protocol_version = "GRPC" } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_group_address_type_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "INSTANCE", vpc_id = "vpc-0123456789abcdef0", ip_address_type = "IPV4" } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_group_event_version_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", lambda_event_version = "V2" } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_label_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", targets = { "A B" = { id = "10.0.0.1" } } } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_two_functions" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "LAMBDA", targets = { a = { id = "arn:aws:lambda:us-east-1:111122223333:function:prices" }, b = { id = "arn:aws:lambda:us-east-1:111122223333:function:prices2" } } } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_id_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", targets = { a = { id = "i-0123456789abcdef0" } } } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_target_port_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", targets = { a = { id = "10.0.0.1", port = 0 } } } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_health_check_lambda" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "LAMBDA", health_check = {} } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_health_check_codes_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", health_check = { success_codes = "ok" } } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_health_check_path_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", health_check = { path = "health" } } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_health_check_interval_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", health_check = { interval_seconds = 4 } } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_health_check_threshold_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", health_check = { unhealthy_threshold = 11 } } }
        listeners     = { https = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_listener_http" {
  command = plan

  variables {
    services = {
      prices = {
        listeners = { https = { protocol = "HTTP" } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_listener.this["prices/https"].protocol == "HTTP" && aws_vpclattice_listener.this["prices/https"].port == 80
    error_message = "Plain HTTP must be possible when the caller writes it."
  }
}

run "service_listener_fixed_500" {
  command = plan

  variables {
    services = {
      prices = {
        listeners = { https = { fixed_response = 500 } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_listener.this["prices/https"].default_action[0].fixed_response[0].status_code == 500
    error_message = "The status must reach the listener."
  }
}

run "service_listener_tls_passthrough" {
  command   = apply
  state_key = "service_tls"

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", protocol = "TCP" } }
        listeners     = { https = { protocol = "TLS_PASSTHROUGH", forward = { api = 100 } } }
        auth_type     = "NONE"
        custom_domain = { name = "prices.example.com" }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_listener.this["prices/https"].protocol == "TLS_PASSTHROUGH" && aws_vpclattice_target_group.this["prices/api"].config[0].protocol == "TCP" && !aws_vpclattice_target_group.this["prices/api"].config[0].health_check[0].enabled && local.target_groups["prices/api"].protocol_version == null
    error_message = "TLS must go through to a TCP group without health check."
  }
}

run "service_listener_name_short" {
  command = plan

  variables {
    services = {
      prices = {
        listeners = { ab = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_listener_name_reserved" {
  command = plan

  variables {
    services = {
      prices = {
        listeners = { listener-one = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_listener_protocol_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        listeners = { https = { protocol = "TCP" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_listener_port_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        listeners = { https = { port = 0 } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_listener_same_port" {
  command = plan

  variables {
    services = {
      prices = {
        listeners = { one = {}, two = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_listener_group_unknown" {
  command = plan

  variables {
    services = {
      prices = {
        listeners = { https = { forward = { api = 100 } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_listener_weight_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 1000 } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_listener_fixed_403" {
  command = plan

  variables {
    services = {
      prices = {
        listeners = { https = { fixed_response = 403 } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_listener_forward_and_fixed" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, fixed_response = 404 } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_tls_without_domain" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", protocol = "TCP" } }
        listeners     = { https = { protocol = "TLS_PASSTHROUGH", forward = { api = 100 } } }
        auth_type     = "NONE"
      }
    }
  }

  expect_failures = [var.services]
}

run "service_tls_with_signature" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", protocol = "TCP" } }
        listeners     = { https = { protocol = "TLS_PASSTHROUGH", forward = { api = 100 } } }
        custom_domain = { name = "prices.example.com" }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_tls_with_https_group" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { protocol = "TLS_PASSTHROUGH", forward = { api = 100 } } }
        auth_type     = "NONE"
        custom_domain = { name = "prices.example.com" }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_tcp_group_behind_https" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", protocol = "TCP" } }
        listeners     = { https = { forward = { api = 100 } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_grpc_behind_http" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0", protocol_version = "GRPC" } }
        listeners     = { https = { protocol = "HTTP", forward = { api = 100 } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_name_short" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { v2 = { priority = 1, method = "GET", fixed_response = 404 } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_priority_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 101, method = "GET", fixed_response = 404 } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_priority_twice" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { one = { priority = 1, method = "GET", fixed_response = 404 }, two = { priority = 1, method = "PUT", fixed_response = 404 } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_without_match" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 1, fixed_response = 404 } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_two_paths" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 1, path_prefix = "/a", path_exact = "/b", fixed_response = 404 } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_path_wildcard" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 1, path_prefix = "/a/*", fixed_response = 404 } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_method_lowercase" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 1, method = "get", fixed_response = 404 } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_header_two_matches" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 1, headers = { x = { exact = "a", prefix = "b" } }, fixed_response = 404 } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_headers_too_many" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 1, headers = { for i in range(6) : "x${i}" => { exact = "a" } }, fixed_response = 404 } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_group_unknown" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 1, method = "GET", forward = { other = 1 } } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_without_action" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 1, method = "GET" } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_two_actions" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 1, method = "GET", forward = { api = 1 }, fixed_response = 404 } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rule_fixed_403" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 1, method = "GET", fixed_response = 403 } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_rules_on" {
  command   = apply
  state_key = "service_rules"

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 5, path_prefix = "/v2", path_case_sensitive = false, method = "GET", headers = { x-client = { exact = "app", case_sensitive = true } }, forward = { api = 7 } } } } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_listener_rule.this["prices/https/first"].name == "first" && aws_vpclattice_listener_rule.this["prices/https/first"].priority == 5 && aws_vpclattice_listener_rule.this["prices/https/first"].listener_identifier == "listener-0123456789abcdef0"
    error_message = "The rule must belong to its listener."
  }

  assert {
    condition     = aws_vpclattice_listener_rule.this["prices/https/first"].match[0].http_match[0].method == "GET" && aws_vpclattice_listener_rule.this["prices/https/first"].match[0].http_match[0].path_match[0].match[0].prefix == "/v2" && !aws_vpclattice_listener_rule.this["prices/https/first"].match[0].http_match[0].path_match[0].case_sensitive
    error_message = "The path and the method must reach the rule."
  }

  assert {
    condition     = aws_vpclattice_listener_rule.this["prices/https/first"].match[0].http_match[0].header_matches[0].name == "x-client" && aws_vpclattice_listener_rule.this["prices/https/first"].match[0].http_match[0].header_matches[0].match[0].exact == "app" && aws_vpclattice_listener_rule.this["prices/https/first"].match[0].http_match[0].header_matches[0].case_sensitive
    error_message = "The header must reach the rule."
  }

  assert {
    condition     = aws_vpclattice_listener_rule.this["prices/https/first"].action[0].forward[0].target_groups[0].weight == 7
    error_message = "The weight must reach the rule."
  }
}

run "service_rules_fixed" {
  command = plan

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 }, rules = { first = { priority = 5, path_exact = "/internal", fixed_response = 404 } } } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_listener_rule.this["prices/https/first"].action[0].fixed_response[0].status_code == 404 && aws_vpclattice_listener_rule.this["prices/https/first"].match[0].http_match[0].path_match[0].match[0].exact == "/internal" && aws_vpclattice_listener_rule.this["prices/https/first"].match[0].http_match[0].path_match[0].case_sensitive
    error_message = "A rule can answer by itself."
  }
}

run "service_rules_off" {
  command   = apply
  state_key = "service_rules"

  variables {
    services = {
      prices = {
        target_groups = { api = { type = "IP", vpc_id = "vpc-0123456789abcdef0" } }
        listeners     = { https = { forward = { api = 100 } } }
      }
    }
  }

  assert {
    condition     = length(aws_vpclattice_listener_rule.this) == 0 && length(aws_vpclattice_listener.this) == 1
    error_message = "The rule must go and the listener must stay."
  }
}

run "service_networks_on" {
  command = plan

  variables {
    services = {
      prices = {
        listeners              = { https = {} }
        other_service_networks = { own = "sn-0123456789abcdef0", platform = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef1" }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_service_network_service_association.other_network["prices/platform"].service_network_identifier == "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef1" && length(aws_vpclattice_service_network_service_association.other_network) == 2
    error_message = "The service must join own and shared networks."
  }
}

run "service_network_label_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        listeners              = { https = {} }
        other_service_networks = { "A B" = "sn-0123456789abcdef0" }
      }
    }
  }

  expect_failures = [var.services]
}

run "service_network_id_wrong" {
  command = plan

  variables {
    services = {
      prices = {
        listeners              = { https = {} }
        other_service_networks = { own = "svc-0123456789abcdef0" }
      }
    }
  }

  expect_failures = [var.services]
}

run "resource_gateway_ipv6" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        ip_address_type    = "IPV6"
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_gateway.this["data"].ip_address_type == "IPV6"
    error_message = "IPv6 must be possible."
  }
}

run "resource_gateway_in_vpc_dns" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id                 = "vpc-0123456789abcdef0"
        subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids     = ["sg-0123456789abcdef0"]
        ip_address_type        = "DUALSTACK"
        ipv4_addresses_per_eni = 62
        dns_resolution         = "IN_VPC"
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_gateway.this["data"].resource_config_dns_resolution == "IN_VPC" && aws_vpclattice_resource_gateway.this["data"].ipv4_addresses_per_eni == 62 && aws_vpclattice_resource_gateway.this["data"].ip_address_type == "DUALSTACK"
    error_message = "The settings of the gateway must follow the inputs."
  }
}

run "resource_gateway_vpc_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "main"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_gateway_one_subnet" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_gateway_subnet_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["a", "b"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_gateway_no_group" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = []
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_gateway_group_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["web"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_gateway_groups_too_many" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = [for i in range(6) : "sg-0${i}"]
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_gateway_address_type_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        ip_address_type    = "IPV5"
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_gateway_addresses_too_many" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id                 = "vpc-0123456789abcdef0"
        subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids     = ["sg-0123456789abcdef0"]
        ipv4_addresses_per_eni = 63
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_gateway_addresses_zero" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id                 = "vpc-0123456789abcdef0"
        subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids     = ["sg-0123456789abcdef0"]
        ipv4_addresses_per_eni = 0
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_gateway_dns_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        dns_resolution     = "VPC"
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_gateway_ipv6_in_vpc_dns" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        ip_address_type    = "IPV6"
        dns_resolution     = "IN_VPC"
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_rds" {
  command   = apply
  state_key = "resource_resources"

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { rds = { arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders" } } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["db"].name == "shop-dev-lattice-db" && aws_vpclattice_resource_configuration.this["db"].type == "ARN" && aws_vpclattice_resource_configuration.this["db"].resource_configuration_definition[0].arn_resource[0].arn == "arn:aws:rds:us-east-1:111122223333:cluster:orders" && aws_vpclattice_resource_configuration.this["db"].resource_gateway_identifier == "rgw-0123456789abcdef0"
    error_message = "A database must be shared by its ARN, through this gateway."
  }

  assert {
    condition     = !aws_vpclattice_resource_configuration.this["db"].allow_association_to_shareable_service_network
    error_message = "Networks that are marked as shareable must stay out by default."
  }

  assert {
    condition     = output.resource_ids["db"] == "rcfg-0123456789abcdef0" && endswith(output.resource_arns["db"], ":resourceconfiguration/rcfg-0123456789abcdef0")
    error_message = "The ID and the ARN must be outputs by label."
  }

  assert {
    condition     = output.resource_gateway_ids["data"] == "rgw-0123456789abcdef0" && endswith(output.resource_gateway_arns["data"], ":resourcegateway/rgw-0123456789abcdef0")
    error_message = "The gateway must be an output."
  }
}

run "resource_resources_off" {
  command   = apply
  state_key = "resource_resources"

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  assert {
    condition     = length(aws_vpclattice_resource_configuration.this) == 0 && output.resource_gateway_ids["data"] == "rgw-0123456789abcdef0"
    error_message = "The resource must go and the gateway must stay."
  }
}

run "resource_dns" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { dns = { domain_name = "db.example.com" }, port_ranges = ["5432", "8000-8010"], allow_shareable_service_networks = true } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["db"].type == "SINGLE" && aws_vpclattice_resource_configuration.this["db"].protocol == "TCP" && aws_vpclattice_resource_configuration.this["db"].port_ranges == toset(["5432", "8000-8010"]) && aws_vpclattice_resource_configuration.this["db"].resource_configuration_definition[0].dns_resource[0].domain_name == "db.example.com" && aws_vpclattice_resource_configuration.this["db"].resource_configuration_definition[0].dns_resource[0].ip_address_type == "IPV4" && aws_vpclattice_resource_configuration.this["db"].allow_association_to_shareable_service_network
    error_message = "A host name must be shared with its ports."
  }
}

run "resource_ip" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"] } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["db"].type == "SINGLE" && aws_vpclattice_resource_configuration.this["db"].resource_configuration_definition[0].ip_resource[0].ip_address == "10.0.0.10"
    error_message = "An address must be shared."
  }
}

run "resource_ipv6" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "2001:db8::10" }, port_ranges = ["5432"] } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["db"].resource_configuration_definition[0].ip_resource[0].ip_address == "2001:db8::10"
    error_message = "An IPv6 address must be accepted."
  }
}

run "resource_group" {
  command   = apply
  state_key = "resource_group"

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { kafka = { port_ranges = ["9098"], members = { b1 = { dns = { domain_name = "b1.example.com" } }, b2 = { ip = { address = "10.0.0.11" }, port_ranges = ["9099"] } } } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["kafka"].type == "GROUP" && length(aws_vpclattice_resource_configuration.this["kafka"].resource_configuration_definition) == 0
    error_message = "A group has no address of its own."
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.member["kafka/b1"].type == "CHILD" && aws_vpclattice_resource_configuration.member["kafka/b1"].name == "shop-dev-lattice-kafka-b1" && aws_vpclattice_resource_configuration.member["kafka/b1"].resource_configuration_group_id == "rcfg-0123456789abcdef0" && aws_vpclattice_resource_configuration.member["kafka/b1"].port_ranges == toset(["9098"]) && aws_vpclattice_resource_configuration.member["kafka/b2"].port_ranges == toset(["9099"])
    error_message = "Members belong to the group and take its ports, unless they have their own."
  }

  assert {
    condition     = join(",", keys(output.resource_arns)) == "kafka"
    error_message = "Only the group can be shared, not its members."
  }
}

run "resource_group_empty" {
  command   = apply
  state_key = "resource_group"

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { kafka = { port_ranges = ["9098"], members = {} } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["kafka"].type == "GROUP" && length(aws_vpclattice_resource_configuration.member) == 0
    error_message = "The members must go and the group must stay."
  }
}

run "resource_service_networks" {
  command   = apply
  state_key = "resource_networks"

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { rds = { arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders" }, other_service_networks = { main = { id = "sn-0123456789abcdef0" }, platform = { id = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef1", private_dns_enabled = false } } } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_service_network_resource_association.other_network["db/main"].service_network_identifier == "sn-0123456789abcdef0" && !aws_vpclattice_service_network_resource_association.other_network["db/platform"].private_dns_enabled && aws_vpclattice_service_network_resource_association.other_network["db/platform"].resource_configuration_identifier == "rcfg-0123456789abcdef0"
    error_message = "The resource must join own and shared networks."
  }

  assert {
    condition     = output.resource_dns_names["db/main"] == "orders.example.vpc-lattice-rsc.us-east-1.on.aws"
    error_message = "The DNS name must be an output."
  }
}

run "resource_custom_domain_verified" {
  command   = apply
  state_key = "resource_domain"

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"], custom_domain = { name = "db.example.com", verification = "company" } } }
      }
    }
    domain_verifications = { company = { domain_name = "example.com", route53 = { zone_id = "Z0123456789ABCDEFGHIJ" } } }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["db"].custom_domain_name == "db.example.com" && aws_vpclattice_resource_configuration.this["db"].domain_verification_id == "dv-0123456789abcdef0"
    error_message = "The own name must use the verification."
  }

  assert {
    condition     = aws_route53_record.verification["company"].name == "_11111aaaaaaaaa.example.com" && aws_route53_record.verification["company"].type == "TXT" && aws_route53_record.verification["company"].records == toset(["vpc-lattice:1111aaaaaaa"])
    error_message = "The TXT record must prove the domain."
  }

  assert {
    condition     = output.domain_verification_records["company"].status == "PENDING" && output.domain_verification_records["company"].name == "_11111aaaaaaaaa.example.com"
    error_message = "The record and the status must be outputs."
  }
}

run "resource_custom_domain_other_dns" {
  command   = apply
  state_key = "resource_domain"

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"], custom_domain = { name = "db.example.com", verification = "company" } } }
      }
    }
    domain_verifications = { company = { domain_name = "example.com" } }
  }

  assert {
    condition     = length(aws_route53_record.verification) == 0
    error_message = "Without route53 the module makes no record."
  }
}

run "resource_custom_domain_by_id" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"], custom_domain = { name = "db.example.com", verification_id = "dv-0123456789abcdef1" } } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["db"].domain_verification_id == "dv-0123456789abcdef1"
    error_message = "A verification from outside must be used."
  }
}

run "resource_custom_domain_not_verified" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"], custom_domain = { name = "db.example.com" } } }
      }
    }
  }

  assert {
    condition     = aws_vpclattice_resource_configuration.this["db"].custom_domain_name == "db.example.com"
    error_message = "A name without verification must be possible."
  }
}

run "resource_label_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { "A B" = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_name_too_long" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { abcdefghijklmnopqrstuvwxyzabcdef = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_nothing" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { port_ranges = ["1"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_two_kinds" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"], dns = { domain_name = "db.example.com" } } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_arn_not_rds" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { rds = { arn = "arn:aws:elasticache:us-east-1:111122223333:cluster:x" } } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_dns_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { dns = { domain_name = "db" }, port_ranges = ["1"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_dns_dualstack" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { dns = { domain_name = "db.example.com", ip_address_type = "DUALSTACK" }, port_ranges = ["1"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_public_address" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "203.0.113.10" }, port_ranges = ["1"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_without_ports" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "10.0.0.10" } } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_rds_with_ports" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { rds = { arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders" }, port_ranges = ["5432"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_port_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "10.0.0.10" }, port_ranges = ["70000"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_range_backwards" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "10.0.0.10" }, port_ranges = ["9-1"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_member_empty" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { members = { a = {} }, port_ranges = ["1"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_member_label_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { members = { "A B" = { ip = { address = "10.0.0.10" } } }, port_ranges = ["1"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_member_port_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { members = { a = { ip = { address = "10.0.0.10" }, port_ranges = ["x"] } }, port_ranges = ["1"] } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_rds_in_vpc_dns" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        dns_resolution     = "IN_VPC"
        resources          = { db = { rds = { arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders" } } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_custom_domain_on_rds" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { rds = { arn = "arn:aws:rds:us-east-1:111122223333:cluster:orders" }, custom_domain = { name = "db.example.com" } } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_custom_domain_unknown_verification" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"], custom_domain = { name = "db.example.com", verification = "other" } } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_custom_domain_outside" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"], custom_domain = { name = "db.example.org", verification = "company" } } }
      }
    }
    domain_verifications = { company = { domain_name = "example.com" } }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_network_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources          = { db = { ip = { address = "10.0.0.10" }, port_ranges = ["5432"], other_service_networks = { main = { id = "rcfg-0123456789abcdef0" } } } }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_same_names" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
        resources = {
          a   = { port_ranges = ["1"], members = { b-c = { ip = { address = "10.0.0.10" } } } }
          a-b = { port_ranges = ["1"], members = { c = { ip = { address = "10.0.0.11" } } } }
        }
      }
    }
  }

  expect_failures = [var.resource_gateways]
}

run "resource_verification_label_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
    domain_verifications = { "A B" = { domain_name = "example.com" } }
  }

  expect_failures = [var.domain_verifications]
}

run "resource_verification_domain_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
    domain_verifications = { a = { domain_name = "example" } }
  }

  expect_failures = [var.domain_verifications]
}

run "resource_verification_zone_wrong" {
  command = plan

  variables {
    resource_gateways = {
      data = {
        vpc_id             = "vpc-0123456789abcdef0"
        subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
    domain_verifications = { a = { domain_name = "example.com", route53 = { zone_id = "example.com" } } }
  }

  expect_failures = [var.domain_verifications]
}
