provider "aws" {}

variables {
  application = "ipam-sbx"
  environment = "dev"
  name        = "plan"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
  }
}

run "free_plan" {
  assert {
    condition     = startswith(output.id, "ipam-") && startswith(output.scope_ids["private"], "ipam-scope-")
    error_message = "AWS must accept an IPAM on the free plan."
  }
}

run "address_plan" {
  variables {
    tier = "advanced"

    operating_regions = [split(":", run.setup_topic.arn)[3], split(":", run.setup_topic.arn)[3] == "us-west-2" ? "us-east-1" : "us-west-2"]

    scopes = { lab = {} }

    pools = {
      private = { cidrs = ["10.0.0.0/8"] }
      home    = { parent = "private", locale = split(":", run.setup_topic.arn)[3], cidrs = ["10.16.0.0/12"] }
      other   = { parent = "private", locale = split(":", run.setup_topic.arn)[3] == "us-west-2" ? "us-east-1" : "us-west-2", cidrs = ["10.32.0.0/12"] }
      lab     = { scope = "lab", cidrs = ["10.0.0.0/8"] }
      ula     = { address_family = "ipv6", cidrs = ["fd80:1234::/48"] }

      dev = {
        parent = "home"
        cidrs  = ["10.16.0.0/14"]

        allocation_rules = {
          min_netmask_length     = 16
          default_netmask_length = 24
          max_netmask_length     = 28
          required_tags          = { Environment = "dev" }
          auto_import            = true
        }
      }
    }

    reservations = {
      data-centre  = { pool = "private", cidr = "10.200.0.0/16", description = "Data centre" }
      other-region = { pool = "other", cidr = "10.32.0.0/24" }
    }

    alarms = {
      create        = true
      sns_topic_arn = run.setup_topic.arn
      thresholds    = { private_subnet_usage = 80, dev_space_low = 20, unused_public_ips = 5 }
    }
  }

  assert {
    condition     = alltrue([for key in ["private", "home", "other", "lab", "ula", "dev"] : startswith(output.pool_ids[key], "ipam-pool-")])
    error_message = "AWS must accept every pool and range."
  }

  assert {
    condition     = length(output.alarm_arns) == 7
    error_message = "CloudWatch must accept every query."
  }

  assert {
    condition     = startswith(aws_vpc_ipam_pool_cidr_allocation.this["other-region"].ipam_pool_allocation_id, "ipam-pool-alloc-")
    error_message = "AWS must accept a reservation in a pool of another Region."
  }
}

run "network_from_the_pool" {
  state_key = "vpc"

  module {
    source = "../vpc"
  }

  variables {
    encryption = "aws_key"
    cidr_block = "10.16.0.0/24"
    ipam       = { pool_id = run.address_plan.pool_ids["dev"] }

    subnets = {
      app = {
        type        = "isolated"
        cidr_blocks = { "${split(":", run.setup_topic.arn)[3]}a" = "10.16.0.0/28" }
      }
    }
  }

  assert {
    condition     = output.cidr_block == "10.16.0.0/24"
    error_message = "A VPC must take exactly the range that was written by hand, out of the pool."
  }
}
