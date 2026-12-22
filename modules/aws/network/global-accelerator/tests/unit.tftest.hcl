# Unit tests: mock provider only, no AWS access. Account 111122223333, provider Region us-west-2.

mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLE"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-west-2"
    }
  }

  mock_resource "aws_globalaccelerator_accelerator" {
    defaults = {
      arn                 = "arn:aws:globalaccelerator::111122223333:accelerator/1234abcd-abcd-1234-abcd-1234abcdefgh"
      id                  = "arn:aws:globalaccelerator::111122223333:accelerator/1234abcd-abcd-1234-abcd-1234abcdefgh"
      dns_name            = "a1234567890abcdef.awsglobalaccelerator.com"
      dual_stack_dns_name = ""
      hosted_zone_id      = "Z2BJ6XQ5FK7U4H"
      ip_sets = [
        { ip_family = "IPv4", ip_addresses = ["192.0.2.10", "198.51.100.10"] },
      ]
    }
  }

  mock_resource "aws_globalaccelerator_listener" {
    defaults = {
      arn = "arn:aws:globalaccelerator::111122223333:accelerator/1234abcd-abcd-1234-abcd-1234abcdefgh/listener/0123vxyz"
    }
  }

  mock_resource "aws_globalaccelerator_endpoint_group" {
    defaults = {
      arn = "arn:aws:globalaccelerator::111122223333:accelerator/1234abcd-abcd-1234-abcd-1234abcdefgh/listener/0123vxyz/endpoint-group/098765zyxwvu"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-west-2:111122223333:alarm:mock"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "edge"

  flow_logs = {
    s3_bucket = "shop-dev-ga-flow-logs"
  }

  listeners = {
    web = {
      protocol    = "TCP"
      port_ranges = [{ from_port = 443, to_port = 443 }]
      endpoint_groups = {
        "us-east-1" = {
          endpoints = {
            alb = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-dev-web/0123456789abcdef" }
          }
        }
      }
    }
  }
}

# ---------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = aws_globalaccelerator_accelerator.this.name == "shop-dev-edge"
    error_message = "The accelerator name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_globalaccelerator_accelerator.this.enabled && aws_globalaccelerator_accelerator.this.ip_address_type == "IPV4"
    error_message = "The accelerator must default to enabled and IPV4."
  }

  assert {
    condition     = aws_globalaccelerator_accelerator.this.ip_addresses == null || length(coalesce(aws_globalaccelerator_accelerator.this.ip_addresses, [])) == 0
    error_message = "No BYOIP addresses are set by default."
  }

  assert {
    condition = (
      aws_globalaccelerator_accelerator.this.attributes[0].flow_logs_enabled &&
      aws_globalaccelerator_accelerator.this.attributes[0].flow_logs_s3_bucket == "shop-dev-ga-flow-logs" &&
      aws_globalaccelerator_accelerator.this.attributes[0].flow_logs_s3_prefix == "shop-dev-edge"
    )
    error_message = "Flow logs must be on by default, to the given bucket, with the rendered name as prefix."
  }

  assert {
    condition = aws_globalaccelerator_accelerator.this.tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-edge"
      ManagedBy   = "Terraform"
    })
    error_message = "The accelerator must carry exactly the four mandatory tags by default."
  }

  assert {
    condition     = aws_globalaccelerator_listener.this["web"].protocol == "TCP" && aws_globalaccelerator_listener.this["web"].client_affinity == "NONE"
    error_message = "The listener must use the given protocol and default client affinity NONE."
  }

  assert {
    condition     = aws_globalaccelerator_endpoint_group.this["web/us-east-1"].endpoint_group_region == "us-east-1"
    error_message = "The endpoint group must be in the Region it is keyed by."
  }

  assert {
    condition = (
      aws_globalaccelerator_endpoint_group.this["web/us-east-1"].health_check_protocol == "TCP" &&
      aws_globalaccelerator_endpoint_group.this["web/us-east-1"].health_check_interval_seconds == 30 &&
      aws_globalaccelerator_endpoint_group.this["web/us-east-1"].threshold_count == 3 &&
      aws_globalaccelerator_endpoint_group.this["web/us-east-1"].traffic_dial_percentage == 100
    )
    error_message = "Health check and traffic dial defaults must match the AWS defaults (TCP, 30 s, 3, 100 %)."
  }

  assert {
    condition     = local.endpoint_groups["web/us-east-1"].health_check.path == null
    error_message = "No health check path is sent for a TCP health check."
  }

  assert {
    condition = anytrue([
      for e in aws_globalaccelerator_endpoint_group.this["web/us-east-1"].endpoint_configuration :
      e.endpoint_id == "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-dev-web/0123456789abcdef" && e.weight == 128
    ])
    error_message = "A load balancer endpoint ID is its ARN, with the AWS default weight 128."
  }

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "Alarms must be off by default."
  }

  assert {
    condition     = strcontains(output.flow_logs_bucket_policy_json, "arn:aws:s3:::shop-dev-ga-flow-logs/shop-dev-edge/AWSLogs/111122223333/*")
    error_message = "The flow log bucket policy must scope writes to the prefix and account."
  }

  assert {
    condition     = output.id == "1234abcd-abcd-1234-abcd-1234abcdefgh" && output.endpoint == output.dns_name
    error_message = "id must be the accelerator ID and endpoint the DNS name."
  }

  assert {
    condition     = keys(output.listener_arns) == ["web"] && keys(output.endpoint_group_arns) == ["web/us-east-1"]
    error_message = "Listener and endpoint group ARN maps must use the listener key and <listener>/<region>."
  }

  assert {
    condition     = output.ip_sets[0].ip_family == "IPv4" && length(output.ip_sets[0].ip_addresses) == 2
    error_message = "ip_sets must expose the accelerator's static IP set."
  }
}

run "complete" {
  command = plan

  variables {
    accelerator = {
      ip_addresses = ["192.0.2.10", "198.51.100.10"]
    }
    flow_logs = {
      s3_bucket = "shop-prod-ga-flow-logs"
      s3_prefix = "global-accelerator/edge"
    }
    tags = { CostCentre = "1234", Name = "ignored" }
    listeners = {
      web = {
        protocol        = "TCP"
        client_affinity = "SOURCE_IP"
        port_ranges     = [{ from_port = 80, to_port = 80 }, { from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            endpoints = {
              alb = {
                arn                            = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-prod-web/0123456789abcdef"
                weight                         = 200
                client_ip_preservation_enabled = true
              }
              nlb = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/net/shop-prod-nlb/fedcba9876543210", weight = 55 }
            }
            port_overrides = [{ listener_port = 443, endpoint_port = 8443 }]
          }
          "eu-west-1" = {
            traffic_dial_percentage = 50
            endpoints = {
              app = { arn = "arn:aws:ec2:eu-west-1:111122223333:instance/i-0123456789abcdef0" }
            }
            health_check = {
              protocol         = "HTTP"
              port             = 8080
              path             = "/healthz"
              interval_seconds = 10
              threshold_count  = 2
            }
          }
        }
      }
      game = {
        protocol    = "UDP"
        port_ranges = [{ from_port = 3000, to_port = 3010 }]
        endpoint_groups = {
          "ap-southeast-2" = {
            endpoints = {
              eip = { arn = "arn:aws:ec2:ap-southeast-2:111122223333:elastic-ip/eipalloc-0123456789abcdef0", weight = 0 }
            }
          }
        }
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-west-2:111122223333:ops"
      disabled      = ["tcp_aga_resets"]
      thresholds    = { unhealthy_endpoints = 2 }
    }
  }

  assert {
    condition     = aws_globalaccelerator_accelerator.this.ip_addresses == tolist(["192.0.2.10", "198.51.100.10"])
    error_message = "BYOIP addresses must pass through."
  }

  assert {
    condition     = aws_globalaccelerator_accelerator.this.attributes[0].flow_logs_s3_prefix == "global-accelerator/edge"
    error_message = "A caller prefix must replace the default prefix."
  }

  assert {
    condition     = aws_globalaccelerator_accelerator.this.tags["Name"] == "shop-dev-edge"
    error_message = "A caller tag must not overwrite the mandatory Name tag."
  }

  assert {
    condition     = aws_globalaccelerator_accelerator.this.tags["CostCentre"] == "1234"
    error_message = "Caller tags must be applied."
  }

  assert {
    condition     = aws_globalaccelerator_listener.this["web"].client_affinity == "SOURCE_IP" && length(aws_globalaccelerator_listener.this["web"].port_range) == 2
    error_message = "Client affinity and both port ranges must pass through."
  }

  assert {
    condition     = aws_globalaccelerator_listener.this["game"].protocol == "UDP"
    error_message = "The UDP listener must be created."
  }

  assert {
    condition     = toset([for e in aws_globalaccelerator_endpoint_group.this["web/eu-west-1"].endpoint_configuration : e.endpoint_id]) == toset(["i-0123456789abcdef0"])
    error_message = "An EC2 instance endpoint ID must be the instance ID from its ARN."
  }

  assert {
    condition     = toset([for e in aws_globalaccelerator_endpoint_group.this["game/ap-southeast-2"].endpoint_configuration : e.endpoint_id]) == toset(["eipalloc-0123456789abcdef0"])
    error_message = "An Elastic IP endpoint ID must be the allocation ID from its ARN."
  }

  assert {
    condition = anytrue([
      for e in aws_globalaccelerator_endpoint_group.this["web/us-east-1"].endpoint_configuration :
      e.weight == 200 && e.client_ip_preservation_enabled == true
    ])
    error_message = "Endpoint weight and client IP preservation must pass through."
  }

  assert {
    condition = (
      aws_globalaccelerator_endpoint_group.this["web/eu-west-1"].health_check_protocol == "HTTP" &&
      aws_globalaccelerator_endpoint_group.this["web/eu-west-1"].health_check_port == 8080 &&
      aws_globalaccelerator_endpoint_group.this["web/eu-west-1"].health_check_path == "/healthz" &&
      aws_globalaccelerator_endpoint_group.this["web/eu-west-1"].health_check_interval_seconds == 10 &&
      aws_globalaccelerator_endpoint_group.this["web/eu-west-1"].threshold_count == 2 &&
      aws_globalaccelerator_endpoint_group.this["web/eu-west-1"].traffic_dial_percentage == 50
    )
    error_message = "Health check settings and the traffic dial must pass through."
  }

  assert {
    condition = anytrue([
      for o in aws_globalaccelerator_endpoint_group.this["web/us-east-1"].port_override :
      o.listener_port == 443 && o.endpoint_port == 8443
    ])
    error_message = "Port overrides must pass through."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["unhealthy_endpoints", "no_healthy_endpoints"])
    error_message = "IPV4 alarms are unhealthy_endpoints, no_healthy_endpoints and tcp_aga_resets, minus disabled keys."
  }

  assert {
    condition     = module.alarms.alarm_names["unhealthy_endpoints"] == "shop-dev-edge-unhealthy_endpoints"
    error_message = "Alarm names must follow the alarm module's naming."
  }

  assert {
    condition     = keys(output.endpoint_group_arns) == ["game/ap-southeast-2", "web/eu-west-1", "web/us-east-1"]
    error_message = "One endpoint group per listener and Region."
  }
}

run "alarm_threshold_and_dimension" {
  command = plan

  variables {
    alarms = {
      create     = true
      thresholds = { unhealthy_endpoints = 2 }
    }
  }

  assert {
    condition     = local.alarms["unhealthy_endpoints"].threshold == 2 && local.alarms["tcp_aga_resets"].threshold == 100
    error_message = "A threshold override must replace only its key's default."
  }

  assert {
    condition     = local.alarms["no_healthy_endpoints"].dimensions == { Accelerator = "1234abcd-abcd-1234-abcd-1234abcdefgh" }
    error_message = "Alarms must use the accelerator ID as the Accelerator dimension."
  }

  assert {
    condition     = alltrue([for a in values(local.alarms) : a.namespace == "AWS/GlobalAccelerator"])
    error_message = "Alarms must use the AWS/GlobalAccelerator namespace."
  }
}

run "dual_stack_adds_alarm" {
  command = plan

  variables {
    accelerator = { ip_address_type = "DUAL_STACK" }
    alarms      = { create = true }
  }

  assert {
    condition     = aws_globalaccelerator_accelerator.this.ip_address_type == "DUAL_STACK"
    error_message = "ip_address_type must pass through."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["unhealthy_endpoints", "no_healthy_endpoints", "tcp_aga_resets", "flows_dropped_no_endpoint"])
    error_message = "A dual-stack accelerator adds the flows_dropped_no_endpoint alarm."
  }
}

run "flow_logs_opt_out" {
  command = plan

  variables {
    flow_logs = { enabled = false }
  }

  assert {
    condition     = !aws_globalaccelerator_accelerator.this.attributes[0].flow_logs_enabled
    error_message = "flow_logs.enabled = false must turn flow logs off."
  }

  assert {
    condition     = output.flow_logs_bucket_policy_json == null
    error_message = "No bucket policy when flow logs are off."
  }
}

run "cross_account_endpoint_with_attachment" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            endpoints = {
              alb = {
                arn            = "arn:aws:elasticloadbalancing:us-east-1:444455556666:loadbalancer/app/shared-web/0123456789abcdef"
                attachment_arn = "arn:aws:globalaccelerator::444455556666:attachment/1234abcd-abcd-1234-abcd-1234abcdefgh"
              }
            }
          }
        }
      }
    }
  }

  assert {
    condition     = anytrue([for e in aws_globalaccelerator_endpoint_group.this["web/us-east-1"].endpoint_configuration : e.attachment_arn == "arn:aws:globalaccelerator::444455556666:attachment/1234abcd-abcd-1234-abcd-1234abcdefgh"])
    error_message = "attachment_arn must pass through for a cross-account endpoint."
  }
}

run "tcp_and_udp_share_a_port" {
  command = plan

  variables {
    listeners = {
      dns_tcp = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 53, to_port = 53 }]
        endpoint_groups = { "us-east-1" = {} }
      }
      dns_udp = {
        protocol        = "UDP"
        port_ranges     = [{ from_port = 53, to_port = 53 }]
        endpoint_groups = { "us-east-1" = {} }
      }
    }
  }

  assert {
    condition     = length(aws_globalaccelerator_listener.this) == 2 && length(aws_globalaccelerator_endpoint_group.this) == 2
    error_message = "A TCP and a UDP listener may use the same port."
  }
}

run "tags_at_cap" {
  command = plan

  variables {
    tags = { for i in range(42) : "k${i}" => "v" }
  }

  assert {
    condition     = length(aws_globalaccelerator_accelerator.this.tags) == 46
    error_message = "42 caller tags plus the 4 mandatory tags (46) must be accepted."
  }
}

# ---------------------------------------------------------------------------
# Preconditions
# ---------------------------------------------------------------------------

run "provider_not_in_us_west_2" {
  command = plan

  override_data {
    target = data.aws_region.current
    values = { region = "eu-west-1" }
  }

  expect_failures = [aws_globalaccelerator_accelerator.this]
}

run "cross_account_endpoint_without_attachment" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            endpoints = {
              alb = { arn = "arn:aws:elasticloadbalancing:us-east-1:444455556666:loadbalancer/app/shared-web/0123456789abcdef" }
            }
          }
        }
      }
    }
  }

  expect_failures = [aws_globalaccelerator_endpoint_group.this["web/us-east-1"]]
}

# ---------------------------------------------------------------------------
# Negative runs: one per validation block (standard 08 section 8.9)
# ---------------------------------------------------------------------------

run "invalid_application" {
  command = plan

  variables {
    application = "-shop"
  }

  expect_failures = [var.application]
}

run "invalid_environment" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "invalid_name" {
  command = plan

  variables {
    name = "edge_1"
  }

  expect_failures = [var.name]
}

run "rendered_name_too_long" {
  command = plan

  variables {
    name = "a-very-long-accelerator-name-that-breaks-the-limit-of-64"
  }

  expect_failures = [var.name]
}

run "tags_over_cap" {
  command = plan

  variables {
    tags = { for i in range(43) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:owner" = "x" }
  }

  expect_failures = [var.tags]
}

run "tags_value_too_long" {
  command = plan

  variables {
    tags = { owner = join("", [for i in range(257) : "x"]) }
  }

  expect_failures = [var.tags]
}

run "invalid_ip_address_type" {
  command = plan

  variables {
    accelerator = { ip_address_type = "IPV6" }
  }

  expect_failures = [var.accelerator]
}

run "invalid_byoip_addresses" {
  command = plan

  variables {
    accelerator = { ip_addresses = ["192.0.2.10", "198.51.100.10", "203.0.113.10"] }
  }

  expect_failures = [var.accelerator]
}

run "flow_logs_on_without_bucket" {
  command = plan

  variables {
    flow_logs = {}
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_bucket_arn_rejected" {
  command = plan

  variables {
    flow_logs = { s3_bucket = "arn:aws:s3:::shop-dev-ga-flow-logs" }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_prefix_trailing_slash" {
  command = plan

  variables {
    flow_logs = { s3_bucket = "shop-dev-ga-flow-logs", s3_prefix = "edge/" }
  }

  expect_failures = [var.flow_logs]
}

run "too_many_listeners" {
  command = plan

  variables {
    listeners = {
      for i in range(11) : "l${i}" => {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 1000 + i, to_port = 1000 + i }]
        endpoint_groups = { "us-east-1" = {} }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "invalid_listener_key" {
  command = plan

  variables {
    listeners = {
      Web = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = { "us-east-1" = {} }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "invalid_protocol" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "HTTP"
        port_ranges     = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = { "us-east-1" = {} }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "invalid_client_affinity" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        client_affinity = "SOURCE_PORT"
        port_ranges     = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = { "us-east-1" = {} }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "too_many_port_ranges" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        port_ranges     = [for i in range(11) : { from_port = 1000 + i, to_port = 1000 + i }]
        endpoint_groups = { "us-east-1" = {} }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "port_out_of_range" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 0, to_port = 0 }]
        endpoint_groups = { "us-east-1" = {} }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "from_port_above_to_port" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 444, to_port = 443 }]
        endpoint_groups = { "us-east-1" = {} }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "overlapping_port_ranges_same_protocol" {
  command = plan

  variables {
    listeners = {
      a = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 400, to_port = 500 }]
        endpoint_groups = { "us-east-1" = {} }
      }
      b = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = { "us-east-1" = {} }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "listener_without_endpoint_group" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {}
      }
    }
  }

  expect_failures = [var.listeners]
}

run "too_many_endpoint_groups" {
  command = plan

  variables {
    listeners = {
      for i in range(5) : "l${i}" => {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 1000 + i, to_port = 1000 + i }]
        endpoint_groups = { for j in range(9) : "us-east-${j + 1}" => {} }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "endpoint_group_key_not_region" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = { primary = {} }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "too_many_endpoints" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            endpoints = { for i in range(11) : "i${i}" => { arn = format("arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcde%02d", i) } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "endpoint_arn_not_supported" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            endpoints = { gwlb = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/gwy/shop-gwlb/0123456789abcdef" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "endpoint_in_other_region" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            endpoints = { alb = { arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/0123456789abcdef" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "duplicate_endpoint_arn" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            endpoints = {
              a = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-dev-web/0123456789abcdef" }
              b = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-dev-web/0123456789abcdef" }
            }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "endpoint_weight_out_of_range" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            endpoints = { alb = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-dev-web/0123456789abcdef", weight = 256 } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "client_ip_preservation_on_eip" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            endpoints = { eip = { arn = "arn:aws:ec2:us-east-1:111122223333:elastic-ip/eipalloc-0123456789abcdef0", client_ip_preservation_enabled = true } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "dual_stack_with_eip" {
  command = plan

  variables {
    accelerator = { ip_address_type = "DUAL_STACK" }
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            endpoints = { eip = { arn = "arn:aws:ec2:us-east-1:111122223333:elastic-ip/eipalloc-0123456789abcdef0" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "invalid_attachment_arn" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            endpoints = {
              alb = {
                arn            = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-dev-web/0123456789abcdef"
                attachment_arn = "arn:aws:ram:us-east-1:444455556666:resource-share/abc"
              }
            }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "invalid_health_check_protocol" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = { "us-east-1" = { health_check = { protocol = "UDP" } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "health_check_port_out_of_range" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = { "us-east-1" = { health_check = { port = 65536 } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "health_check_interval_not_allowed" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = { "us-east-1" = { health_check = { interval_seconds = 20 } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "health_check_threshold_out_of_range" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = { "us-east-1" = { health_check = { threshold_count = 11 } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "health_check_path_with_tcp" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = { "us-east-1" = { health_check = { path = "/healthz" } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "traffic_dial_out_of_range" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = { "us-east-1" = { traffic_dial_percentage = 101 } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "port_override_repeats_listener_port" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            port_overrides = [{ listener_port = 443, endpoint_port = 8443 }, { listener_port = 443, endpoint_port = 9443 }]
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "port_override_listener_port_outside_ranges" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            port_overrides = [{ listener_port = 80, endpoint_port = 8080 }]
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "port_override_endpoint_port_in_listener_range" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            port_overrides = [{ listener_port = 443, endpoint_port = 8443 }]
          }
        }
      }
      alt = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 8443, to_port = 8443 }]
        endpoint_groups = { "us-east-1" = {} }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "port_override_endpoint_port_reused" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "TCP"
        port_ranges = [{ from_port = 80, to_port = 80 }, { from_port = 443, to_port = 443 }]
        endpoint_groups = {
          "us-east-1" = {
            port_overrides = [{ listener_port = 443, endpoint_port = 8443 }]
          }
          "eu-west-1" = {
            port_overrides = [{ listener_port = 80, endpoint_port = 8443 }]
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "alarm_topic_outside_us_west_2" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" }
  }

  expect_failures = [var.alarms]
}

run "alarm_unknown_disabled_key" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["unhealthy_hosts"] }
  }

  expect_failures = [var.alarms]
}

run "alarm_unknown_threshold_key" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { new_flow_count = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarm_negative_threshold" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { tcp_aga_resets = -1 } }
  }

  expect_failures = [var.alarms]
}
