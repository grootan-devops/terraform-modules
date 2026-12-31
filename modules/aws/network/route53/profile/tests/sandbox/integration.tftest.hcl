variable "sandbox_zone" {
  type = string
}

provider "aws" {}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

variables {
  application = "profile-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../vpc"
  }

  variables {
    cidr_block = "10.99.0.0/16"
    encryption = "aws_key"

    subnets = {
      private = { type = "private", cidr_blocks = { (var.sandbox_zone) = "10.99.0.0/24" } }
    }
  }
}

run "setup_zone" {
  state_key = "zone"

  module {
    source = "../zone"
  }

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  variables {
    domain_name = "profile-sbx.example.com"
    type        = "private"
    main_vpc    = { id = run.setup_vpc.id }
  }
}

run "setup_firewall" {
  state_key = "firewall"

  module {
    source = "../dns-firewall"
  }

  variables {
    rule_groups = {
      test = { rules = { alert = { priority = 100, action = "ALERT", domains = ["example.net"] } } }
    }
  }
}

run "setup_logs" {
  state_key = "logs"

  module {
    source = "../resolver"
  }

  variables {
    encryption = "aws_key"
    query_logs = { create = true }
  }
}

run "profile" {
  variables {
    private_zones        = { test = run.setup_zone.arn }
    query_log_configs    = { test = run.setup_logs.query_log_config_arn }
    firewall_rule_groups = { test = { arn = run.setup_firewall.rule_group_arns["test"], priority = 200 } }
    vpcs                 = { test = run.setup_vpc.id }
  }

  assert {
    condition     = startswith(output.id, "rp-") && aws_route53profiles_association.this["test"].status == "COMPLETE"
    error_message = "AWS must accept the profile with a zone, a log configuration, a rule group and a VPC."
  }
}

run "new_priority" {
  variables {
    private_zones        = { test = run.setup_zone.arn }
    query_log_configs    = { test = run.setup_logs.query_log_config_arn }
    firewall_rule_groups = { test = { arn = run.setup_firewall.rule_group_arns["test"], priority = 300 } }
    vpcs                 = { test = run.setup_vpc.id }
  }

  assert {
    condition     = output.id == run.profile.id && jsondecode(aws_route53profiles_resource_association.firewall["test"].resource_properties).priority == 300
    error_message = "A new priority must work and keep the profile."
  }
}
