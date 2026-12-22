mock_provider "aws" {
  mock_resource "aws_ec2_transit_gateway" {
    defaults = {
      id  = "tgw-0123456789abcdef0"
      arn = "arn:aws:ec2:us-east-1:111122223333:transit-gateway/tgw-0123456789abcdef0"
    }
  }

  mock_resource "aws_ec2_transit_gateway_vpc_attachment" {
    defaults = {
      id = "tgw-attach-0123456789abcdef0"
    }
  }

  mock_resource "aws_ec2_transit_gateway_route_table" {
    defaults = {
      id = "tgw-rtb-0123456789abcdef0"
    }
  }

  mock_resource "aws_ram_resource_share" {
    defaults = {
      arn = "arn:aws:ram:us-east-1:111122223333:resource-share/0123456789abcdef0"
    }
  }
}

variables {
  application = "network"
  environment = "dev"
  name        = "hub"

  route_tables = {
    prod   = {}
    shared = {}
  }

  vpc_attachments = {
    app = {
      vpc_id       = "vpc-0123456789abcdef0"
      subnet_ids   = ["subnet-0123456789abcdef0"]
      route_table  = "prod"
      propagate_to = ["shared"]
    }
  }

  routes = {
    app-network = {
      route_table            = "prod"
      destination_cidr_block = "10.0.0.0/16"
      vpc_attachment         = "app"
    }
  }
}

run "default_route_table_association_and_propagation_disabled" {
  command = plan

  assert {
    condition     = aws_ec2_transit_gateway.this.default_route_table_association == "disable"
    error_message = "The default route table association must be disabled."
  }

  assert {
    condition     = aws_ec2_transit_gateway.this.default_route_table_propagation == "disable"
    error_message = "The default route table propagation must be disabled."
  }
}

run "route_tables_are_keyed_and_named" {
  command = plan

  assert {
    condition     = aws_ec2_transit_gateway_route_table.this["prod"].tags["Name"] == "network-dev-hub-prod"
    error_message = "Route table Name must be <rendered name>-<key>."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route_table_association.this["app"].transit_gateway_route_table_id != null
    error_message = "The app attachment must be associated with the prod route table."
  }
}

run "ram_share_is_off_by_default" {
  command = plan

  assert {
    condition     = length(aws_ram_resource_share.this) == 0
    error_message = "No RAM share must be created when ram.create is false."
  }
}

run "ram_share_with_organization" {
  command = plan

  variables {
    ram = {
      create     = true
      principals = ["arn:aws:organizations::111122223333:organization/o-exampleorgid"]
    }
  }

  assert {
    condition     = length(aws_ram_resource_share.this) == 1 && length(aws_ram_principal_association.this) == 1
    error_message = "ram.create with one principal must create one share and one principal association."
  }
}

run "invalid_environment" {
  command = plan

  variables {
    environment = "sandbox"
  }

  expect_failures = [var.environment]
}

run "invalid_route_target_none" {
  command = plan

  variables {
    routes = {
      bad = {
        route_table            = "prod"
        destination_cidr_block = "10.9.0.0/16"
      }
    }
  }

  expect_failures = [var.routes]
}

run "invalid_route_target_both" {
  command = plan

  variables {
    routes = {
      bad = {
        route_table            = "prod"
        destination_cidr_block = "10.9.0.0/16"
        vpc_attachment         = "app"
        blackhole              = true
      }
    }
  }

  expect_failures = [var.routes]
}

run "invalid_non_canonical_cidr" {
  command = plan

  variables {
    routes = {
      bad = {
        route_table            = "prod"
        destination_cidr_block = "10.9.5.3/16"
        vpc_attachment         = "app"
      }
    }
  }

  expect_failures = [var.routes]
}

run "invalid_principal" {
  command = plan

  variables {
    ram = {
      create     = true
      principals = ["not-an-account"]
    }
  }

  expect_failures = [var.ram]
}

run "invalid_principals_without_share" {
  command = plan

  variables {
    ram = {
      principals = ["111122223333"]
    }
  }

  expect_failures = [var.ram]
}
