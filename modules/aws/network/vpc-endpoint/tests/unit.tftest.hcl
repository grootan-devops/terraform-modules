variables {
  application = "shop"
  environment = "dev"
  name        = "network"
  vpc_id      = "vpc-0123456789abcdef0"
  subnet_ids  = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]

  security_group = {
    allowed_cidr_blocks = { vpc = "10.0.0.0/16" }
  }

  endpoints = {
    ssm = { service = "ssm" }
  }
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_vpc_endpoint_service" {
    defaults = {
      private_dns_name              = "ssm.us-east-1.amazonaws.com"
      vpc_endpoint_policy_supported = true
    }
  }

  mock_resource "aws_vpc_endpoint" {
    defaults = {
      id        = "vpce-0123456789abcdef0"
      arn       = "arn:aws:ec2:us-east-1:111122223333:vpc-endpoint/vpce-0123456789abcdef0"
      dns_entry = [{ dns_name = "vpce-0123456789abcdef0.ssm.us-east-1.vpce.amazonaws.com", hosted_zone_id = "Z0123456789ABCDEFGHIJ" }]
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id  = "sg-0123456789abcdef0"
      arn = "arn:aws:ec2:us-east-1:111122223333:security-group/sg-0123456789abcdef0"
    }
  }

  mock_resource "aws_ec2_instance_connect_endpoint" {
    defaults = {
      arn = "arn:aws:ec2:us-east-1:111122223333:instance-connect-endpoint/eice-0123456789abcdef0"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "required_inputs_only" {
  command = apply

  variables {
    subnet_ids     = []
    security_group = {}
    endpoints      = {}
  }

  assert {
    condition     = length(aws_vpc_endpoint.this) == 0 && length(module.security_group) == 0
    error_message = "Nothing is created without endpoints."
  }

  assert {
    condition     = length(aws_ec2_instance_connect_endpoint.this) == 0 && length(module.instance_connect_security_group) == 0 && length(aws_vpc_endpoint_connection_notification.this) == 0
    error_message = "Instance Connect and notifications are off."
  }

  assert {
    condition     = length(output.ids) == 0 && output.security_group_id == null && length(output.alarm_arns) == 0
    error_message = "The outputs are empty."
  }
}

run "interface_defaults" {
  command = plan

  assert {
    condition     = aws_vpc_endpoint.this["ssm"].vpc_endpoint_type == "Interface" && aws_vpc_endpoint.this["ssm"].service_name == "com.amazonaws.us-east-1.ssm"
    error_message = "A short name becomes the full name of the Region."
  }

  assert {
    condition     = aws_vpc_endpoint.this["ssm"].private_dns_enabled == true
    error_message = "Private DNS is on for a service with a private name."
  }

  assert {
    condition     = aws_vpc_endpoint.this["ssm"].subnet_ids == toset(var.subnet_ids)
    error_message = "The endpoint uses the subnets of the module."
  }

  assert {
    condition     = length(jsondecode(aws_vpc_endpoint.this["ssm"].policy).Statement) == 1 && jsondecode(aws_vpc_endpoint.this["ssm"].policy).Statement[0].Principal == "*"
    error_message = "The default policy has one statement."
  }

  assert {
    condition     = jsondecode(aws_vpc_endpoint.this["ssm"].policy).Statement[0].Condition.StringEquals["aws:PrincipalAccount"] == ["111122223333"]
    error_message = "The default policy allows only this account."
  }

  assert {
    condition     = aws_vpc_endpoint.this["ssm"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-network-ssm", ManagedBy = "Terraform" })
    error_message = "The endpoint has the governance tags and its own name."
  }

  assert {
    condition     = length(module.security_group) == 1 && length(local.alarms) == 0 && length(aws_vpc_endpoint_connection_notification.this) == 0
    error_message = "The module makes a group, and alarms and notifications are off."
  }
}

run "outputs" {
  command = apply

  assert {
    condition     = output.ids["ssm"] == "vpce-0123456789abcdef0" && endswith(output.arns["ssm"], "vpc-endpoint/vpce-0123456789abcdef0")
    error_message = "ids and arns are maps by key."
  }

  assert {
    condition     = output.dns_entries["ssm"][0].hosted_zone_id == "Z0123456789ABCDEFGHIJ"
    error_message = "dns_entries holds the names for alias records."
  }

  assert {
    condition     = output.security_group_id == "sg-0123456789abcdef0" && aws_vpc_endpoint.this["ssm"].security_group_ids == toset(["sg-0123456789abcdef0"])
    error_message = "The endpoint uses the group of the module."
  }

  assert {
    condition     = output.instance_connect_endpoint_arn == null && output.instance_connect_security_group_id == null
    error_message = "No Instance Connect by default."
  }
}

run "tags_merge" {
  command = plan

  variables {
    tags = {
      Team = "platform"
      Name = "other"
    }
  }

  assert {
    condition     = aws_vpc_endpoint.this["ssm"].tags["Team"] == "platform" && aws_vpc_endpoint.this["ssm"].tags["Name"] == "shop-dev-network-ssm"
    error_message = "Caller tags stay, and governance tags win."
  }
}

run "organization_policy" {
  command = plan

  variables {
    organization_ids = ["o-secondorgid", "o-exampleorgid"]
    endpoints = {
      ssm = { service = "ssm" }
      sts = { service = "sts" }
    }
  }

  assert {
    condition     = jsondecode(local.policies["ssm"]).Statement[0].Condition.StringEquals["aws:PrincipalOrgID"] == ["o-exampleorgid", "o-secondorgid"]
    error_message = "With an organization ID the policy allows the organization."
  }

  assert {
    condition     = jsondecode(local.policies["sts"]).Statement[1].Condition.StringEquals["aws:ResourceOrgID"] == ["o-exampleorgid", "o-secondorgid"]
    error_message = "Federated callers are limited to roles of the organization."
  }
}

run "sts_keeps_federation" {
  command = plan

  variables {
    endpoints = {
      sts = { service = "sts" }
    }
  }

  assert {
    condition     = length(jsondecode(local.policies["sts"]).Statement) == 2
    error_message = "STS gets a second statement for federated callers."
  }

  assert {
    condition     = toset(jsondecode(local.policies["sts"]).Statement[1].Action) == toset(["sts:AssumeRoleWithSAML", "sts:AssumeRoleWithWebIdentity"])
    error_message = "Only the two federation actions."
  }

  assert {
    condition     = jsondecode(local.policies["sts"]).Statement[1].Condition.StringEquals["aws:ResourceAccount"] == ["111122223333"]
    error_message = "Federated callers are limited to roles of this account."
  }
}

run "no_default_policy" {
  command = plan

  override_data {
    target = data.aws_vpc_endpoint_service.this["partner"]
    values = {
      private_dns_name              = ""
      vpc_endpoint_policy_supported = false
    }
  }

  variables {
    endpoints = {
      api     = { service = "execute-api" }
      cognito = { service = "cognito-idp" }
      open    = { service = "ssm", default_policy = false }
      partner = { service_name = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0" }
    }
  }

  assert {
    condition     = local.policies["api"] == null && local.policies["cognito"] == null
    error_message = "Services with anonymous callers get no default policy."
  }

  assert {
    condition     = local.policies["open"] == null
    error_message = "default_policy = false sends no policy."
  }

  assert {
    condition     = local.policies["partner"] == null
    error_message = "A service without policy support gets no policy."
  }
}

run "own_policy_wins" {
  command = plan

  variables {
    endpoints = {
      secrets = {
        service        = "secretsmanager"
        default_policy = false
        policy         = "{\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"secretsmanager:GetSecretValue\",\"Resource\":\"*\"}]}"
      }
    }
  }

  assert {
    condition     = jsondecode(aws_vpc_endpoint.this["secrets"].policy).Statement[0].Action == "secretsmanager:GetSecretValue"
    error_message = "The policy of the caller is used."
  }
}

run "service_name_forms" {
  command = plan

  variables {
    endpoints = {
      ecr       = { service = "ecr.api" }
      full      = { service_name = "aws.sagemaker.us-east-1.notebook" }
      iam       = { service_name = "com.amazonaws.iam", service_region = "us-east-1" }
      frankfurt = { service = "kms", service_region = "eu-central-1" }
    }
  }

  assert {
    condition     = aws_vpc_endpoint.this["ecr"].service_name == "com.amazonaws.us-east-1.ecr.api"
    error_message = "A short name with a dot works."
  }

  assert {
    condition     = aws_vpc_endpoint.this["full"].service_name == "aws.sagemaker.us-east-1.notebook" && aws_vpc_endpoint.this["iam"].service_name == "com.amazonaws.iam"
    error_message = "Full names are used as they are."
  }

  assert {
    condition     = aws_vpc_endpoint.this["frankfurt"].service_name == "com.amazonaws.eu-central-1.kms" && aws_vpc_endpoint.this["frankfurt"].service_region == "eu-central-1"
    error_message = "A short name takes the service Region."
  }

  assert {
    condition     = data.aws_vpc_endpoint_service.this["frankfurt"].service_regions == toset(["eu-central-1"])
    error_message = "The lookup asks for the service Region."
  }
}

run "private_dns_follows_the_service" {
  command = plan

  override_data {
    target = data.aws_vpc_endpoint_service.this["unnamed"]
    values = {
      private_dns_name              = ""
      vpc_endpoint_policy_supported = false
    }
  }

  variables {
    endpoints = {
      named   = { service = "ssm" }
      unnamed = { service_name = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0" }
      off     = { service = "logs", private_dns = { enabled = false } }
    }
  }

  assert {
    condition     = local.private_dns_enabled["named"] == true && local.private_dns_enabled["unnamed"] == false && local.private_dns_enabled["off"] == false
    error_message = "Private DNS is on only where the service has a name and the caller does not turn it off."
  }
}

run "s3_inbound_only" {
  command = plan

  variables {
    endpoints = {
      default = { service = "s3" }
      all     = { service = "s3", private_dns = { inbound_only = false } }
      remote  = { service = "s3", service_region = "eu-central-1" }
    }
  }

  assert {
    condition     = aws_vpc_endpoint.this["default"].dns_options[0].private_dns_only_for_inbound_resolver_endpoint == true
    error_message = "S3 private DNS is only for the inbound resolver by default."
  }

  assert {
    condition     = aws_vpc_endpoint.this["all"].dns_options[0].private_dns_only_for_inbound_resolver_endpoint == false
    error_message = "The caller can send all S3 traffic to the endpoint."
  }

  assert {
    condition     = aws_vpc_endpoint.this["remote"].dns_options[0].private_dns_only_for_inbound_resolver_endpoint == false
    error_message = "Another Region has no gateway endpoint, so it is off."
  }
}

run "ip_types_and_fixed_ips" {
  command = plan

  variables {
    endpoints = {
      ssm = {
        service            = "ssm"
        ip_address_type    = "dualstack"
        dns_record_ip_type = "dualstack"
        fixed_ips = {
          a = { subnet_id = "subnet-0123456789abcdef0", ipv4 = "10.0.10.10", ipv6 = "2001:db8::10" }
        }
      }
    }
  }

  assert {
    condition     = aws_vpc_endpoint.this["ssm"].ip_address_type == "dualstack" && aws_vpc_endpoint.this["ssm"].dns_options[0].dns_record_ip_type == "dualstack"
    error_message = "The IP types reach the endpoint."
  }

  assert {
    condition     = length(aws_vpc_endpoint.this["ssm"].subnet_configuration) == 1 && one(aws_vpc_endpoint.this["ssm"].subnet_configuration).ipv4 == "10.0.10.10"
    error_message = "The fixed address reaches the endpoint."
  }
}

run "gateway_load_balancer" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      inspection = {
        type         = "GatewayLoadBalancer"
        service_name = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0"
        subnet_ids   = ["subnet-0123456789abcdef9"]
        auto_accept  = true
      }
    }
  }

  assert {
    condition     = aws_vpc_endpoint.this["inspection"].vpc_endpoint_type == "GatewayLoadBalancer" && aws_vpc_endpoint.this["inspection"].subnet_ids == toset(["subnet-0123456789abcdef9"]) && aws_vpc_endpoint.this["inspection"].auto_accept == true
    error_message = "The endpoint uses its own subnet."
  }

  assert {
    condition     = local.policies["inspection"] == null && local.private_dns_enabled["inspection"] == null && length(module.security_group) == 0
    error_message = "No policy, private DNS or security group."
  }
}

run "resource_and_service_network" {
  command = plan

  variables {
    endpoints = {
      database = {
        type                   = "Resource"
        resource_configuration = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:resourceconfiguration/rcfg-0123456789abcdef0" }
        security_group_ids     = { database = "sg-0fedcba9876543210" }
      }
      shared = {
        type            = "ServiceNetwork"
        service_network = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" }
        private_dns     = { enabled = true }
      }
    }
  }

  assert {
    condition     = aws_vpc_endpoint.this["database"].resource_configuration_arn == "arn:aws:vpc-lattice:us-east-1:444455556666:resourceconfiguration/rcfg-0123456789abcdef0" && aws_vpc_endpoint.this["database"].private_dns_enabled == false
    error_message = "A resource endpoint has private DNS off."
  }

  assert {
    condition     = aws_vpc_endpoint.this["database"].security_group_ids == toset(["sg-0fedcba9876543210"])
    error_message = "A resource endpoint uses its own group."
  }

  assert {
    condition     = aws_vpc_endpoint.this["shared"].service_network_arn == "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" && aws_vpc_endpoint.this["shared"].dns_options[0].private_dns_preference == "VERIFIED_DOMAINS_ONLY"
    error_message = "Private DNS sends the preference."
  }

  assert {
    condition     = local.policies["database"] == null && local.policies["shared"] == null && length(module.security_group) == 1
    error_message = "No policy, and the service network uses the group of the module."
  }
}

run "specified_domains" {
  command = plan

  variables {
    endpoints = {
      shared = {
        type            = "ServiceNetwork"
        service_network = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" }
        private_dns     = { enabled = true, preference = "SPECIFIED_DOMAINS_ONLY", domains = ["*.internal.example.com"] }
      }
    }
  }

  assert {
    condition     = aws_vpc_endpoint.this["shared"].dns_options[0].private_dns_specified_domains == toset(["*.internal.example.com"])
    error_message = "The domains reach the endpoint."
  }
}

run "own_security_groups" {
  command = plan

  variables {
    security_group = {
      ids = { shared = "sg-0aaaaaaaaaaaaaaaa" }
    }
    endpoints = {
      ssm  = { service = "ssm" }
      logs = { service = "logs", security_group_ids = { logs = "sg-0bbbbbbbbbbbbbbbb" } }
    }
  }

  assert {
    condition     = length(module.security_group) == 0 && aws_vpc_endpoint.this["ssm"].security_group_ids == toset(["sg-0aaaaaaaaaaaaaaaa"])
    error_message = "The given group is used and none is made."
  }

  assert {
    condition     = aws_vpc_endpoint.this["logs"].security_group_ids == toset(["sg-0bbbbbbbbbbbbbbbb"])
    error_message = "An endpoint can have its own group."
  }
}

run "every_source_of_the_group" {
  command = apply

  variables {
    security_group = {
      allowed_ipv6_cidr_blocks   = { lab = "2001:db8::/56" }
      allowed_security_group_ids = { app = "sg-0aaaaaaaaaaaaaaaa" }
      allowed_prefix_list_ids    = { offices = "pl-0123456789abcdef0" }
    }
  }

  assert {
    condition     = length(module.security_group) == 1
    error_message = "Groups, prefix lists and IPv6 ranges are enough."
  }
}

run "instance_connect_with_module_group" {
  command = apply

  variables {
    instance_connect = {
      subnet_id                 = "subnet-0123456789abcdef0"
      target_cidr_blocks        = { vpc = "10.0.0.0/16" }
      target_ipv6_cidr_blocks   = { vpc = "2001:db8::/56" }
      target_security_group_ids = { app = "sg-0aaaaaaaaaaaaaaaa" }
      ports                     = [22, 3389]
    }
  }

  assert {
    condition     = aws_ec2_instance_connect_endpoint.this[0].subnet_id == "subnet-0123456789abcdef0" && aws_ec2_instance_connect_endpoint.this[0].preserve_client_ip == false
    error_message = "The endpoint does not preserve the client address by default."
  }

  assert {
    condition     = length(module.instance_connect_security_group) == 1 && aws_ec2_instance_connect_endpoint.this[0].tags["Name"] == "shop-dev-network-eice"
    error_message = "The module makes a second group."
  }

  assert {
    condition     = endswith(output.instance_connect_endpoint_arn, "eice-0123456789abcdef0") && output.instance_connect_security_group_id == "sg-0123456789abcdef0"
    error_message = "The outputs are set."
  }
}

run "instance_connect_with_own_group" {
  command = plan

  variables {
    instance_connect = {
      subnet_id          = "subnet-0123456789abcdef0"
      security_group_ids = { own = "sg-0aaaaaaaaaaaaaaaa" }
      preserve_client_ip = true
      ip_address_type    = "ipv4"
    }
  }

  assert {
    condition     = length(module.instance_connect_security_group) == 0 && aws_ec2_instance_connect_endpoint.this[0].security_group_ids == toset(["sg-0aaaaaaaaaaaaaaaa"])
    error_message = "The given group is used."
  }

  assert {
    condition     = aws_ec2_instance_connect_endpoint.this[0].preserve_client_ip == true && aws_ec2_instance_connect_endpoint.this[0].ip_address_type == "ipv4"
    error_message = "The settings reach the endpoint."
  }
}

run "notifications" {
  command = plan

  variables {
    notifications = {
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:network-events"
    }
    endpoints = {
      ssm = { service = "ssm" }
      inspection = {
        type         = "GatewayLoadBalancer"
        service_name = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0"
        subnet_ids   = ["subnet-0123456789abcdef9"]
      }
      shared = {
        type            = "ServiceNetwork"
        service_network = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" }
      }
    }
  }

  assert {
    condition     = toset(keys(aws_vpc_endpoint_connection_notification.this)) == toset(["ssm", "inspection"])
    error_message = "Only Interface and GatewayLoadBalancer endpoints send messages."
  }

  assert {
    condition     = aws_vpc_endpoint_connection_notification.this["ssm"].connection_events == toset(["Connect", "Accept", "Reject", "Delete"]) && aws_vpc_endpoint_connection_notification.this["ssm"].connection_notification_arn == "arn:aws:sns:us-east-1:111122223333:network-events"
    error_message = "All events by default."
  }
}

run "alarms_default_thresholds" {
  command = apply

  variables {
    alarms = { create = true }
    endpoints = {
      ssm = { service = "ssm" }
      shared = {
        type            = "ServiceNetwork"
        service_network = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" }
      }
    }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["ssm_packets_dropped", "shared_packets_dropped"])
    error_message = "Resets have no default threshold."
  }

  assert {
    condition     = local.alarms["ssm_packets_dropped"].namespace == "AWS/PrivateLinkEndpoints" && local.alarms["shared_packets_dropped"].namespace == "AWS/VpcLattice"
    error_message = "Each type uses its own namespace."
  }

  assert {
    condition     = local.alarms["ssm_packets_dropped"].dimensions["Service Name"] == "com.amazonaws.us-east-1.ssm" && local.alarms["ssm_packets_dropped"].dimensions["VPC Id"] == "vpc-0123456789abcdef0"
    error_message = "The dimensions name the endpoint."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["ssm_packets_dropped", "shared_packets_dropped"])
    error_message = "The alarms are created."
  }
}

run "alarms_thresholds_and_disabled" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:network-events"
      disabled      = ["ssm_packets_dropped"]
      thresholds    = { ssm_rst_packets_received = 0, ssm_packets_dropped = 5 }
    }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["ssm_rst_packets_received"]) && local.alarms["ssm_rst_packets_received"].threshold == 0
    error_message = "A threshold adds an alarm, and disabled wins."
  }
}

run "everything_on" {
  command = apply

  state_key = "lifecycle"

  variables {
    endpoints = {
      ssm = { service = "ssm" }
    }
    instance_connect = {
      subnet_id          = "subnet-0123456789abcdef0"
      target_cidr_blocks = { vpc = "10.0.0.0/16" }
    }
    notifications = {
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:network-events"
    }
    alarms = { create = true }
  }

  assert {
    condition     = length(aws_ec2_instance_connect_endpoint.this) == 1 && length(aws_vpc_endpoint_connection_notification.this) == 1 && length(output.alarm_arns) == 1
    error_message = "Every option is on."
  }
}

run "everything_off_again" {
  command = apply

  state_key = "lifecycle"

  assert {
    condition     = length(aws_ec2_instance_connect_endpoint.this) == 0 && length(module.instance_connect_security_group) == 0 && length(aws_vpc_endpoint_connection_notification.this) == 0 && length(output.alarm_arns) == 0
    error_message = "The options go."
  }

  assert {
    condition     = length(aws_vpc_endpoint.this) == 1
    error_message = "The endpoint stays."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags             = null
    subnet_ids       = ["subnet-0123456789abcdef0"]
    organization_ids = null
    instance_connect = null
    notifications    = null
    alarms           = null
    endpoints = {
      ssm = {
        type                   = null
        service                = "ssm"
        service_name           = null
        service_region         = null
        resource_configuration = null
        service_network        = null
        subnet_ids             = null
        security_group_ids     = null
        policy                 = null
        default_policy         = null
        private_dns            = null
        ip_address_type        = null
        dns_record_ip_type     = null
        fixed_ips              = null
        auto_accept            = null
      }
    }
    security_group = {
      ids                        = null
      allowed_cidr_blocks        = { vpc = "10.0.0.0/16" }
      allowed_ipv6_cidr_blocks   = null
      allowed_security_group_ids = null
      allowed_prefix_list_ids    = null
    }
  }

  assert {
    condition     = aws_vpc_endpoint.this["ssm"].vpc_endpoint_type == "Interface" && aws_vpc_endpoint.this["ssm"].private_dns_enabled == true && length(jsondecode(aws_vpc_endpoint.this["ssm"].policy).Statement) == 1
    error_message = "null behaves as not set."
  }

  assert {
    condition     = length(aws_ec2_instance_connect_endpoint.this) == 0 && length(aws_vpc_endpoint_connection_notification.this) == 0 && length(local.alarms) == 0
    error_message = "Options stay off."
  }
}

run "longest_name_and_key" {
  command = plan

  variables {
    application = "a123456789012345678901234567890123456789012345678901234567"
    name        = "n12345678901234567890123456789012345678901234567890123456789"
    endpoints = {
      k123456789012345678901234567890123456789012345678901234567890123 = { service = "ssm" }
    }
  }

  assert {
    condition     = length(aws_vpc_endpoint.this) == 1
    error_message = "123 characters of name and 64 of key are allowed."
  }
}

run "wrong_application" {
  command = plan

  variables {
    application = "sg-shop"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "too_long_name" {
  command = plan

  variables {
    application = "a1234567890123456789012345678901234567890123456789012345678"
    name        = "n123456789012345678901234567890123456789012345678901234567890"
  }

  expect_failures = [var.name]
}

run "reserved_tag" {
  command = plan

  variables {
    tags = { "aws:x" = "y" }
  }

  expect_failures = [var.tags]
}

run "wrong_vpc_id" {
  command = plan

  variables {
    vpc_id = "shop"
  }

  expect_failures = [var.vpc_id]
}

run "duplicate_subnets" {
  command = plan

  variables {
    subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef0"]
    endpoints = {
      ssm = { service = "ssm", subnet_ids = ["subnet-0123456789abcdef0"] }
    }
  }

  expect_failures = [var.subnet_ids]
}

run "wrong_organization" {
  command = plan

  variables {
    organization_ids = ["example"]
  }

  expect_failures = [var.organization_ids]
}

run "wrong_endpoint_key" {
  command = plan

  variables {
    endpoints = {
      Ssm = { service = "ssm" }
    }
  }

  expect_failures = [var.endpoints]
}

run "null_endpoint" {
  command = plan

  variables {
    security_group = {}
    endpoints      = { ssm = null }
  }

  expect_failures = [var.endpoints]
}

run "gateway_type" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      x = { type = "Gateway", service = "s3" }
    }
  }

  expect_failures = [var.endpoints]
}

run "no_target" {
  command = plan

  variables {
    endpoints = {
      x = { type = "Interface" }
    }
  }

  expect_failures = [var.endpoints]
}

run "two_targets" {
  command = plan

  variables {
    endpoints = {
      x = { service = "ssm", service_name = "com.amazonaws.us-east-1.ssm" }
    }
  }

  expect_failures = [var.endpoints]
}

run "gateway_load_balancer_with_short_name" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      x = { type = "GatewayLoadBalancer", service = "ssm", subnet_ids = ["subnet-0123456789abcdef0"] }
    }
  }

  expect_failures = [var.endpoints]
}

run "resource_without_configuration" {
  command = plan

  variables {
    security_group = { ids = { a = "sg-0aaaaaaaaaaaaaaaa" } }
    endpoints = {
      x = { type = "Resource" }
    }
  }

  expect_failures = [var.endpoints]
}

run "full_name_as_service" {
  command = plan

  variables {
    endpoints = {
      x = { service = "com.amazonaws.us-east-1.ssm" }
    }
  }

  expect_failures = [var.endpoints]
}

run "short_name_as_service_name" {
  command = plan

  variables {
    endpoints = {
      x = { service_name = "ssm" }
    }
  }

  expect_failures = [var.endpoints]
}

run "region_on_gateway_load_balancer" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      x = { type = "GatewayLoadBalancer", service_name = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0", subnet_ids = ["subnet-0123456789abcdef0"], service_region = "eu-central-1" }
    }
  }

  expect_failures = [var.endpoints]
}

run "wrong_region" {
  command = plan

  variables {
    endpoints = {
      x = { service = "ssm", service_region = "europe" }
    }
  }

  expect_failures = [var.endpoints]
}

run "policy_on_gateway_load_balancer" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      x = { type = "GatewayLoadBalancer", service_name = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0", subnet_ids = ["subnet-0123456789abcdef0"], policy = "{\"Statement\":[]}" }
    }
  }

  expect_failures = [var.endpoints]
}

run "policy_not_json" {
  command = plan

  variables {
    endpoints = {
      x = { service = "ssm", policy = "allow" }
    }
  }

  expect_failures = [var.endpoints]
}

run "default_policy_on_resource" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      x = { type = "Resource", resource_configuration = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:resourceconfiguration/rcfg-0123456789abcdef0" }, default_policy = false, security_group_ids = { a = "sg-0aaaaaaaaaaaaaaaa" } }
    }
  }

  expect_failures = [var.endpoints]
}

run "private_dns_on_gateway_load_balancer" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      x = { type = "GatewayLoadBalancer", service_name = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0", subnet_ids = ["subnet-0123456789abcdef0"], private_dns = { enabled = true } }
    }
  }

  expect_failures = [var.endpoints]
}

run "inbound_only_without_s3" {
  command = plan

  variables {
    endpoints = {
      x = { service = "ssm", private_dns = { inbound_only = true } }
    }
  }

  expect_failures = [var.endpoints]
}

run "preference_on_interface" {
  command = plan

  variables {
    endpoints = {
      x = { service = "ssm", private_dns = { enabled = true, preference = "ALL_DOMAINS" } }
    }
  }

  expect_failures = [var.endpoints]
}

run "domains_without_preference" {
  command = plan

  variables {
    endpoints = {
      x = { type = "ServiceNetwork", service_network = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" }, private_dns = { enabled = true, domains = ["a.example.com"] } }
    }
  }

  expect_failures = [var.endpoints]
}

run "preference_without_domains" {
  command = plan

  variables {
    endpoints = {
      x = { type = "ServiceNetwork", service_network = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" }, private_dns = { enabled = true, preference = "SPECIFIED_DOMAINS_ONLY" } }
    }
  }

  expect_failures = [var.endpoints]
}

run "wrong_ip_type" {
  command = plan

  variables {
    endpoints = {
      x = { service = "ssm", ip_address_type = "ipv5" }
    }
  }

  expect_failures = [var.endpoints]
}

run "wrong_record_type" {
  command = plan

  variables {
    endpoints = {
      x = { service = "ssm", dns_record_ip_type = "a" }
    }
  }

  expect_failures = [var.endpoints]
}

run "no_subnets" {
  command = plan

  variables {
    subnet_ids = []
  }

  expect_failures = [var.endpoints]
}

run "two_subnets_on_gateway_load_balancer" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      x = { type = "GatewayLoadBalancer", service_name = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0" }
    }
  }

  expect_failures = [var.endpoints]
}

run "group_on_gateway_load_balancer" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      x = { type = "GatewayLoadBalancer", service_name = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0", subnet_ids = ["subnet-0123456789abcdef0"], security_group_ids = { a = "sg-0aaaaaaaaaaaaaaaa" } }
    }
  }

  expect_failures = [var.endpoints]
}

run "wrong_group_id" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      x = { service = "ssm", security_group_ids = { a = "web" } }
    }
  }

  expect_failures = [var.endpoints]
}

run "fixed_ip_in_other_subnet" {
  command = plan

  variables {
    endpoints = {
      x = { service = "ssm", fixed_ips = { a = { subnet_id = "subnet-0fffffffffffffff0", ipv4 = "10.0.10.10" } } }
    }
  }

  expect_failures = [var.endpoints]
}

run "fixed_ip_without_address" {
  command = plan

  variables {
    endpoints = {
      x = { service = "ssm", fixed_ips = { a = { subnet_id = "subnet-0123456789abcdef0" } } }
    }
  }

  expect_failures = [var.endpoints]
}

run "auto_accept_on_resource" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      x = { type = "Resource", resource_configuration = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:resourceconfiguration/rcfg-0123456789abcdef0" }, auto_accept = true, security_group_ids = { a = "sg-0aaaaaaaaaaaaaaaa" } }
    }
  }

  expect_failures = [var.endpoints]
}

run "wrong_resource_arn" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      x = { type = "Resource", resource_configuration = { arn = "rcfg-0123456789abcdef0" }, security_group_ids = { a = "sg-0aaaaaaaaaaaaaaaa" } }
    }
  }

  expect_failures = [var.endpoints]
}

run "wrong_service_network_arn" {
  command = plan

  variables {
    endpoints = {
      x = { type = "ServiceNetwork", service_network = { arn = "sn-0123456789abcdef0" } }
    }
  }

  expect_failures = [var.endpoints]
}

run "wrong_security_group_ids" {
  command = plan

  variables {
    security_group = { ids = { a = "web" } }
  }

  expect_failures = [var.security_group]
}

run "wrong_source_key" {
  command = plan

  variables {
    security_group = { allowed_cidr_blocks = { "a b" = "10.0.0.0/16" } }
  }

  expect_failures = [var.security_group]
}

run "group_without_sources" {
  command = plan

  variables {
    security_group = {}
  }

  expect_failures = [var.security_group]
}

run "sources_with_own_group" {
  command = plan

  variables {
    security_group = {
      ids                 = { a = "sg-0aaaaaaaaaaaaaaaa" }
      allowed_cidr_blocks = { vpc = "10.0.0.0/16" }
    }
  }

  expect_failures = [var.security_group]
}

run "resource_with_module_group" {
  command = plan

  variables {
    security_group = {}
    endpoints = {
      x = { type = "Resource", resource_configuration = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:resourceconfiguration/rcfg-0123456789abcdef0" } }
    }
  }

  expect_failures = [var.security_group]
}

run "instance_connect_wrong_subnet" {
  command = plan

  variables {
    instance_connect = {
      subnet_id          = "a"
      target_cidr_blocks = { vpc = "10.0.0.0/16" }
    }
  }

  expect_failures = [var.instance_connect]
}

run "instance_connect_group_and_targets" {
  command = plan

  variables {
    instance_connect = {
      subnet_id          = "subnet-0123456789abcdef0"
      security_group_ids = { a = "sg-0aaaaaaaaaaaaaaaa" }
      target_cidr_blocks = { vpc = "10.0.0.0/16" }
    }
  }

  expect_failures = [var.instance_connect]
}

run "instance_connect_without_targets" {
  command = plan

  variables {
    instance_connect = {
      subnet_id = "subnet-0123456789abcdef0"
    }
  }

  expect_failures = [var.instance_connect]
}

run "instance_connect_wrong_key" {
  command = plan

  variables {
    instance_connect = {
      subnet_id          = "subnet-0123456789abcdef0"
      target_cidr_blocks = { "a b" = "10.0.0.0/16" }
    }
  }

  expect_failures = [var.instance_connect]
}

run "instance_connect_wrong_port" {
  command = plan

  variables {
    instance_connect = {
      subnet_id          = "subnet-0123456789abcdef0"
      target_cidr_blocks = { vpc = "10.0.0.0/16" }
      ports              = [0]
    }
  }

  expect_failures = [var.instance_connect]
}

run "instance_connect_preserve_with_dualstack" {
  command = plan

  variables {
    instance_connect = {
      subnet_id          = "subnet-0123456789abcdef0"
      target_cidr_blocks = { vpc = "10.0.0.0/16" }
      ip_address_type    = "dualstack"
      preserve_client_ip = true
    }
  }

  expect_failures = [var.instance_connect]
}

run "wrong_topic" {
  command = plan

  variables {
    notifications = { sns_topic_arn = "topic" }
  }

  expect_failures = [var.notifications]
}

run "wrong_event" {
  command = plan

  variables {
    notifications = {
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:network-events"
      events        = ["Create"]
    }
  }

  expect_failures = [var.notifications]
}

run "unknown_alarm_key" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["packets_dropped"] }
  }

  expect_failures = [var.alarms]
}

run "negative_threshold" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { ssm_packets_dropped = -1 } }
  }

  expect_failures = [var.alarms]
}

run "data_endpoints_of_other_accounts" {
  command   = apply
  state_key = "data"

  variables {
    endpoints = {}
    tags      = { Team = "data" }

    opensearch_endpoints = {
      search = { arn = "arn:aws:es:us-east-1:444455556666:domain/shop-prod-search" }
      ingest = { arn = "arn:aws:osis:us-east-1:444455556666:pipeline/shop-prod-logs", kind = "pipeline", subnet_ids = ["subnet-0123456789abcdef9"], security_group_ids = { own = "sg-0123456789abcdef9" } }
    }
    redshift_endpoints = {
      reports-of-the-whole-company = { account_id = "444455556666", cluster_name = "shop-prod-reports", security_group_ids = { reports = "sg-0123456789abcdef8" } }
    }
  }

  override_resource {
    target = aws_opensearch_vpc_endpoint.this
    values = { endpoint = "vpc-search.us-east-1.es.amazonaws.com" }
  }

  override_resource {
    target = aws_redshift_endpoint_access.this
    values = { address = "reports.us-east-1.redshift.amazonaws.com" }
  }

  assert {
    condition     = aws_opensearch_vpc_endpoint.this["search"].domain_arn == "arn:aws:es:us-east-1:444455556666:domain/shop-prod-search" && toset(aws_opensearch_vpc_endpoint.this["search"].vpc_options[0].subnet_ids) == toset(var.subnet_ids) && toset(aws_opensearch_vpc_endpoint.this["search"].vpc_options[0].security_group_ids) == toset([module.security_group[0].id]) && keys(aws_opensearch_vpc_endpoint.this) == ["search"]
    error_message = "A domain gets the subnets and the group of the module."
  }

  assert {
    condition     = aws_osis_pipeline_endpoint.this["ingest"].pipeline_arn == "arn:aws:osis:us-east-1:444455556666:pipeline/shop-prod-logs" && toset(aws_osis_pipeline_endpoint.this["ingest"].vpc_options[0].subnet_ids) == toset(["subnet-0123456789abcdef9"]) && toset(aws_osis_pipeline_endpoint.this["ingest"].vpc_options[0].security_group_ids) == toset(["sg-0123456789abcdef9"]) && keys(aws_osis_pipeline_endpoint.this) == ["ingest"]
    error_message = "A pipeline may have its own subnets and group."
  }

  assert {
    condition     = aws_redshift_endpoint_access.this["reports-of-the-whole-company"].resource_owner == "444455556666" && aws_redshift_endpoint_access.this["reports-of-the-whole-company"].cluster_identifier == "shop-prod-reports" && length(aws_redshift_endpoint_access.this["reports-of-the-whole-company"].endpoint_name) <= 30 && aws_redshift_subnet_group.this["reports-of-the-whole-company"].name == "shop-dev-network-reports-of-the-whole-company" && aws_redshift_subnet_group.this["reports-of-the-whole-company"].tags["Team"] == "data"
    error_message = "The cluster of the owner, a name that AWS takes, and an own subnet group."
  }

  assert {
    condition     = output.data_endpoint_addresses == tomap({ search = "vpc-search.us-east-1.es.amazonaws.com", reports-of-the-whole-company = "reports.us-east-1.redshift.amazonaws.com" })
    error_message = "Your apps need the addresses."
  }
}

run "no_data_endpoints" {
  command   = apply
  state_key = "data"

  assert {
    condition     = length(aws_opensearch_vpc_endpoint.this) + length(aws_osis_pipeline_endpoint.this) + length(aws_redshift_endpoint_access.this) + length(aws_redshift_subnet_group.this) == 0
    error_message = "They are off by default."
  }
}

run "rejects_opensearch_serverless" {
  command = plan

  variables {
    opensearch_endpoints = { search = { arn = "arn:aws:aoss:us-east-1:444455556666:collection/abc" } }
  }

  expect_failures = [var.opensearch_endpoints]
}

run "rejects_opensearch_without_subnets" {
  command = plan

  variables {
    endpoints            = {}
    subnet_ids           = []
    opensearch_endpoints = { search = { arn = "arn:aws:es:us-east-1:444455556666:domain/x" } }
  }

  expect_failures = [var.opensearch_endpoints]
}

run "rejects_redshift_account" {
  command = plan

  variables {
    redshift_endpoints = { reports = { account_id = "1", cluster_name = "reports", security_group_ids = { a = "sg-0123456789abcdef8" } } }
  }

  expect_failures = [var.redshift_endpoints]
}

run "rejects_redshift_without_subnets" {
  command = plan

  variables {
    endpoints          = {}
    subnet_ids         = []
    security_group     = {}
    redshift_endpoints = { reports = { account_id = "444455556666", cluster_name = "reports", security_group_ids = { a = "sg-0123456789abcdef8" } } }
  }

  expect_failures = [var.redshift_endpoints]
}

run "opensearch_kind_must_fit" {
  command = plan

  variables {
    opensearch_endpoints = { logs = { arn = "arn:aws:osis:us-east-1:444455556666:pipeline/shop-prod-logs", subnet_ids = ["subnet-0123456789abcdef9"] } }
  }

  expect_failures = [var.opensearch_endpoints]
}
