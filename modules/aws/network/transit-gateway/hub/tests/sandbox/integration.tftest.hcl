provider "aws" {}

variables {
  application                = "tgw-sbx"
  environment                = "dev"
  name                       = "hub"
  amazon_side_asn            = 64520
  security_group_referencing = true
  cidr_blocks                = ["10.98.0.0/24"]
  route_tables               = ["spokes", "shared"]
  encryption                 = "aws_key"

  flow_logs = {
    create            = true
    retention_in_days = 1
  }

  alarms = {
    create     = true
    thresholds = { packets_dropped_no_route = 1000 }
  }
}

run "hub" {
  assert {
    condition     = startswith(output.id, "tgw-") && output.asn == 64520 && alltrue([for id in values(output.route_table_ids) : startswith(id, "tgw-rtb-")])
    error_message = "AWS must create the hub and its route tables."
  }

  assert {
    condition     = startswith(aws_flow_log.this[0].id, "fl-") && can(regex(":alarm:tgw-sbx-dev-hub-packets_dropped_no_route$", output.alarm_arns["packets_dropped_no_route"]))
    error_message = "AWS must accept the flow log with its role, and the alarm."
  }
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../vpc"
  }

  variables {
    name       = "spoke"
    cidr_block = "10.99.0.0/24"
    alarms     = {}
    flow_logs  = {}

    subnets = {
      hub = {
        type = "isolated"
        cidr_blocks = {
          "${split(":", run.hub.arn)[3]}a" = "10.99.0.0/28"
          "${split(":", run.hub.arn)[3]}b" = "10.99.0.16/28"
        }
      }
    }
  }
}

run "setup_attachment" {
  state_key = "attachment"

  module {
    source = "../vpc-attachment"
  }

  variables {
    name               = "spoke"
    transit_gateway_id = run.hub.id
    vpc_id             = run.setup_vpc.id
    subnet_ids         = run.setup_vpc.subnet_ids_by_zone["hub"]
  }
}

run "setup_second_hub" {
  state_key = "second"

  module {
    source = "../hub"
  }

  variables {
    name                       = "second"
    amazon_side_asn            = 64521
    security_group_referencing = false
    cidr_blocks                = []
    route_tables               = []
    flow_logs                  = {}
    alarms                     = {}

    peerings = {
      main = {
        transit_gateway_id = run.hub.id
        region             = split(":", run.hub.arn)[3]
      }
    }
  }
}

run "connect" {
  variables {
    attachments = {
      spoke = {
        id           = run.setup_attachment.id
        route_table  = "spokes"
        propagate_to = ["shared"]
      }

      second = {
        id          = run.setup_second_hub.peering_attachment_ids["main"]
        type        = "peering"
        accept      = true
        route_table = "shared"
      }
    }

    routes = {
      second  = { route_table = "spokes", cidr_block = "10.97.0.0/16", attachment = "second" }
      ipv6    = { route_table = "spokes", cidr_block = "2001:db8::/32", attachment = "second" }
      blocked = { route_table = "shared", cidr_block = "192.168.0.0/16", blackhole = true }
    }

    metering = {
      create                = true
      middlebox_attachments = ["spoke"]

      rules = {
        ports  = { number = 100, charge = "transit-gateway-owner", source_attachment = "spoke", destination_type = "peering", destination_cidr_block = "10.97.0.0/16", destination_ports = "443", protocol = 6 }
        ranges = { number = 200, charge = "destination-attachment-owner", source_type = "peering", source_ports = "1024-65535", protocol = 6 }
      }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway_route_table_association.this["spoke"].resource_type == "vpc" && aws_ec2_transit_gateway_route_table_association.this["second"].resource_type == "peering"
    error_message = "AWS must connect both attachments to their route tables."
  }

  assert {
    condition     = output.accepted_attachment_ids["second"] == run.setup_second_hub.peering_attachment_ids["main"]
    error_message = "AWS must accept the peering."
  }

  assert {
    condition     = startswith(aws_ec2_transit_gateway_metering_policy.this[0].transit_gateway_metering_policy_id, "tgw-mp-")
    error_message = "AWS must create the metering policy."
  }
}

run "release_attachments" {
  assert {
    condition     = length(aws_ec2_transit_gateway_peering_attachment_accepter.this) == 0
    error_message = "The accepted peering must go with its entry."
  }
}

run "attachment_is_still_there" {
  state_key = "attachment"

  module {
    source = "../vpc-attachment"
  }

  variables {
    name               = "spoke"
    transit_gateway_id = run.hub.id
    vpc_id             = run.setup_vpc.id
    subnet_ids         = run.setup_vpc.subnet_ids_by_zone["hub"]
  }

  assert {
    condition     = output.id == run.setup_attachment.id
    error_message = "The hub must not delete the attachment of a VPC."
  }
}

run "peering_is_gone" {
  state_key = "second"

  module {
    source = "../hub"
  }

  variables {
    name                       = "second"
    amazon_side_asn            = 64521
    security_group_referencing = false
    cidr_blocks                = []
    route_tables               = []
    flow_logs                  = {}
    alarms                     = {}

    peerings = {
      main = {
        transit_gateway_id = run.hub.id
        region             = split(":", run.hub.arn)[3]
      }
    }
  }

  assert {
    condition     = output.peering_attachment_ids["main"] != run.setup_second_hub.peering_attachment_ids["main"]
    error_message = "The hub must delete a peering that it accepted, so that the other hub has to ask again."
  }
}
