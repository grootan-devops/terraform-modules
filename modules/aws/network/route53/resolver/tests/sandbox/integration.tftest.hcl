variable "sandbox_zones" {
  type = list(string)
}

provider "aws" {}

variables {
  application = "resolver-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../vpc"
  }

  variables {
    cidr_block = "10.93.0.0/24"
    encryption = "aws_key"
    subnets    = { dns = { type = "isolated", cidr_blocks = { (var.sandbox_zones[0]) = "10.93.0.0/28", (var.sandbox_zones[1]) = "10.93.0.16/28" } } }
  }
}

run "setup_security_group" {
  state_key = "security_group"

  module {
    source = "../../security-group"
  }

  variables {
    vpc_id  = run.setup_vpc.id
    ingress = { dns = { cidr_ipv4 = "10.93.0.0/24", protocol = "udp", from_port = 53, to_port = 53 } }
    egress  = { dns = { cidr_ipv4 = "10.93.0.0/24", protocol = "udp", from_port = 53, to_port = 53 } }
  }
}

run "every_feature" {
  variables {
    encryption = "aws_key"

    endpoints = {
      inbound  = { direction = "INBOUND", subnet_ids = run.setup_vpc.subnet_ids["dns"], security_group_ids = [run.setup_security_group.id], fixed_ips = [{ ip = "10.93.0.10" }, { ip = "10.93.0.26" }] }
      outbound = { direction = "OUTBOUND", subnet_ids = run.setup_vpc.subnet_ids["dns"], security_group_ids = [run.setup_security_group.id], protocols = ["Do53", "DoH"], target_metrics = true }
    }

    rules = {
      corp  = { domain_name = "corp.example.com", endpoint = "outbound", targets = [{ ip = "10.93.0.5" }], vpc_ids = { hub = run.setup_vpc.id } }
      cloud = { domain_name = "cloud.corp.example.com", type = "SYSTEM", vpc_ids = { hub = run.setup_vpc.id } }
    }

    vpc_settings = { hub = { vpc_id = run.setup_vpc.id, dnssec_validation = true, reverse_dns = false } }
    query_logs   = { create = true, vpc_ids = { hub = run.setup_vpc.id } }
    alarms       = { create = true }
  }

  assert {
    condition     = output.endpoint_ip_addresses["inbound"] == tolist(["10.93.0.10", "10.93.0.26"]) && can(regex("^rslvr-out-", output.endpoint_ids["outbound"]))
    error_message = "AWS must accept both endpoints and the fixed addresses."
  }

  assert {
    condition     = can(regex("^rslvr-rr-", output.rule_ids["corp"])) && can(regex("^rqlc-", output.query_log_config_id)) && length(output.alarm_arns) == 6
    error_message = "AWS must accept the rules, the query log and the alarms."
  }
}

run "only_logs" {
  variables {
    encryption = "aws_key"
    query_logs = { create = true, vpc_ids = { hub = run.setup_vpc.id } }
  }

  assert {
    condition     = length(output.endpoint_ids) == 0 && can(regex("^rqlc-", output.query_log_config_id))
    error_message = "The log must stay when the endpoints go."
  }
}
