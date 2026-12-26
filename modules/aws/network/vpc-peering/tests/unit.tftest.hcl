variables {
  application = "shop"
  environment = "dev"
  name        = "peer"

  requester = {
    vpc_id      = "vpc-0123456789abcdef0"
    cidr_blocks = ["10.10.0.0/16"]
  }

  accepter = {
    vpc_id      = "vpc-0123456789abcdef1"
    cidr_blocks = ["10.20.0.0/16"]
  }
}

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_vpc_peering_connection" {
    defaults = { id = "pcx-0123456789abcdef0", accept_status = "pending-acceptance" }
  }
}

mock_provider "aws" {
  alias = "accepter"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "444455556666" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_resource "aws_vpc_peering_connection_accepter" {
    defaults = { id = "pcx-0123456789abcdef0" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_vpc_peering_connection.this.vpc_id == "vpc-0123456789abcdef0" && aws_vpc_peering_connection.this.peer_vpc_id == "vpc-0123456789abcdef1" && aws_vpc_peering_connection.this.peer_owner_id == "444455556666" && aws_vpc_peering_connection.this.peer_region == "eu-west-1"
    error_message = "The account and Region of the accepter must come from its provider."
  }

  assert {
    condition     = length(aws_vpc_peering_connection_accepter.this) == 1 && aws_vpc_peering_connection_accepter.this[0].auto_accept && aws_vpc_peering_connection_accepter.this[0].vpc_peering_connection_id == "pcx-0123456789abcdef0"
    error_message = "The module must accept by default."
  }

  assert {
    condition     = aws_vpc_peering_connection_options.requester[0].requester[0].allow_remote_vpc_dns_resolution == false && aws_vpc_peering_connection_options.accepter[0].accepter[0].allow_remote_vpc_dns_resolution == false
    error_message = "DNS resolution must be off by default."
  }

  assert {
    condition     = length(aws_route.requester) + length(aws_route.accepter) == 0
    error_message = "No route table, no route."
  }

  assert {
    condition     = aws_vpc_peering_connection.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-peer", ManagedBy = "Terraform" }) && aws_vpc_peering_connection_accepter.this[0].tags == aws_vpc_peering_connection.this.tags
    error_message = "Both sides must have the same governance tags."
  }

  assert {
    condition     = output.id == "pcx-0123456789abcdef0" && output.arn == "arn:aws:ec2:us-east-1:111122223333:vpc-peering-connection/pcx-0123456789abcdef0"
    error_message = "id and arn must name the connection of the requester."
  }
}

run "routes_and_dns" {
  command = apply

  variables {
    dns_resolution = true

    requester = {
      vpc_id           = "vpc-0123456789abcdef0"
      cidr_blocks      = ["10.10.0.0/16", "10.11.0.0/16"]
      ipv6_cidr_blocks = ["2001:db8:1::/56"]
      region           = "us-east-2"
      routes           = { route_table_ids = { a = "rtb-0123456789abcdef0", b = "rtb-0123456789abcdef1" } }
    }

    accepter = {
      vpc_id           = "vpc-0123456789abcdef1"
      cidr_blocks      = ["10.20.0.0/16", "100.64.0.0/16"]
      ipv6_cidr_blocks = ["2001:db8:2::/56"]
      region           = "ap-south-1"
      routes           = { route_table_ids = { c = "rtb-0123456789abcdef2" } }
    }
  }

  assert {
    condition     = toset(keys(aws_route.requester)) == toset(["a/0", "a/1", "a/ipv6-0", "b/0", "b/1", "b/ipv6-0"])
    error_message = "Every table of the requester needs a route to every range of the accepter."
  }

  assert {
    condition     = aws_route.requester["a/1"].destination_cidr_block == "100.64.0.0/16" && aws_route.requester["a/ipv6-0"].destination_ipv6_cidr_block == "2001:db8:2::/56" && aws_route.requester["b/0"].route_table_id == "rtb-0123456789abcdef1"
    error_message = "The requester routes must lead to the ranges of the accepter."
  }

  assert {
    condition     = toset(keys(aws_route.accepter)) == toset(["c/0", "c/1", "c/ipv6-0"]) && aws_route.accepter["c/1"].destination_cidr_block == "10.11.0.0/16" && aws_route.accepter["c/ipv6-0"].destination_ipv6_cidr_block == "2001:db8:1::/56"
    error_message = "The accepter routes must lead to the ranges of the requester."
  }

  assert {
    condition     = alltrue([for route in concat(values(aws_route.requester), values(aws_route.accepter)) : route.vpc_peering_connection_id == "pcx-0123456789abcdef0"])
    error_message = "Every route must use the connection."
  }

  assert {
    condition     = aws_vpc_peering_connection.this.region == "us-east-2" && aws_vpc_peering_connection.this.peer_region == "ap-south-1" && aws_vpc_peering_connection_accepter.this[0].region == "ap-south-1" && aws_route.requester["a/0"].region == "us-east-2" && aws_route.accepter["c/0"].region == "ap-south-1" && aws_vpc_peering_connection_options.requester[0].region == "us-east-2" && aws_vpc_peering_connection_options.accepter[0].region == "ap-south-1"
    error_message = "Each side must be managed in its own Region."
  }

  assert {
    condition     = aws_vpc_peering_connection_options.requester[0].requester[0].allow_remote_vpc_dns_resolution && aws_vpc_peering_connection_options.accepter[0].accepter[0].allow_remote_vpc_dns_resolution
    error_message = "DNS resolution must be set on both sides."
  }
}

run "narrow_routes" {
  command = apply

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16"]
      routes = {
        route_table_ids         = { a = "rtb-0123456789abcdef0" }
        destination_cidr_blocks = ["10.20.5.0/24", "10.20.0.0/16"]
      }
    }

    accepter = {
      vpc_id           = "vpc-0123456789abcdef1"
      cidr_blocks      = ["10.20.0.0/16"]
      ipv6_cidr_blocks = ["2001:db8:2::/56"]
      routes = {
        route_table_ids              = { c = "rtb-0123456789abcdef2" }
        destination_cidr_blocks      = []
        destination_ipv6_cidr_blocks = []
      }
    }
  }

  assert {
    condition     = toset(keys(aws_route.requester)) == toset(["a/0", "a/1", "a/ipv6-0"]) && aws_route.requester["a/0"].destination_cidr_block == "10.20.5.0/24"
    error_message = "Written destinations replace the ranges of the other VPC, and IPv6 keeps its default."
  }

  assert {
    condition     = length(aws_route.accepter) == 0
    error_message = "An empty list must give no route."
  }
}

run "ipv6_destination_part" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16"]
      routes = {
        route_table_ids              = { a = "rtb-0123456789abcdef0" }
        destination_ipv6_cidr_blocks = ["2001:db8:2:1::/64"]
      }
    }

    accepter = {
      vpc_id           = "vpc-0123456789abcdef1"
      cidr_blocks      = ["10.20.0.0/16"]
      ipv6_cidr_blocks = ["2001:db8:2::/56"]
    }
  }

  assert {
    condition     = aws_route.requester["a/ipv6-0"].destination_ipv6_cidr_block == "2001:db8:2:1::/64"
    error_message = "A part of an IPv6 range must be accepted."
  }
}

run "by_hand" {
  command = apply

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16"]
      region      = "us-east-2"
      routes      = { route_table_ids = { a = "rtb-0123456789abcdef0" } }
    }

    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      account_id  = "777788889999"
      accept      = false
    }
  }

  assert {
    condition     = length(aws_vpc_peering_connection_accepter.this) + length(aws_vpc_peering_connection_options.requester) + length(aws_vpc_peering_connection_options.accepter) + length(aws_route.accepter) + length(data.aws_caller_identity.accepter) == 0
    error_message = "Nothing may be done on the side of the accepter."
  }

  assert {
    condition     = aws_vpc_peering_connection.this.peer_owner_id == "777788889999" && aws_route.requester["a/0"].vpc_peering_connection_id == "pcx-0123456789abcdef0" && output.id == "pcx-0123456789abcdef0"
    error_message = "The request and the routes of the requester must be made."
  }
}

run "by_hand_region" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      account_id  = "777788889999"
      region      = "eu-central-1"
      accept      = false
    }
  }

  assert {
    condition     = aws_vpc_peering_connection.this.peer_region == "eu-central-1"
    error_message = "A written Region of the accepter must be used."
  }
}

run "by_hand_dns_before_acceptance" {
  command   = apply
  state_key = "by_hand_dns"

  variables {
    dns_resolution = true

    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      account_id  = "777788889999"
      accept      = false
    }
  }

  expect_failures = [aws_vpc_peering_connection_options.requester]
}

run "options_on" {
  command   = apply
  state_key = "toggle"

  variables {
    dns_resolution = true

    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16"]
      routes      = { route_table_ids = { a = "rtb-0123456789abcdef0" } }
    }
  }

  assert {
    condition     = length(aws_route.requester) == 1
    error_message = "One route."
  }
}

run "options_off" {
  command   = apply
  state_key = "toggle"

  assert {
    condition     = length(aws_route.requester) == 0 && aws_vpc_peering_connection_options.requester[0].requester[0].allow_remote_vpc_dns_resolution == false && output.id == "pcx-0123456789abcdef0"
    error_message = "Routes and DNS resolution must go, the connection must stay."
  }
}

run "nulls" {
  command = plan

  variables {
    requester = {
      vpc_id           = "vpc-01234567"
      cidr_blocks      = ["10.10.0.0/16"]
      ipv6_cidr_blocks = null
      region           = null
      routes           = null
    }

    accepter = {
      vpc_id      = "vpc-89abcdef"
      cidr_blocks = ["10.20.0.0/16"]
      account_id  = null
      accept      = null
      routes = {
        route_table_ids              = null
        destination_cidr_blocks      = null
        destination_ipv6_cidr_blocks = null
      }
    }

    tags           = null
    dns_resolution = null
  }

  assert {
    condition     = length(aws_vpc_peering_connection_accepter.this) == 1 && length(aws_route.requester) + length(aws_route.accepter) == 0
    error_message = "null must behave like not set."
  }
}

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%246s", ""), " ", "x")
  }

  assert {
    condition     = length(local.rendered_name) == 255
    error_message = "255 characters must be accepted."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%247s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "name_bad" {
  command = plan

  variables {
    name = "my peer"
  }

  expect_failures = [var.name]
}

run "application_bad" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "environment_bad" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "tags_merge" {
  command = plan

  variables {
    tags = { Team = "network", Name = "other" }
  }

  assert {
    condition     = aws_vpc_peering_connection.this.tags["Team"] == "network" && aws_vpc_peering_connection.this.tags["Name"] == "shop-dev-peer"
    error_message = "Caller tags must be kept and governance tags must win."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "bad!" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_reserved" {
  command = plan

  variables {
    tags = { "AWS:owner" = "v" }
  }

  expect_failures = [var.tags]
}

run "requester_vpc_id_bad" {
  command = plan

  variables {
    requester = {
      vpc_id      = "subnet-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16"]
    }
  }

  expect_failures = [var.requester]
}

run "requester_region_bad" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16"]
      region      = "Ireland"
    }
  }

  expect_failures = [var.requester]
}

run "requester_cidrs_empty" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = []
    }
  }

  expect_failures = [var.requester]
}

run "requester_cidr_not_network" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.1.0/16"]
    }
  }

  expect_failures = [var.requester]
}

run "requester_cidr_twice" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["172.16.0.0/16", "172.16.0.0/16"]
    }
  }

  expect_failures = [var.requester]
}

run "requester_cidr_is_ipv6" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["2001:db8::/56"]
    }
  }

  expect_failures = [var.requester]
}

run "requester_ipv6_is_ipv4" {
  command = plan

  variables {
    requester = {
      vpc_id           = "vpc-0123456789abcdef0"
      cidr_blocks      = ["10.10.0.0/16"]
      ipv6_cidr_blocks = ["192.168.0.0/16"]
    }
  }

  expect_failures = [var.requester]
}

run "requester_route_table_bad" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16"]
      routes      = { route_table_ids = { a = "igw-0123456789abcdef0" } }
    }
  }

  expect_failures = [var.requester]
}

run "requester_route_table_twice" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16"]
      routes      = { route_table_ids = { a = "rtb-0123456789abcdef0", b = "rtb-0123456789abcdef0" } }
    }
  }

  expect_failures = [var.requester]
}

run "accepter_vpc_id_bad" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "subnet-0123456789abcdef0"
      cidr_blocks = ["10.20.0.0/16"]
    }
  }

  expect_failures = [var.accepter]
}

run "accepter_region_bad" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      region      = "Ireland"
    }
  }

  expect_failures = [var.accepter]
}

run "accepter_cidrs_empty" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = []
    }
  }

  expect_failures = [var.accepter]
}

run "accepter_cidr_not_network" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.1.0/16"]
    }
  }

  expect_failures = [var.accepter]
}

run "accepter_cidr_twice" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["172.16.0.0/16", "172.16.0.0/16"]
    }
  }

  expect_failures = [var.accepter]
}

run "accepter_cidr_is_ipv6" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["2001:db8::/56"]
    }
  }

  expect_failures = [var.accepter]
}

run "accepter_ipv6_is_ipv4" {
  command = plan

  variables {
    accepter = {
      vpc_id           = "vpc-0123456789abcdef1"
      cidr_blocks      = ["10.20.0.0/16"]
      ipv6_cidr_blocks = ["192.168.0.0/16"]
    }
  }

  expect_failures = [var.accepter]
}

run "accepter_route_table_bad" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      routes      = { route_table_ids = { a = "igw-0123456789abcdef0" } }
    }
  }

  expect_failures = [var.accepter]
}

run "accepter_route_table_twice" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      routes      = { route_table_ids = { a = "rtb-0123456789abcdef0", b = "rtb-0123456789abcdef0" } }
    }
  }

  expect_failures = [var.accepter]
}

run "same_vpc" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.20.0.0/16"]
    }
  }

  expect_failures = [var.accepter]
}

run "account_id_bad" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      account_id  = "1234"
      accept      = false
    }
  }

  expect_failures = [var.accepter]
}

run "account_id_with_accept" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      account_id  = "777788889999"
    }
  }

  expect_failures = [var.accepter]
}

run "account_id_missing" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      accept      = false
    }
  }

  expect_failures = [var.accepter]
}

run "by_hand_with_routes" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      account_id  = "777788889999"
      accept      = false
      routes      = { route_table_ids = { a = "rtb-0123456789abcdef0" } }
    }
  }

  expect_failures = [var.accepter]
}

run "overlap_equal" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.10.0.0/16"]
    }
  }

  expect_failures = [var.accepter]
}

run "overlap_inside" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.10.128.0/20"]
    }
  }

  expect_failures = [var.accepter]
}

run "overlap_around" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.0.0.0/8"]
    }
  }

  expect_failures = [var.accepter]
}

run "overlap_second_range" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16", "100.64.0.0/16"]
    }

    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16", "100.64.1.0/24"]
    }
  }

  expect_failures = [var.accepter]
}

run "overlap_ipv6" {
  command = plan

  variables {
    requester = {
      vpc_id           = "vpc-0123456789abcdef0"
      cidr_blocks      = ["10.10.0.0/16"]
      ipv6_cidr_blocks = ["2001:db8:1::/56"]
    }

    accepter = {
      vpc_id           = "vpc-0123456789abcdef1"
      cidr_blocks      = ["10.20.0.0/16"]
      ipv6_cidr_blocks = ["2001:db8:1::/64"]
    }
  }

  expect_failures = [var.accepter]
}

run "requester_destination_outside" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16"]
      routes      = { destination_cidr_blocks = ["192.168.0.0/24"] }
    }

    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
    }
  }

  expect_failures = [var.accepter]
}

run "requester_destination_wider" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16"]
      routes      = { destination_cidr_blocks = ["0.0.0.0/0"] }
    }

    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
    }
  }

  expect_failures = [var.accepter]
}

run "requester_destination_twice" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16"]
      routes      = { destination_cidr_blocks = ["10.20.1.0/24", "10.20.1.0/24"] }
    }

    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
    }
  }

  expect_failures = [var.accepter]
}

run "requester_destination_ipv6" {
  command = plan

  variables {
    requester = {
      vpc_id      = "vpc-0123456789abcdef0"
      cidr_blocks = ["10.10.0.0/16"]
      routes      = { destination_ipv6_cidr_blocks = ["::/0"] }
    }

    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
    }
  }

  expect_failures = [var.accepter]
}

run "accepter_destination_outside" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      routes      = { destination_cidr_blocks = ["192.168.0.0/24"] }
    }
  }

  expect_failures = [var.accepter]
}

run "accepter_destination_wider" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      routes      = { destination_cidr_blocks = ["0.0.0.0/0"] }
    }
  }

  expect_failures = [var.accepter]
}

run "accepter_destination_twice" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      routes      = { destination_cidr_blocks = ["10.10.1.0/24", "10.10.1.0/24"] }
    }
  }

  expect_failures = [var.accepter]
}

run "accepter_destination_ipv6" {
  command = plan

  variables {
    accepter = {
      vpc_id      = "vpc-0123456789abcdef1"
      cidr_blocks = ["10.20.0.0/16"]
      routes      = { destination_ipv6_cidr_blocks = ["::/0"] }
    }
  }

  expect_failures = [var.accepter]
}
