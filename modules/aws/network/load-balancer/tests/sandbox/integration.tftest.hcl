variable "sandbox_zones" {
  type = list(string)
}

provider "aws" {}

variables {
  application = "lb-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../vpc"
  }

  variables {
    cidr_block = "10.94.0.0/24"
    encryption = "aws_key"
    subnets    = { app = { type = "isolated", cidr_blocks = { (var.sandbox_zones[0]) = "10.94.0.0/27", (var.sandbox_zones[1]) = "10.94.0.32/27" } } }
  }
}

run "setup_security_group" {
  state_key = "security_group"

  module {
    source = "../security-group"
  }

  variables {
    vpc_id  = run.setup_vpc.id
    ingress = { http = { cidr_ipv4 = "10.94.0.0/24", from_port = 80, to_port = 80 } }
  }
}

run "application" {
  state_key = "application"

  variables {
    type                = "application"
    subnet_ids          = run.setup_vpc.subnet_ids["app"]
    security_group_ids  = [run.setup_security_group.id]
    vpc_id              = run.setup_vpc.id
    deletion_protection = false
    zonal_shift         = true
    target_groups       = { web = { port = 80, sticky = {}, minimum_healthy = { dns_percent = 50 } }, new = { port = 80 } }

    listeners = {
      http = {
        port             = 80
        protocol         = "HTTP"
        allow_plain_http = true
        forward_weights  = { web = 90, new = 10 }
        rules = {
          old  = { priority = 10, paths = ["/old/*"], redirect = { path = "/new" } }
          none = { priority = 20, headers = { X-Test = ["1"] }, response = { status = 404 } }
          api  = { priority = 30, path_patterns = ["^/api"], forward_to = "web", rewrite_path = { pattern = "^/api/(.*)", replacement = "/$1" } }
        }
      }
    }

    alarms = { create = true }
  }

  assert {
    condition     = strcontains(output.arn, ":loadbalancer/app/") && length(aws_lb_listener_rule.this) == 3
    error_message = "AWS must accept the load balancer and its rules."
  }
}

run "network" {
  state_key = "network"

  variables {
    type                = "network"
    subnet_ids          = run.setup_vpc.subnet_ids["app"]
    security_group_ids  = [run.setup_security_group.id]
    vpc_id              = run.setup_vpc.id
    deletion_protection = false
    fixed_addresses     = [{ private_ip = "10.94.0.10" }, { private_ip = "10.94.0.42" }]
    target_groups       = { db = { port = 5432, targets = { one = { id = "10.94.0.20" } } } }
    listeners           = { db = { port = 5432, forward_to = "db", tcp_idle_seconds = 600 } }
  }

  assert {
    condition     = strcontains(output.arn, ":loadbalancer/net/")
    error_message = "AWS must accept fixed addresses."
  }
}

run "gateway" {
  state_key = "gateway"

  variables {
    type                = "gateway"
    subnet_ids          = [run.setup_vpc.subnet_ids["app"][0]]
    vpc_id              = run.setup_vpc.id
    deletion_protection = false
    target_groups       = { appliances = {} }
    listeners           = { all = { forward_to = "appliances" } }
  }

  assert {
    condition     = strcontains(output.arn, ":loadbalancer/gwy/")
    error_message = "AWS must accept the gateway load balancer."
  }
}
