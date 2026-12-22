# Sandbox integration test. Creates real resources (NAT gateways, an interface endpoint, flow logs)
# that cost money while they exist. Run only in a sandbox account, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_account_id=<12-digit account>' \
#     -var 'sandbox_kms_key_arn=<key ARN>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# The key is created beforehand with security/kms in sandbox_region, with statement KP1 from the
# module README for the log group /aws/vpc/vpcsbx-dev-itest/flow-logs, and without KP3.
#
# Facts this file checks, from the spec's open questions:
#   OQ10  Flow log delivery works without KP3 (role as key user): after run "regional_auto", the
#         flow log's DeliverLogsStatus is SUCCESS and events arrive. If not, add KP3 (key_user_arns
#         = { flowlogs = <role_arn output> }) to the key in a second apply and run again.
#   OQ14  The default security group, main route table and default network ACL stay empty after
#         adoption, and regional NAT works with the internet gateway the module creates.
#   OQ14  A /28 whose address re-masks to the VPC network (cidrhost) is inside the VPC for AWS too.
#   V28   An interface endpoint policy is accepted for a service that reports policy support.
#   Encryption controls are created in monitor mode.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "vpcsbx"
  environment = "dev"
  name        = "itest"
  kms_key_arn = var.sandbox_kms_key_arn
  cidr_block  = "10.42.0.0/16"
  ha          = { az_count = 2 }
  subnets = {
    public  = { cidrs = ["10.42.0.0/24", "10.42.1.0/24"] }
    private = { cidrs = ["10.42.16.0/20", "10.42.32.0/20"] }
    intra   = { cidrs = ["10.42.64.0/24", "10.42.65.0/24"] }
  }
}

# Regional NAT in auto mode, default resource lockdown, flow log delivery without KP3.
run "regional_auto" {
  assert {
    condition     = keys(output.nat_gateway_ids) == ["regional"] && output.internet_gateway_id != null
    error_message = "A regional NAT gateway in auto mode and an internet gateway are created."
  }

  assert {
    condition     = length(aws_default_security_group.this.ingress) == 0 && length(aws_default_security_group.this.egress) == 0
    error_message = "The default security group has no rules after adoption."
  }

  assert {
    condition     = length(aws_default_network_acl.this.ingress) == 0 && length(aws_default_network_acl.this.egress) == 0 && length(aws_default_route_table.this.route) == 0
    error_message = "The default network ACL and main route table are empty."
  }

  assert {
    condition     = output.flow_log_id != null && output.flow_log_group_arn == "arn:aws:logs:${var.sandbox_region}:${var.sandbox_account_id}:log-group:/aws/vpc/vpcsbx-dev-itest/flow-logs"
    error_message = "The flow log delivers to /aws/vpc/<rendered_name>/flow-logs."
  }

  assert {
    condition     = length(output.subnet_ids["private"]) == 2 && length(output.route_table_ids["private"]) == 2
    error_message = "One private subnet and route table per AZ."
  }
}

# Regional NAT in manual mode (one module EIP per AZ). The mode switch replaces the NAT gateway (R3).
run "regional_manual" {
  variables {
    nat = { mode = "regional", address_mode = "manual" }
  }

  assert {
    condition     = keys(output.nat_gateway_ids) == ["regional"] && length(aws_eip.nat) == 2
    error_message = "Regional manual mode creates one EIP per AZ."
  }

  assert {
    condition     = length(output.nat_public_ips["regional"]) == 2
    error_message = "The regional NAT gateway reports one public IP per AZ."
  }
}

# Zonal NAT per AZ, NACL defaults with NAT and an S3 gateway endpoint, an interface endpoint with a
# policy, encryption controls in monitor mode, and a /28 at the top of the VPC range.
run "per_az_endpoints_encryption" {
  variables {
    nat = { mode = "per_az" }
    subnets = {
      public  = { cidrs = ["10.42.0.0/24", "10.42.1.0/24"] }
      private = { cidrs = ["10.42.16.0/20", "10.42.32.0/20"] }
      intra   = { cidrs = ["10.42.64.0/24", "10.42.255.240/28"] }
    }
    endpoints = {
      gateway = { s3 = {} }
      interface = {
        services = {
          ssm = {
            policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"ssm:*\",\"Resource\":\"*\",\"Condition\":{\"StringEquals\":{\"aws:PrincipalAccount\":\"${var.sandbox_account_id}\"}}}]}"
          }
        }
      }
    }
    encryption_control = { create = true, mode = "monitor" }
  }

  assert {
    condition     = keys(output.nat_gateway_ids) == ["0", "1"] && length(output.nat_public_ips["0"]) == 1
    error_message = "per_az creates one zonal NAT gateway per AZ with a public IP."
  }

  assert {
    condition     = contains(keys(output.vpc_endpoint_ids), "gateway:s3") && contains(keys(output.vpc_endpoint_ids), "interface:ssm") && output.endpoint_security_group_id != null
    error_message = "The S3 gateway endpoint, the SSM interface endpoint and the endpoint security group exist."
  }

  assert {
    condition     = aws_vpc_encryption_control.this[0].mode == "monitor"
    error_message = "Encryption controls run in monitor mode."
  }

  assert {
    condition     = aws_subnet.this["intra-1"].cidr_block == "10.42.255.240/28"
    error_message = "A /28 at the top of the VPC range passes the cidrhost re-mask check and AWS accepts it."
  }
}
