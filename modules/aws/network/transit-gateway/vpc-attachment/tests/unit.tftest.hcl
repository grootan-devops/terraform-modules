variables {
  application        = "shop"
  environment        = "dev"
  name               = "main"
  transit_gateway_id = "tgw-0123456789abcdef0"
  vpc_id             = "vpc-0123456789abcdef0"

  subnet_ids = {
    eu-west-1a = "subnet-0123456789abcdef0"
    eu-west-1b = "subnet-0123456789abcdef1"
  }
}

mock_provider "aws" {
  mock_resource "aws_ec2_transit_gateway_vpc_attachment" {
    defaults = {
      id  = "tgw-attach-0123456789abcdef0"
      arn = "arn:aws:ec2:eu-west-1:111122223333:transit-gateway-attachment/tgw-attach-0123456789abcdef0"
    }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this.transit_gateway_id == "tgw-0123456789abcdef0" && aws_ec2_transit_gateway_vpc_attachment.this.vpc_id == "vpc-0123456789abcdef0" && aws_ec2_transit_gateway_vpc_attachment.this.subnet_ids == toset(["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"])
    error_message = "The attachment must connect the VPC in both zones."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this.appliance_mode_support == "disable" && aws_ec2_transit_gateway_vpc_attachment.this.dns_support == "enable" && aws_ec2_transit_gateway_vpc_attachment.this.ipv6_support == "disable" && aws_ec2_transit_gateway_vpc_attachment.this.security_group_referencing_support == "disable"
    error_message = "The options must have the defaults of the README."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-main", ManagedBy = "Terraform" }) && length(aws_route.this) == 0
    error_message = "The attachment must have its tags, and there may be no route."
  }

  assert {
    condition     = output.id == "tgw-attach-0123456789abcdef0" && output.arn == "arn:aws:ec2:eu-west-1:111122223333:transit-gateway-attachment/tgw-attach-0123456789abcdef0"
    error_message = "The outputs must describe the attachment."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "environment_prod_changes_only_the_name" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this.tags["Name"] == "shop-prod-main" && aws_ec2_transit_gateway_vpc_attachment.this.tags["Environment"] == "prod"
    error_message = "The environment must only change the name and the tag."
  }
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "application_space" {
  command = plan

  variables {
    application = "my shop"
  }

  expect_failures = [var.application]
}

run "name_empty" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "name_space" {
  command = plan

  variables {
    name = "my shop"
  }

  expect_failures = [var.name]
}

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%247s", ""), " ", "x")
  }

  assert {
    condition     = length(local.rendered_name) == 256
    error_message = "256 characters must be accepted."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%248s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "tags_merge" {
  command = plan

  variables {
    tags = { Team = "net", Name = "other" }
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-main", ManagedBy = "Terraform", Team = "net" })
    error_message = "The four mandatory tags must win."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    tags = { for number in range(46) : "key-${number}" => "value" }
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_vpc_attachment.this.tags) == 50
    error_message = "46 tags must be accepted."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for number in range(47) : "key-${number}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "a*b" = "x" }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    tags = { a = replace(format("%257s", ""), " ", "x") }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:team" = "x" }
  }

  expect_failures = [var.tags]
}

run "options" {
  command = plan

  variables {
    appliance_mode             = true
    dns_support                = false
    ipv6_support               = true
    security_group_referencing = true
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this.appliance_mode_support == "enable" && aws_ec2_transit_gateway_vpc_attachment.this.dns_support == "disable" && aws_ec2_transit_gateway_vpc_attachment.this.ipv6_support == "enable" && aws_ec2_transit_gateway_vpc_attachment.this.security_group_referencing_support == "enable"
    error_message = "Every option must reach the attachment."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                       = null
    allow_single_zone          = null
    appliance_mode             = null
    dns_support                = null
    ipv6_support               = null
    security_group_referencing = null
    routes                     = { route_table_ids = null, destination_cidr_blocks = null, destination_ipv6_cidr_blocks = null, destination_prefix_list_ids = null }
  }

  assert {
    condition     = length(aws_route.this) == 0 && aws_ec2_transit_gateway_vpc_attachment.this.appliance_mode_support == "disable" && aws_ec2_transit_gateway_vpc_attachment.this.dns_support == "enable"
    error_message = "Null must behave like a value that is not set."
  }
}

run "routes_null" {
  command = plan

  variables {
    routes = null
  }

  assert {
    condition     = length(aws_route.this) == 0
    error_message = "Null must behave like a value that is not set."
  }
}

run "routes" {
  command = apply

  state_key = "routes"

  variables {
    routes = {
      route_table_ids              = { app = "rtb-0123456789abcdef0", data = "rtb-0123456789abcdef1" }
      destination_cidr_blocks      = ["10.0.0.0/8", "192.168.0.0/16"]
      destination_ipv6_cidr_blocks = ["2001:db8::/32"]
      destination_prefix_list_ids  = { offices = "pl-0123456789abcdef0" }
    }
  }

  assert {
    condition     = length(aws_route.this) == 8 && alltrue([for route in values(aws_route.this) : route.transit_gateway_id == "tgw-0123456789abcdef0"])
    error_message = "Every route table must get every destination, through the hub."
  }

  assert {
    condition     = aws_route.this["app/10.0.0.0/8"].route_table_id == "rtb-0123456789abcdef0" && aws_route.this["app/10.0.0.0/8"].destination_cidr_block == "10.0.0.0/8" && aws_route.this["data/192.168.0.0/16"].route_table_id == "rtb-0123456789abcdef1"
    error_message = "IPv4 routes must reach their table."
  }

  assert {
    condition     = aws_route.this["app/2001:db8::/32"].destination_ipv6_cidr_block == "2001:db8::/32" && aws_route.this["data/offices"].destination_prefix_list_id == "pl-0123456789abcdef0"
    error_message = "IPv6 and prefix list routes must reach their table."
  }
}

run "routes_off" {
  command = apply

  state_key = "routes"

  assert {
    condition     = length(aws_route.this) == 0 && output.id == "tgw-attach-0123456789abcdef0"
    error_message = "The routes must go, and the attachment must stay."
  }
}

run "single_zone" {
  command = plan

  variables {
    allow_single_zone = true
    subnet_ids        = { eu-west-1a = "subnet-0123456789abcdef0" }
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_vpc_attachment.this.subnet_ids) == 1
    error_message = "One zone must work when the caller allows it."
  }
}

run "transit_gateway_id_wrong" {
  command = plan

  variables {
    transit_gateway_id = "hub"
  }

  expect_failures = [var.transit_gateway_id]
}

run "vpc_id_wrong" {
  command = plan

  variables {
    vpc_id = "main"
  }

  expect_failures = [var.vpc_id]
}

run "subnet_ids_one_zone" {
  command = plan

  variables {
    subnet_ids = { eu-west-1a = "subnet-0123456789abcdef0" }
  }

  expect_failures = [var.subnet_ids]
}

run "subnet_ids_empty" {
  command = plan

  variables {
    allow_single_zone = true
    subnet_ids        = {}
  }

  expect_failures = [var.subnet_ids]
}

run "subnet_ids_bad_zone" {
  command = plan

  variables {
    subnet_ids = { a = "subnet-0123456789abcdef0", b = "subnet-0123456789abcdef1" }
  }

  expect_failures = [var.subnet_ids]
}

run "subnet_ids_local_zone" {
  command = plan

  variables {
    subnet_ids = { us-west-2a = "subnet-0123456789abcdef0", us-west-2-lax-1a = "subnet-0123456789abcdef1" }
  }

  expect_failures = [var.subnet_ids]
}

run "subnet_ids_bad_id" {
  command = plan

  variables {
    subnet_ids = { eu-west-1a = "subnet-0123456789abcdef0", eu-west-1b = "private" }
  }

  expect_failures = [var.subnet_ids]
}

run "routes_without_destination" {
  command = plan

  variables {
    routes = { route_table_ids = { app = "rtb-0123456789abcdef0" } }
  }

  expect_failures = [var.routes]
}

run "routes_without_table" {
  command = plan

  variables {
    routes = { destination_cidr_blocks = ["10.0.0.0/8"] }
  }

  expect_failures = [var.routes]
}

run "routes_bad_label" {
  command = plan

  variables {
    routes = { route_table_ids = { "app/a" = "rtb-0123456789abcdef0" }, destination_cidr_blocks = ["10.0.0.0/8"] }
  }

  expect_failures = [var.routes]
}

run "routes_bad_prefix_list_label" {
  command = plan

  variables {
    routes = { route_table_ids = { app = "rtb-0123456789abcdef0" }, destination_prefix_list_ids = { "10.0.0.0/8" = "pl-0123456789abcdef0" } }
  }

  expect_failures = [var.routes]
}

run "routes_bad_table" {
  command = plan

  variables {
    routes = { route_table_ids = { app = "main" }, destination_cidr_blocks = ["10.0.0.0/8"] }
  }

  expect_failures = [var.routes]
}

run "routes_bad_range" {
  command = plan

  variables {
    routes = { route_table_ids = { app = "rtb-0123456789abcdef0" }, destination_cidr_blocks = ["10.0.0.1/8"] }
  }

  expect_failures = [var.routes]
}

run "routes_ipv6_in_ipv4" {
  command = plan

  variables {
    routes = { route_table_ids = { app = "rtb-0123456789abcdef0" }, destination_cidr_blocks = ["2001:db8::/32"] }
  }

  expect_failures = [var.routes]
}

run "routes_ipv4_in_ipv6" {
  command = plan

  variables {
    routes = { route_table_ids = { app = "rtb-0123456789abcdef0" }, destination_ipv6_cidr_blocks = ["10.0.0.0/8"] }
  }

  expect_failures = [var.routes]
}

run "routes_bad_prefix_list" {
  command = plan

  variables {
    routes = { route_table_ids = { app = "rtb-0123456789abcdef0" }, destination_prefix_list_ids = { offices = "offices" } }
  }

  expect_failures = [var.routes]
}
