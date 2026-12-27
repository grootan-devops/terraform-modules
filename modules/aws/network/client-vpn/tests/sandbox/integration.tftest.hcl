variable "server_certificate_arn" {
  type = string
}

provider "aws" {}

variables {
  application = "clientvpn-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../vpc"
  }

  variables {
    cidr_block = "10.99.0.0/16"
    ipv6       = { enabled = true }
    flow_logs  = { cloudwatch = { enabled = false } }
    subnets = {
      vpn = {
        type        = "isolated"
        cidr_blocks = { "${split(":", var.server_certificate_arn)[3]}a" = "10.99.0.0/27", "${split(":", var.server_certificate_arn)[3]}b" = "10.99.0.32/27" }

        ipv6_subnet_numbers = { "${split(":", var.server_certificate_arn)[3]}a" = 0, "${split(":", var.server_certificate_arn)[3]}b" = 1 }
      }
    }
  }
}

run "setup_security_group" {
  state_key = "security-group"

  module {
    source = "../security-group"
  }

  variables {
    vpc_id = run.setup_vpc.id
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
        principals = { Service = ["logs.${split(":", var.server_certificate_arn)[3]}.amazonaws.com"] }
        actions = [
          "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
          "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
        ]
        conditions = [
          { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${split(":", var.server_certificate_arn)[3]}:${split(":", var.server_certificate_arn)[4]}:log-group:/aws/client-vpn/*"] },
        ]
      }
    }
  }
}

run "every_feature" {
  variables {
    client_cidr = "172.16.0.0/22"
    ip_types    = { endpoint = "dual-stack", traffic = "dual-stack" }

    authentication = {
      certificate = { root_certificate_chain_arn = var.server_certificate_arn }
    }

    vpc = {
      id                 = run.setup_vpc.id
      subnet_ids         = run.setup_vpc.subnet_ids_by_zone["vpn"]
      security_group_ids = [run.setup_security_group.id]
    }

    authorization_rules = {
      vpc      = { cidr = "10.99.0.0/16", all_users = true }
      vpc-ipv6 = { cidr = run.setup_vpc.ipv6_cidr_block, all_users = true }
    }

    routes = {
      other      = { cidr = "10.100.0.0/16" }
      other-ipv6 = { cidr = "2001:db8:1::/48" }
    }

    client_route_enforcement = true
    login_banner             = "Sandbox test."
    dns_servers              = ["10.99.0.2"]
    connection_logs          = { create = true, retention_in_days = 1 }
    kms_key_arn              = run.setup_kms.arn
    alarms                   = { create = true, thresholds = { authentication_failures = 5 } }
  }

  assert {
    condition     = startswith(output.id, "cvpn-endpoint-") && startswith(output.arn, "arn:")
    error_message = "AWS must create the endpoint."
  }

  assert {
    condition     = length(aws_ec2_client_vpn_route.this) == 4 && length(output.alarm_arns) == 2
    error_message = "AWS must accept the routes and the alarms."
  }

  assert {
    condition     = aws_ec2_client_vpn_endpoint.this.endpoint_ip_address_type == "dual-stack" && aws_ec2_client_vpn_endpoint.this.traffic_ip_address_type == "dual-stack"
    error_message = "AWS must keep IPv4 and IPv6 for the way to the endpoint and for the traffic."
  }
}
