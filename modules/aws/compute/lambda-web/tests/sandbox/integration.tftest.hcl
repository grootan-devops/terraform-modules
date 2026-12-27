variable "sandbox_code_bucket" {
  type = string
}

variable "sandbox_code_key" {
  type = string
}

provider "aws" {
  region = "us-east-1"
}

variables {
  application = "web-sbx"
  environment = "dev"
  name        = "it"
  encryption  = "aws_key"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../network/vpc"
  }

  variables {
    cidr_block = "10.95.0.0/16"
    subnets = {
      private = { type = "private", cidr_blocks = { us-east-1a = "10.95.16.0/20", us-east-1b = "10.95.32.0/20" } }
    }
  }
}

run "setup_security_group" {
  state_key = "security_group"

  module {
    source = "../../network/security-group"
  }

  variables {
    vpc_id = run.setup_vpc.id
  }
}

run "first_release" {
  state_key = "web"

  variables {
    revisions = { app = { code = { bucket = var.sandbox_code_bucket, key = var.sandbox_code_key } } }
    callers   = { me = { account_ids = [split(":", run.setup_vpc.arn)[4]] } }
    logs      = { create = true, retention_in_days = 1 }
  }

  assert {
    condition     = output.endpoint_domain_names["live"] != null
    error_message = "The endpoint must have an address."
  }
}

run "second_release" {
  state_key = "web"

  variables {
    revisions = { app = { code = { bucket = var.sandbox_code_bucket, key = var.sandbox_code_key }, timeout_seconds = 60 } }
    callers   = { me = { account_ids = [split(":", run.setup_vpc.arn)[4]] } }
    logs      = { create = true, retention_in_days = 1 }
  }

  assert {
    condition     = output.endpoint_domain_names["live"] == run.first_release.endpoint_domain_names["live"]
    error_message = "A new release must keep the address."
  }
}

run "split_traffic_in_the_vpc" {
  state_key = "web"

  variables {
    revisions = {
      app  = { code = { bucket = var.sandbox_code_bucket, key = var.sandbox_code_key }, timeout_seconds = 60 }
      next = { code = { bucket = var.sandbox_code_bucket, key = var.sandbox_code_key }, timeout_seconds = 90 }
    }
    endpoints = { live = { weights = { app = 90, next = 10 }, max_environments = 2, requests_per_second = 100 } }
    network   = { subnet_ids = run.setup_vpc.subnet_ids["private"], security_group_ids = [run.setup_security_group.id] }
  }

  assert {
    condition     = output.connector_version_arn != null && output.endpoint_domain_names["live"] == run.first_release.endpoint_domain_names["live"]
    error_message = "The connector must exist, and the address must stay."
  }
}
