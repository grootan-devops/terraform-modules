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
  application = "microvm-sbx"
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
    cidr_block = "10.96.0.0/16"
    subnets = {
      private = { type = "private", cidr_blocks = { us-east-1a = "10.96.16.0/20", us-east-1b = "10.96.32.0/20" } }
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

run "image" {
  state_key = "image"

  variables {
    code    = { bucket = var.sandbox_code_bucket, key = var.sandbox_code_key }
    logs    = { create = true, retention_in_days = 1 }
    network = { subnet_ids = run.setup_vpc.subnet_ids["private"], security_group_ids = [run.setup_security_group.id] }
  }

  assert {
    condition     = output.image_version != null && output.connector_arn != null
    error_message = "The image must be built, and the connector must exist."
  }
}

run "image_again" {
  state_key = "image"
  command   = plan

  variables {
    code    = { bucket = var.sandbox_code_bucket, key = var.sandbox_code_key }
    logs    = { create = true, retention_in_days = 1 }
    network = { subnet_ids = run.setup_vpc.subnet_ids["private"], security_group_ids = [run.setup_security_group.id] }
  }

  assert {
    condition     = aws_lambdamicrovms_image.this.arn == run.image.arn
    error_message = "A second plan must keep the image."
  }
}
