mock_provider "aws" {
  mock_resource "aws_customer_gateway" {
    defaults = {
      id = "cgw-0123456789abcdef0"
    }
  }

  mock_resource "aws_vpn_gateway" {
    defaults = {
      id = "vgw-0123456789abcdef0"
    }
  }

  mock_resource "aws_vpn_connection" {
    defaults = {
      id                            = "vpn-0123456789abcdef0"
      arn                           = "arn:aws:ec2:us-east-1:111122223333:vpn-connection/vpn-0123456789abcdef0"
      transit_gateway_attachment_id = "tgw-attach-0123456789abcdef0"
      tunnel1_address               = "203.0.113.10"
      tunnel2_address               = "203.0.113.20"
    }
  }
}

variables {
  application = "network"
  environment = "prod"
  name        = "office"

  customer_gateway = {
    ip_address = "198.51.100.10"
    bgp_asn    = 65000
  }

  target = {
    vpc_id = "vpc-0123456789abcdef0"
  }
}

run "bgp_when_no_static_routes" {
  command = plan

  assert {
    condition     = aws_vpn_connection.this.static_routes_only == false
    error_message = "With no static routes the connection must use BGP."
  }

  assert {
    condition     = length(aws_vpn_connection_route.this) == 0 && length(aws_vpn_gateway_route_propagation.this) == 0
    error_message = "No static routes and no propagation unless an input lists them."
  }
}

run "static_routes_for_vpc_target" {
  command = plan

  variables {
    routing = {
      static_routes = ["192.168.10.0/24"]
    }
  }

  assert {
    condition     = aws_vpn_connection.this.static_routes_only == true && length(aws_vpn_connection_route.this) == 1
    error_message = "Static routes must set static_routes_only and create one VPN connection route."
  }
}

run "static_routes_for_transit_gateway_target" {
  command = plan

  variables {
    target = {
      transit_gateway_id = "tgw-0123456789abcdef0"
    }

    routing = {
      static_routes                  = ["192.168.10.0/24"]
      transit_gateway_route_table_id = "tgw-rtb-0123456789abcdef0"
    }
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_route.this) == 1 && length(aws_vpn_gateway.this) == 0
    error_message = "A transit gateway target writes static routes to the TGW route table and creates no VPN gateway."
  }
}

run "tunnel_defaults_are_explicit" {
  command = plan

  assert {
    condition     = contains(aws_vpn_connection.this.tunnel1_ike_versions, "ikev2")
    error_message = "IKE version must default to ikev2."
  }
}

run "invalid_both_targets" {
  command = plan

  variables {
    target = {
      transit_gateway_id = "tgw-0123456789abcdef0"
      vpc_id             = "vpc-0123456789abcdef0"
    }
  }

  expect_failures = [var.target]
}

run "invalid_customer_gateway_ip" {
  command = plan

  variables {
    customer_gateway = {
      ip_address = "300.1.1.1"
      bgp_asn    = 65000
    }
  }

  expect_failures = [var.customer_gateway]
}

run "invalid_inside_cidr" {
  command = plan

  variables {
    tunnels = {
      tunnel1 = {
        inside_cidr = "10.0.0.0/30"
      }
    }
  }

  expect_failures = [var.tunnels]
}

run "propagation_must_match_target" {
  command = plan

  variables {
    target = {
      transit_gateway_id = "tgw-0123456789abcdef0"
    }

    routing = {
      propagate_to_vpc_route_table_ids = ["rtb-0123456789abcdef0"]
    }
  }

  expect_failures = [aws_vpn_connection.this]
}

run "aws_generated_preshared_keys_by_default" {
  command = plan

  assert {
    condition     = var.tunnel_preshared_keys.tunnel1 == null && var.tunnel_preshared_keys.tunnel2 == null
    error_message = "With no tunnel_preshared_keys, both keys are left to AWS."
  }
}

run "customer_preshared_keys_are_passed_per_tunnel" {
  command = plan

  variables {
    tunnel_preshared_keys = {
      tunnel1 = "Example_key.tunnel1"
      tunnel2 = "Example_key.tunnel2"
    }
  }

  assert {
    condition     = aws_vpn_connection.this.tunnel1_preshared_key == "Example_key.tunnel1" && aws_vpn_connection.this.tunnel2_preshared_key == "Example_key.tunnel2"
    error_message = "Each customer-provided key must reach its own tunnel."
  }
}

run "customer_preshared_key_for_one_tunnel_only" {
  command = plan

  variables {
    tunnel_preshared_keys = {
      tunnel1 = "Example_key.tunnel1"
    }
  }

  assert {
    condition     = aws_vpn_connection.this.tunnel1_preshared_key == "Example_key.tunnel1"
    error_message = "A key set for tunnel1 alone must reach tunnel1; tunnel2 stays AWS-generated."
  }
}

run "invalid_preshared_key_too_short" {
  command = plan

  variables {
    tunnel_preshared_keys = {
      tunnel1 = "abc1234"
    }
  }

  expect_failures = [var.tunnel_preshared_keys]
}

run "invalid_preshared_key_too_long" {
  command = plan

  variables {
    tunnel_preshared_keys = {
      tunnel2 = "abcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcde"
    }
  }

  expect_failures = [var.tunnel_preshared_keys]
}

run "invalid_preshared_key_characters" {
  command = plan

  variables {
    tunnel_preshared_keys = {
      tunnel1 = "abc-defgh"
    }
  }

  expect_failures = [var.tunnel_preshared_keys]
}

run "invalid_preshared_key_leading_zero" {
  command = plan

  variables {
    tunnel_preshared_keys = {
      tunnel2 = "0abcdefgh"
    }
  }

  expect_failures = [var.tunnel_preshared_keys]
}

run "invalid_application" {
  command = plan

  variables {
    application = "Network_App"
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
    name = "office-"
  }

  expect_failures = [var.name]
}

run "invalid_customer_gateway_bgp_asn" {
  command = plan

  variables {
    customer_gateway = {
      ip_address = "198.51.100.10"
      bgp_asn    = 0
    }
  }

  expect_failures = [var.customer_gateway]
}

run "invalid_transit_gateway_id" {
  command = plan

  variables {
    target = {
      transit_gateway_id = "tgw-XYZ"
    }
  }

  expect_failures = [var.target]
}

run "invalid_vpc_id" {
  command = plan

  variables {
    target = {
      vpc_id = "vpc-XYZ"
    }
  }

  expect_failures = [var.target]
}

run "invalid_static_route" {
  command = plan

  variables {
    routing = {
      static_routes = ["192.168.10.1/24"]
    }
  }

  expect_failures = [var.routing]
}

run "invalid_transit_gateway_route_table_id" {
  command = plan

  variables {
    target = {
      transit_gateway_id = "tgw-0123456789abcdef0"
    }

    routing = {
      transit_gateway_route_table_id = "rtb-0123456789abcdef0"
    }
  }

  expect_failures = [var.routing]
}

run "invalid_ike_version" {
  command = plan

  variables {
    tunnels = {
      tunnel2 = {
        ike_versions = ["ikev3"]
      }
    }
  }

  expect_failures = [var.tunnels]
}
