variable "sandbox_zone" {
  type = string
}

provider "aws" {}

variables {
  application = "firewall-sbx"
  environment = "dev"
  name        = "web"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../vpc"
  }

  variables {
    name       = "main"
    cidr_block = "10.90.0.0/16"
    encryption = "aws_key"
    subnets    = { data = { type = "isolated", cidr_blocks = { (var.sandbox_zone) = "10.90.0.0/24" } } }
  }
}

run "setup_other_vpc" {
  state_key = "other_vpc"

  module {
    source = "../vpc"
  }

  variables {
    name       = "other"
    cidr_block = "10.91.0.0/16"
    encryption = "aws_key"
    subnets    = { data = { type = "isolated", cidr_blocks = { (var.sandbox_zone) = "10.91.0.0/24" } } }
  }
}

run "rules" {
  variables {
    vpc_id           = run.setup_vpc.id
    description      = "Web servers"
    rules_exclusive  = true
    vpc_associations = { other = run.setup_other_vpc.id }

    ingress = {
      https      = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, description = "HTTPS from everywhere" }
      https-ipv6 = { cidr_ipv6 = "::/0", from_port = 443 }
      cluster    = { self = true, protocol = "-1" }
      ping       = { cidr_ipv4 = "10.90.0.0/16", protocol = "icmp", from_port = 8, to_port = 0 }
      ping6      = { cidr_ipv6 = "2001:db8::/32", protocol = "icmpv6" }
      esp        = { cidr_ipv4 = "10.90.0.0/16", protocol = "50" }
    }

    egress = {
      dns = { cidr_ipv4 = "10.90.0.0/16", protocol = "udp", from_port = 53 }
    }
  }

  assert {
    condition     = startswith(output.id, "sg-") && can(regex(":security-group/sg-", output.arn))
    error_message = "EC2 must accept the group, every kind of rule and the second VPC."
  }
}

run "replace" {
  variables {
    vpc_id           = run.setup_vpc.id
    description      = "Web servers: new text"
    rules_exclusive  = true
    vpc_associations = { other = run.setup_other_vpc.id }

    ingress = {
      https      = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, description = "HTTPS from everywhere" }
      https-ipv6 = { cidr_ipv6 = "::/0", from_port = 443 }
      cluster    = { self = true, protocol = "-1" }
      ping       = { cidr_ipv4 = "10.90.0.0/16", protocol = "icmp", from_port = 8, to_port = 0 }
      ping6      = { cidr_ipv6 = "2001:db8::/32", protocol = "icmpv6" }
      esp        = { cidr_ipv4 = "10.90.0.0/16", protocol = "50" }
    }

    egress = {
      dns = { cidr_ipv4 = "10.90.0.0/16", protocol = "udp", from_port = 53 }
    }
  }

  assert {
    condition     = output.id != run.rules.id
    error_message = "A new description must give a new group, made before the old one is removed."
  }
}

run "app" {
  state_key = "app"

  variables {
    name    = "app"
    vpc_id  = run.setup_vpc.id
    ingress = { web = { security_group_id = run.replace.id, from_port = 8080 } }
  }

  assert {
    condition     = startswith(output.id, "sg-")
    error_message = "EC2 must accept a rule that names another group."
  }
}

run "reference_each_other" {
  variables {
    vpc_id           = run.setup_vpc.id
    description      = "Web servers: new text"
    rules_exclusive  = true
    vpc_associations = { other = run.setup_other_vpc.id }

    ingress = {
      https      = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, description = "HTTPS from everywhere" }
      https-ipv6 = { cidr_ipv6 = "::/0", from_port = 443 }
      cluster    = { self = true, protocol = "-1" }
      ping       = { cidr_ipv4 = "10.90.0.0/16", protocol = "icmp", from_port = 8, to_port = 0 }
      ping6      = { cidr_ipv6 = "2001:db8::/32", protocol = "icmpv6" }
      esp        = { cidr_ipv4 = "10.90.0.0/16", protocol = "50" }
    }

    egress = {
      dns = { cidr_ipv4 = "10.90.0.0/16", protocol = "udp", from_port = 53 }
      app = { security_group_id = run.app.id, from_port = 8080 }
    }
  }

  assert {
    condition     = output.id == run.replace.id && length(aws_vpc_security_group_egress_rule.this) == 2
    error_message = "Two groups must be able to name each other."
  }
}

run "untie" {
  variables {
    vpc_id           = run.setup_vpc.id
    description      = "Web servers: new text"
    rules_exclusive  = true
    vpc_associations = { other = run.setup_other_vpc.id }

    ingress = {
      https      = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, description = "HTTPS from everywhere" }
      https-ipv6 = { cidr_ipv6 = "::/0", from_port = 443 }
      cluster    = { self = true, protocol = "-1" }
      ping       = { cidr_ipv4 = "10.90.0.0/16", protocol = "icmp", from_port = 8, to_port = 0 }
      ping6      = { cidr_ipv6 = "2001:db8::/32", protocol = "icmpv6" }
      esp        = { cidr_ipv4 = "10.90.0.0/16", protocol = "50" }
    }

    egress = {
      dns = { cidr_ipv4 = "10.90.0.0/16", protocol = "udp", from_port = 53 }
    }
  }
}

run "app_is_removed_first" {
  state_key = "app"

  variables {
    name    = "app"
    vpc_id  = run.setup_vpc.id
    ingress = { web = { security_group_id = run.replace.id, from_port = 8080 } }
  }

  assert {
    condition     = startswith(output.id, "sg-")
    error_message = "EC2 must accept a rule that names another group."
  }
}
