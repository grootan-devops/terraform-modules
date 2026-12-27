variable "sandbox_zone" {
  type = string
}

variable "sandbox_second_zone" {
  type = string
}

provider "aws" {}

variables {
  application = "lat-sbx"
  environment = "dev"
  name        = "all"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../vpc"
  }

  variables {
    name       = "main"
    cidr_block = "10.92.0.0/16"
    encryption = "aws_key"
    subnets    = { data = { type = "isolated", cidr_blocks = { (var.sandbox_zone) = "10.92.0.0/24", (var.sandbox_second_zone) = "10.92.1.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security_group"

  module {
    source = "../security-group"
  }

  variables {
    name    = "lattice"
    vpc_id  = run.setup_vpc.id
    ingress = { https = { cidr_ipv4 = "10.92.0.0/16", from_port = 443 } }
    egress  = { database = { cidr_ipv4 = "10.92.0.0/16", from_port = 5432 } }
  }
}

run "setup_other_team" {
  state_key = "other_team"

  variables {
    name     = "other"
    services = { answer = { listeners = { https = {} } } }

    resource_gateways = {
      door = {
        vpc_id                 = run.setup_vpc.id
        subnet_ids             = run.setup_vpc.subnet_ids["data"]
        security_group_ids     = [run.setup_security_group.id]
        ipv4_addresses_per_eni = 1
        resources              = { files = { ip = { address = "10.92.0.60" }, port_ranges = ["445"] } }
      }
    }
  }
}

run "everything" {
  variables {
    encryption  = "aws_key"
    access_logs = { cloudwatch = { enabled = true } }

    service_network = {
      vpcs            = { main = { vpc_id = run.setup_vpc.id, security_group_ids = [run.setup_security_group.id] } }
      other_services  = { answer = run.setup_other_team.service_ids["answer"] }
      other_resources = { files = { id = run.setup_other_team.resource_ids["files"] } }
    }

    services = {
      api = {
        target_groups = {
          app = {
            type         = "IP"
            vpc_id       = run.setup_vpc.id
            targets      = { first = { id = "10.92.0.50", port = 8443 } }
            health_check = { path = "/health" }
          }
        }

        listeners = {
          https = {
            forward = { app = 100 }

            rules = {
              blocked = { priority = 10, path_prefix = "/internal", method = "GET", headers = { x-client = { exact = "test" } }, fixed_response = 404 }
            }
          }
        }
      }
    }

    resource_gateways = {
      data = {
        vpc_id                 = run.setup_vpc.id
        subnet_ids             = run.setup_vpc.subnet_ids["data"]
        security_group_ids     = [run.setup_security_group.id]
        ipv4_addresses_per_eni = 1

        resources = {
          host  = { dns = { domain_name = "example.com" }, port_ranges = ["443"] }
          db    = { ip = { address = "10.92.0.50" }, port_ranges = ["5432", "8000-8010"], custom_domain = { name = "db.lattice-sandbox.example.com", verification = "example" }, join_service_network = false }
          group = { port_ranges = ["9098"], members = { b1 = { ip = { address = "10.92.0.51" } } } }
        }
      }
    }

    domain_verifications = { example = { domain_name = "lattice-sandbox.example.com" } }

    alarms = { create = true, thresholds = { latency_p99 = 1000, target_connection_errors = 10, resource_active_flows = 100, vpc_packets_dropped = 100 } }
  }

  assert {
    condition     = startswith(output.service_network_id, "sn-") && can(regex(":servicenetwork/sn-", output.service_network_arn))
    error_message = "Lattice must accept the network and its auth policy."
  }

  assert {
    condition     = startswith(output.service_ids["api"], "svc-") && can(regex("vpc-lattice-svcs", output.service_dns_names["api"])) && can(regex("vpc-lattice-svcs", output.service_dns_names["answer"])) && can(regex(":targetgroup/tg-", output.target_group_arns["api/app"]))
    error_message = "Lattice must accept the service, its policy, the listener, the rule and the target group, and take in a service of another call."
  }

  assert {
    condition     = startswith(output.resource_gateway_ids["data"], "rgw-") && alltrue([for id in values(output.resource_ids) : startswith(id, "rcfg-")]) && can(regex("vpc-lattice-rsc", output.resource_dns_names["host"])) && can(regex("vpc-lattice-rsc", output.resource_dns_names["files"]))
    error_message = "Lattice must accept the gateway and every kind of resource, and take in a resource of another call."
  }

  assert {
    condition     = length(aws_vpclattice_access_log_subscription.service_network) == 2 && length(aws_vpclattice_access_log_subscription.service) == 1 && length(aws_vpclattice_access_log_subscription.resource) == 3
    error_message = "One log group must take both log types of the network, and Lattice must accept access logs of a resource configuration."
  }

  assert {
    condition     = startswith(output.domain_verification_records["example"].value, "vpc-lattice:") && startswith(output.prefix_list_id, "pl-")
    error_message = "Lattice must return the TXT record for the domain, and the prefix list must exist in this Region."
  }
}

run "less" {
  variables {
    encryption = "aws_key"

    service_network = {
      auth_type = "NONE"
      vpcs      = { main = { vpc_id = run.setup_vpc.id, security_group_ids = [run.setup_security_group.id], private_dns = { enabled = false } } }
    }

    services = {
      api = {
        auth_type = "NONE"

        target_groups = {
          app = {
            type     = "IP"
            vpc_id   = run.setup_vpc.id
            protocol = "HTTP"
            port     = 8080
            targets  = { first = { id = "10.92.0.50" } }
          }
        }

        listeners = { https = { forward = { app = 100 } } }
      }
    }

    resource_gateways = {
      data = {
        vpc_id                 = run.setup_vpc.id
        subnet_ids             = run.setup_vpc.subnet_ids["data"]
        security_group_ids     = [run.setup_security_group.id]
        ipv4_addresses_per_eni = 1
        resources              = { db = { ip = { address = "10.92.0.52" }, port_ranges = ["5432"] } }
      }
    }
  }

  assert {
    condition     = output.service_network_id == run.everything.service_network_id && output.service_ids["api"] == run.everything.service_ids["api"] && output.resource_gateway_ids["data"] == run.everything.resource_gateway_ids["data"]
    error_message = "Turning the checks off and removing logs, resources and services from outside must keep the network, the service and the gateway."
  }

  assert {
    condition     = output.target_group_arns["api/app"] != run.everything.target_group_arns["api/app"] && length(output.resource_ids) == 1
    error_message = "The new target group must replace the old one, and only one resource may stay."
  }
}
