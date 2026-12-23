provider "aws" {}

variables {
  application = "tgw-sbx"
  environment = "dev"
  name        = "spoke"
}

run "setup_hub" {
  state_key = "hub"

  module {
    source = "../hub"
  }

  variables {
    name                       = "spoke-hub"
    security_group_referencing = true
  }
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../vpc"
  }

  variables {
    cidr_block = "10.96.0.0/24"
    encryption = "aws_key"

    subnets = {
      hub = {
        type = "isolated"
        cidr_blocks = {
          "${split(":", run.setup_hub.arn)[3]}a" = "10.96.0.0/28"
          "${split(":", run.setup_hub.arn)[3]}b" = "10.96.0.16/28"
        }
      }
    }
  }
}

run "attachment" {
  variables {
    transit_gateway_id         = run.setup_hub.id
    vpc_id                     = run.setup_vpc.id
    subnet_ids                 = run.setup_vpc.subnet_ids_by_zone["hub"]
    appliance_mode             = true
    security_group_referencing = true

    routes = {
      route_table_ids         = run.setup_vpc.route_table_ids
      destination_cidr_blocks = ["10.0.0.0/8"]
    }
  }

  assert {
    condition     = startswith(output.id, "tgw-attach-") && endswith(output.arn, output.id)
    error_message = "AWS must create the attachment."
  }

  assert {
    condition     = alltrue([for route in values(aws_route.this) : route.state == "active"]) && length(aws_route.this) > 0
    error_message = "AWS must accept the routes to the hub in the same run."
  }
}
