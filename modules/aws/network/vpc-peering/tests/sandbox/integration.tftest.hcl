variable "sandbox_other_region" {
  type = string
}

variable "sandbox_region" {
  type = string
}

provider "aws" {}

provider "aws" {
  alias  = "accepter"
  region = var.sandbox_other_region
}

variables {
  application = "peer-sbx"
  environment = "dev"
  name        = "peering"
}

run "setup_requester" {
  state_key = "requester"

  module {
    source = "../vpc"
  }

  variables {
    name       = "requester"
    cidr_block = "10.210.0.0/16"
    ipv6       = { enabled = true }
    encryption = "aws_key"
    subnets = {
      private = {
        type                = "private"
        cidr_blocks         = { "${var.sandbox_region}a" = "10.210.0.0/20" }
        ipv6_subnet_numbers = { "${var.sandbox_region}a" = 0 }
      }
    }
  }
}

run "setup_same_region" {
  state_key = "same"

  module {
    source = "../vpc"
  }

  variables {
    name       = "same"
    cidr_block = "10.211.0.0/16"
    ipv6       = { enabled = true }
    encryption = "aws_key"
    subnets = {
      private = {
        type                = "private"
        cidr_blocks         = { "${var.sandbox_region}a" = "10.211.0.0/20" }
        ipv6_subnet_numbers = { "${var.sandbox_region}a" = 0 }
      }
    }
  }
}

run "setup_other_region" {
  state_key = "other"

  providers = {
    aws = aws.accepter
  }

  module {
    source = "../vpc"
  }

  variables {
    name       = "other"
    cidr_block = "10.212.0.0/16"
    encryption = "aws_key"
    subnets = {
      private = {
        type        = "private"
        cidr_blocks = { "${var.sandbox_other_region}a" = "10.212.0.0/20" }
      }
    }
  }
}

run "same_region" {
  state_key = "peering_same"

  providers = {
    aws          = aws
    aws.accepter = aws
  }

  variables {
    dns_resolution = true

    requester = {
      vpc_id           = run.setup_requester.id
      cidr_blocks      = run.setup_requester.cidr_blocks
      ipv6_cidr_blocks = [run.setup_requester.ipv6_cidr_block]
      routes           = { route_table_ids = run.setup_requester.route_table_ids }
    }

    accepter = {
      vpc_id           = run.setup_same_region.id
      cidr_blocks      = run.setup_same_region.cidr_blocks
      ipv6_cidr_blocks = [run.setup_same_region.ipv6_cidr_block]
      routes           = { route_table_ids = run.setup_same_region.route_table_ids }
    }
  }

  assert {
    condition     = can(regex(":vpc-peering-connection/pcx-", output.arn))
    error_message = "AWS must create and accept the connection."
  }
}

run "other_region" {
  state_key = "peering_other"

  providers = {
    aws          = aws
    aws.accepter = aws.accepter
  }

  variables {
    name           = "regions"
    dns_resolution = true

    requester = {
      vpc_id      = run.setup_requester.id
      cidr_blocks = run.setup_requester.cidr_blocks
    }

    accepter = {
      vpc_id      = run.setup_other_region.id
      cidr_blocks = run.setup_other_region.cidr_blocks
    }
  }

  assert {
    condition     = can(regex("^pcx-", output.id))
    error_message = "AWS must accept the connection in the other Region."
  }
}
