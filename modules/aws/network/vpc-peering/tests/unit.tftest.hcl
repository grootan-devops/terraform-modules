mock_provider "aws" {
  mock_resource "aws_vpc_peering_connection" {
    defaults = {
      id = "pcx-0123456789abcdef0"
    }
  }

  mock_resource "aws_vpc_peering_connection_accepter" {
    defaults = {
      id            = "pcx-0123456789abcdef0"
      accept_status = "active"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
      name   = "us-east-1"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }
}

mock_provider "aws" {
  alias = "accepter"

  mock_resource "aws_vpc_peering_connection_accepter" {
    defaults = {
      id            = "pcx-0123456789abcdef0"
      accept_status = "active"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-west-2"
      name   = "us-west-2"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }
}

variables {
  application = "shop"
  environment = "prod"
  name        = "core-to-data"

  requester = {
    vpc_id     = "vpc-0123456789abcdef0"
    cidr_block = "10.0.0.0/16"
  }

  accepter = {
    vpc_id     = "vpc-0123456789abcdef1"
    cidr_block = "10.1.0.0/16"
    region     = "us-west-2"
  }

  routes = {
    to-data = {
      side                   = "requester"
      route_table_id         = "rtb-0123456789abcdef0"
      destination_cidr_block = "10.1.0.0/16"
    }
    back-to-core = {
      side                   = "accepter"
      route_table_id         = "rtb-0123456789abcdef1"
      destination_cidr_block = "10.0.0.0/16"
    }
  }
}

run "cross_region_peering_uses_accepter_alias" {
  command = plan

  assert {
    condition     = aws_vpc_peering_connection.this.peer_region == "us-west-2"
    error_message = "A cross-Region peering must set peer_region to accepter.region."
  }

  assert {
    condition     = aws_vpc_peering_connection.this.auto_accept == false && aws_vpc_peering_connection_accepter.this.auto_accept == true
    error_message = "The requester must not auto-accept; the accepter resource accepts."
  }

  assert {
    condition     = aws_route.accepter["back-to-core"].destination_cidr_block == "10.0.0.0/16"
    error_message = "The accepter-side route must be keyed by its routes key."
  }

  assert {
    condition = (
      aws_vpc_peering_connection_options.requester.requester[0].allow_remote_vpc_dns_resolution == false &&
      aws_vpc_peering_connection_options.accepter.accepter[0].allow_remote_vpc_dns_resolution == false
    )
    error_message = "DNS resolution must be off on both sides by default."
  }
}

run "same_region_same_account_peering" {
  command = plan

  override_data {
    target = data.aws_region.accepter
    values = {
      region = "us-east-1"
      name   = "us-east-1"
    }
  }

  variables {
    accepter = {
      vpc_id     = "vpc-0123456789abcdef1"
      cidr_block = "10.1.0.0/16"
      region     = "us-east-1"
    }
    dns_resolution = {
      requester = true
    }
  }

  assert {
    condition     = aws_vpc_peering_connection_options.requester.requester[0].allow_remote_vpc_dns_resolution == true
    error_message = "A same-Region, same-account peering passes the alias checks and sets the requester DNS option."
  }
}

run "cross_account_peering" {
  command = plan

  override_data {
    target = data.aws_caller_identity.accepter
    values = {
      account_id = "444455556666"
      arn        = "arn:aws:iam::444455556666:role/peering-accepter"
      user_id    = "AROAEXAMPLEID:peering-accepter"
    }
  }

  variables {
    accepter = {
      vpc_id     = "vpc-0123456789abcdef1"
      cidr_block = "10.1.0.0/16"
      region     = "us-west-2"
      account_id = "444455556666"
    }
    dns_resolution = {
      requester = true
      accepter  = true
    }
  }

  assert {
    condition     = aws_vpc_peering_connection.this.peer_owner_id == "444455556666"
    error_message = "A cross-account peering must set peer_owner_id to accepter.account_id."
  }

  assert {
    condition = (
      aws_vpc_peering_connection_options.requester.requester[0].allow_remote_vpc_dns_resolution == true &&
      aws_vpc_peering_connection_options.accepter.accepter[0].allow_remote_vpc_dns_resolution == true
    )
    error_message = "Each side's DNS option must be set by its own options resource, also across Regions."
  }

  assert {
    condition     = length(aws_vpc_peering_connection_options.requester.accepter) == 0 && length(aws_vpc_peering_connection_options.accepter.requester) == 0
    error_message = "An account must not set the other side's options."
  }
}

run "cross_account_with_wrong_accepter_credentials_fails" {
  command = plan

  variables {
    accepter = {
      vpc_id     = "vpc-0123456789abcdef1"
      cidr_block = "10.1.0.0/16"
      region     = "us-west-2"
      account_id = "444455556666"
    }
  }

  expect_failures = [aws_vpc_peering_connection_accepter.this]
}

run "same_account_with_foreign_accepter_credentials_fails" {
  command = plan

  override_data {
    target = data.aws_caller_identity.accepter
    values = {
      account_id = "444455556666"
      arn        = "arn:aws:iam::444455556666:role/peering-accepter"
      user_id    = "AROAEXAMPLEID:peering-accepter"
    }
  }

  expect_failures = [aws_vpc_peering_connection_accepter.this]
}

run "accepter_alias_in_wrong_region_fails" {
  command = plan

  override_data {
    target = data.aws_region.accepter
    values = {
      region = "eu-west-1"
      name   = "eu-west-1"
    }
  }

  expect_failures = [aws_vpc_peering_connection_accepter.this]
}

run "invalid_application" {
  command = plan

  variables {
    application = "Shop_App"
  }

  expect_failures = [var.application]
}

run "invalid_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "invalid_name" {
  command = plan

  variables {
    name = "-core"
  }

  expect_failures = [var.name]
}

run "overlapping_cidrs_fail" {
  command = plan

  variables {
    accepter = {
      vpc_id     = "vpc-0123456789abcdef1"
      cidr_block = "10.0.128.0/17"
      region     = "us-west-2"
    }
    routes = {}
  }

  expect_failures = [aws_vpc_peering_connection.this]
}

run "route_outside_peer_cidr_fails" {
  command = plan

  variables {
    routes = {
      to-elsewhere = {
        side                   = "requester"
        route_table_id         = "rtb-0123456789abcdef0"
        destination_cidr_block = "10.2.0.0/16"
      }
    }
  }

  expect_failures = [aws_route.requester["to-elsewhere"]]
}

run "invalid_requester_vpc_id" {
  command = plan

  variables {
    requester = {
      vpc_id     = "vpc-XYZ"
      cidr_block = "10.0.0.0/16"
    }
  }

  expect_failures = [var.requester]
}

run "invalid_requester_cidr_not_canonical" {
  command = plan

  variables {
    requester = {
      vpc_id     = "vpc-0123456789abcdef0"
      cidr_block = "10.0.5.3/16"
    }
  }

  expect_failures = [var.requester]
}

run "invalid_accepter_vpc_id" {
  command = plan

  variables {
    accepter = {
      vpc_id     = "subnet-0123456789abcdef1"
      cidr_block = "10.1.0.0/16"
      region     = "us-west-2"
    }
  }

  expect_failures = [var.accepter]
}

run "self_peering_fails" {
  command = plan

  variables {
    accepter = {
      vpc_id     = "vpc-0123456789abcdef0"
      cidr_block = "10.1.0.0/16"
      region     = "us-west-2"
    }
  }

  expect_failures = [var.accepter]
}

run "invalid_accepter_account_id" {
  command = plan

  variables {
    accepter = {
      vpc_id     = "vpc-0123456789abcdef1"
      cidr_block = "10.1.0.0/16"
      region     = "us-west-2"
      account_id = "4444-5555-6666"
    }
  }

  expect_failures = [var.accepter]
}

run "invalid_accepter_cidr" {
  command = plan

  variables {
    accepter = {
      vpc_id     = "vpc-0123456789abcdef1"
      cidr_block = "10.1.0.0"
      region     = "us-west-2"
    }
  }

  expect_failures = [var.accepter]
}

run "invalid_accepter_region" {
  command = plan

  variables {
    accepter = {
      vpc_id     = "vpc-0123456789abcdef1"
      cidr_block = "10.1.0.0/16"
      region     = "uswest2"
    }
  }

  expect_failures = [var.accepter]
}

run "invalid_route_side" {
  command = plan

  variables {
    routes = {
      bad = {
        side                   = "both"
        route_table_id         = "rtb-0123456789abcdef0"
        destination_cidr_block = "10.1.0.0/16"
      }
    }
  }

  expect_failures = [var.routes]
}

run "invalid_route_table_id" {
  command = plan

  variables {
    routes = {
      bad = {
        side                   = "requester"
        route_table_id         = "rt-0123"
        destination_cidr_block = "10.1.0.0/16"
      }
    }
  }

  expect_failures = [var.routes]
}

run "invalid_route_destination" {
  command = plan

  variables {
    routes = {
      bad = {
        side                   = "requester"
        route_table_id         = "rtb-0123456789abcdef0"
        destination_cidr_block = "10.1.0.1/16"
      }
    }
  }

  expect_failures = [var.routes]
}
