variable "sandbox_principal_arn" {
  type = string
}

provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "frankfurt"
  region = "eu-central-1"
}

variables {
  application = "mrap-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_ireland" {
  state_key = "ireland"

  module {
    source = "../standard"
  }

  variables {
    encryption    = "aws_key"
    force_destroy = true
  }
}

run "setup_frankfurt" {
  state_key = "frankfurt"

  module {
    source = "../standard"
  }

  providers = { aws = aws.frankfurt }

  variables {
    encryption    = "aws_key"
    force_destroy = true
  }
}

run "active_and_passive" {
  variables {
    buckets = {
      eu-west-1    = { name = run.setup_ireland.name }
      eu-central-1 = { name = run.setup_frankfurt.name, active = false }
    }
    allow = { app = { principal_arns = [var.sandbox_principal_arn], access = "read_write", prefix = "app/" } }
  }

  assert {
    condition     = endswith(output.alias, ".mrap") && aws_s3control_multi_region_access_point.this.status == "READY"
    error_message = "AWS must accept the access point, its policy and its routes."
  }
}

run "failover" {
  variables {
    buckets = {
      eu-west-1    = { name = run.setup_ireland.name, active = false }
      eu-central-1 = { name = run.setup_frankfurt.name }
    }
  }

  assert {
    condition     = output.alias == run.active_and_passive.alias
    error_message = "A failover must keep the address."
  }
}
