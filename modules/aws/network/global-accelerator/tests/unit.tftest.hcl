variables {
  application = "shop"
  environment = "dev"
  name        = "edge"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_resource "aws_globalaccelerator_accelerator" {
    defaults = {
      arn                 = "arn:aws:globalaccelerator::111122223333:accelerator/acc-1"
      id                  = "arn:aws:globalaccelerator::111122223333:accelerator/acc-1"
      dns_name            = "a123.awsglobalaccelerator.com"
      dual_stack_dns_name = ""
      hosted_zone_id      = "Z2BJ6XQ5FK7U4H"
    }
  }

  mock_resource "aws_globalaccelerator_listener" {
    defaults = {
      arn = "arn:aws:globalaccelerator::111122223333:accelerator/acc-1/listener/lis-1"
      id  = "arn:aws:globalaccelerator::111122223333:accelerator/acc-1/listener/lis-1"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-west-2:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_globalaccelerator_accelerator.this.name == "shop-dev-edge" && aws_globalaccelerator_accelerator.this.enabled && aws_globalaccelerator_accelerator.this.ip_address_type == "IPV4"
    error_message = "An enabled IPv4 accelerator with the rendered name is expected."
  }

  assert {
    condition     = !aws_globalaccelerator_accelerator.this.attributes[0].flow_logs_enabled && length(output.flow_logs_bucket_policy_statements) == 0
    error_message = "Flow logs must be off by default."
  }

  assert {
    condition     = length(aws_globalaccelerator_listener.this) + length(aws_globalaccelerator_endpoint_group.this) + length(aws_cloudwatch_metric_alarm.this) == 0 && length(output.alarm_arns) == 0
    error_message = "No listener, group or alarm may exist by default."
  }

  assert {
    condition     = aws_globalaccelerator_accelerator.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-edge", ManagedBy = "Terraform" })
    error_message = "The governance tags are expected."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "application_underscore" {
  command = plan

  variables {
    application = "my_shop"
  }

  expect_failures = [var.application]
}

run "name_ends_with_hyphen" {
  command = plan

  variables {
    name = "edge-"
  }

  expect_failures = [var.name]
}

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%55s", ""), " ", "x")
  }

  assert {
    condition     = length(aws_globalaccelerator_accelerator.this.name) == 64
    error_message = "64 characters must be accepted."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%56s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "tags_merge" {
  command = plan

  variables {
    tags = { Team = "net", Name = "other" }
  }

  assert {
    condition     = aws_globalaccelerator_accelerator.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-edge", ManagedBy = "Terraform", Team = "net" })
    error_message = "Caller tags stay and governance tags win."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_reserved_prefix" {
  command = plan

  variables {
    tags = { "aws:team" = "net" }
  }

  expect_failures = [var.tags]
}

run "disabled_accelerator" {
  command = plan

  variables {
    enabled = false
  }

  assert {
    condition     = !aws_globalaccelerator_accelerator.this.enabled
    error_message = "enabled = false must reach the accelerator."
  }
}

run "null_inputs" {
  command = plan

  variables {
    enabled         = null
    ip_address_type = null
    ip_addresses    = null
    listeners       = null
    flow_logs       = null
    alarms          = null
    tags            = null
  }

  assert {
    condition     = aws_globalaccelerator_accelerator.this.enabled && aws_globalaccelerator_accelerator.this.ip_address_type == "IPV4" && length(aws_globalaccelerator_listener.this) == 0
    error_message = "null means the default."
  }
}

run "own_addresses" {
  command = plan

  variables {
    ip_addresses = ["203.0.113.10", "198.51.100.10"]
  }

  assert {
    condition     = tolist(aws_globalaccelerator_accelerator.this.ip_addresses) == tolist(["203.0.113.10", "198.51.100.10"])
    error_message = "Both addresses must reach the accelerator."
  }
}

run "ip_addresses_three" {
  command = plan

  variables {
    ip_addresses = ["203.0.113.10", "198.51.100.10", "192.0.2.10"]
  }

  expect_failures = [var.ip_addresses]
}

run "ip_addresses_ipv6" {
  command = plan

  variables {
    ip_addresses = ["2001:db8::1"]
  }

  expect_failures = [var.ip_addresses]
}

run "ip_addresses_with_mask" {
  command = plan

  variables {
    ip_addresses = ["203.0.113.10/32"]
  }

  expect_failures = [var.ip_addresses]
}

run "ip_address_type_unknown" {
  command = plan

  variables {
    ip_address_type = "IPV6"
  }

  expect_failures = [var.ip_address_type]
}

run "dual_stack" {
  command = plan

  variables {
    ip_address_type = "DUAL_STACK"
    listeners       = { web = { port_ranges = [{ from_port = 443 }], endpoint_groups = { ie = { region = "eu-west-1", endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b", client_ip_preservation = true } } } } } }
  }

  assert {
    condition     = aws_globalaccelerator_accelerator.this.ip_address_type == "DUAL_STACK"
    error_message = "DUAL_STACK must reach the accelerator."
  }
}

run "listener_defaults" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region    = "eu-west-1"
            endpoints = { alb = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  assert {
    condition     = aws_globalaccelerator_listener.this["web"].protocol == "TCP" && aws_globalaccelerator_listener.this["web"].client_affinity == "NONE" && one(aws_globalaccelerator_listener.this["web"].port_range).to_port == 443
    error_message = "TCP, no affinity and to_port = from_port are expected."
  }

  assert {
    condition     = aws_globalaccelerator_endpoint_group.this["web_ie"].endpoint_group_region == "eu-west-1" && aws_globalaccelerator_endpoint_group.this["web_ie"].traffic_dial_percentage == 100 && aws_globalaccelerator_endpoint_group.this["web_ie"].health_check_protocol == "TCP" && aws_globalaccelerator_endpoint_group.this["web_ie"].health_check_port == 443 && aws_globalaccelerator_endpoint_group.this["web_ie"].health_check_interval_seconds == 30 && aws_globalaccelerator_endpoint_group.this["web_ie"].threshold_count == 3
    error_message = "The group defaults are expected."
  }

  assert {
    condition     = one(aws_globalaccelerator_endpoint_group.this["web_ie"].endpoint_configuration).weight == 128 && one(aws_globalaccelerator_endpoint_group.this["web_ie"].endpoint_configuration).client_ip_preservation_enabled == false && length(aws_globalaccelerator_endpoint_group.this["web_ie"].port_override) == 0
    error_message = "Weight 128, no client IP preservation and no port override are expected."
  }
}

run "listeners_all_fields" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol        = "TCP"
        port_ranges     = [{ from_port = 80, to_port = 81 }]
        client_affinity = "SOURCE_IP"
        endpoint_groups = {
          ie = {
            region                  = "eu-west-1"
            traffic_dial_percentage = 40
            health_check = {
              protocol         = "HTTPS"
              port             = 8443
              path             = "/healthz"
              interval_seconds = 10
              threshold_count  = 5
            }
            port_overrides = [{ listener_port = 81, endpoint_port = 8081 }]
            endpoints = {
              alb = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b", weight = 10, client_ip_preservation = true }
            }
          }
          us = {
            region    = "us-east-1"
            endpoints = { partner = { id = "arn:aws:elasticloadbalancing:us-east-1:444455556666:loadbalancer/net/api/1a2b3c4d5e6f7a8b", attachment_arn = "arn:aws:globalaccelerator::444455556666:attachment/abcd-1234" } }
          }
        }
      }
      dns = {
        protocol    = "UDP"
        port_ranges = [{ from_port = 53 }, { from_port = 5353 }]
        endpoint_groups = {
          us = { region = "us-east-1" }
        }
      }
    }
  }

  assert {
    condition     = aws_globalaccelerator_listener.this["web"].client_affinity == "SOURCE_IP" && one(aws_globalaccelerator_listener.this["web"].port_range).to_port == 81 && aws_globalaccelerator_listener.this["dns"].protocol == "UDP" && length(aws_globalaccelerator_listener.this["dns"].port_range) == 2
    error_message = "The listener fields must reach the listeners."
  }

  assert {
    condition     = aws_globalaccelerator_endpoint_group.this["web_ie"].traffic_dial_percentage == 40 && aws_globalaccelerator_endpoint_group.this["web_ie"].health_check_protocol == "HTTPS" && aws_globalaccelerator_endpoint_group.this["web_ie"].health_check_port == 8443 && aws_globalaccelerator_endpoint_group.this["web_ie"].health_check_path == "/healthz" && aws_globalaccelerator_endpoint_group.this["web_ie"].health_check_interval_seconds == 10 && aws_globalaccelerator_endpoint_group.this["web_ie"].threshold_count == 5
    error_message = "The health check fields must reach the group."
  }

  assert {
    condition     = one(aws_globalaccelerator_endpoint_group.this["web_ie"].port_override).listener_port == 81 && one(aws_globalaccelerator_endpoint_group.this["web_ie"].port_override).endpoint_port == 8081 && one(aws_globalaccelerator_endpoint_group.this["web_ie"].endpoint_configuration).weight == 10 && one(aws_globalaccelerator_endpoint_group.this["web_ie"].endpoint_configuration).client_ip_preservation_enabled == true
    error_message = "The override and the endpoint fields must reach the group."
  }

  assert {
    condition     = one(aws_globalaccelerator_endpoint_group.this["web_us"].endpoint_configuration).attachment_arn == "arn:aws:globalaccelerator::444455556666:attachment/abcd-1234"
    error_message = "The attachment of the other account must reach the endpoint."
  }

  assert {
    condition     = length(aws_globalaccelerator_endpoint_group.this) == 3 && length(aws_globalaccelerator_endpoint_group.this["dns_us"].endpoint_configuration) == 0
    error_message = "A group without endpoints is allowed."
  }
}

run "http_health_check_default_path" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region       = "eu-west-1"
            health_check = { protocol = "HTTP" }
            endpoints    = { alb = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  assert {
    condition     = aws_globalaccelerator_endpoint_group.this["web_ie"].health_check_path == "/"
    error_message = "HTTP without a path checks /."
  }
}

run "limits_accepted" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 1 }, { from_port = 2, to_port = 65535 }]
        endpoint_groups = {
          ie = {
            region                  = "eu-west-1"
            traffic_dial_percentage = 0
            health_check            = { port = 1, threshold_count = 1 }
            endpoints               = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b", weight = 0 }, b = { id = "eipalloc-0123456789abcdef0", weight = 255 } }
          }
        }
      }
    }
  }

  assert {
    condition     = length(aws_globalaccelerator_endpoint_group.this) == 1
    error_message = "The limits must be accepted."
  }
}

run "listener_key_invalid" {
  command = plan

  variables {
    listeners = {
      "web_x" = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "group_key_invalid" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          "IE" = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "protocol_unknown" {
  command = plan

  variables {
    listeners = {
      web = {
        protocol    = "HTTP"
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "affinity_unknown" {
  command = plan

  variables {
    listeners = {
      web = {
        client_affinity = "COOKIE"
        port_ranges     = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "port_ranges_empty" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = []
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "port_ranges_eleven" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [for i in range(11) : { from_port = 1000 + i }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "port_zero" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 0 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "port_too_high" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443, to_port = 65536 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "port_range_backwards" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443, to_port = 80 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "region_invalid" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "ireland"

            endpoints = { a = { id = "i-0123456789abcdef0", client_ip_preservation = true } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "region_twice" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges     = [{ from_port = 443 }]
        endpoint_groups = { a = { region = "eu-west-1" }, b = { region = "eu-west-1" } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "dial_too_high" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region                  = "eu-west-1"
            traffic_dial_percentage = 101
            endpoints               = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "dial_negative" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region                  = "eu-west-1"
            traffic_dial_percentage = -1
            endpoints               = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "health_protocol_unknown" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region       = "eu-west-1"
            health_check = { protocol = "UDP" }
            endpoints    = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "health_interval_unknown" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region       = "eu-west-1"
            health_check = { interval_seconds = 20 }
            endpoints    = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "health_threshold_too_high" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region       = "eu-west-1"
            health_check = { threshold_count = 11 }
            endpoints    = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "health_port_zero" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region       = "eu-west-1"
            health_check = { port = 0 }
            endpoints    = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "health_path_with_tcp" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region       = "eu-west-1"
            health_check = { path = "/healthz" }
            endpoints    = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "health_path_without_slash" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region       = "eu-west-1"
            health_check = { protocol = "HTTP", path = "healthz" }
            endpoints    = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "override_listener_port_outside" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region         = "eu-west-1"
            port_overrides = [{ listener_port = 80, endpoint_port = 8080 }]
            endpoints      = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "override_endpoint_port_in_listener_range" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region         = "eu-west-1"
            port_overrides = [{ listener_port = 443, endpoint_port = 443 }]
            endpoints      = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "override_listener_port_twice" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region         = "eu-west-1"
            port_overrides = [{ listener_port = 443, endpoint_port = 8443 }, { listener_port = 443, endpoint_port = 9443 }]
            endpoints      = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "override_endpoint_port_shared" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443, to_port = 444 }]
        endpoint_groups = {
          ie = {
            region         = "eu-west-1"
            port_overrides = [{ listener_port = 443, endpoint_port = 8443 }, { listener_port = 444, endpoint_port = 8443 }]
            endpoints      = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "weight_too_high" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b", weight = 256 } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "endpoints_eleven" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges     = [{ from_port = 443 }]
        endpoint_groups = { ie = { region = "eu-west-1", endpoints = { for i in range(11) : "e${i}" => { id = "i-0123456789abcdef0", client_ip_preservation = true } } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "endpoint_id_invalid" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "my-alb" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "endpoint_other_region" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:us-east-1:444455556666:loadbalancer/net/api/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "attachment_arn_invalid" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b", attachment_arn = "abcd" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "attachment_with_allocation_id" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "eipalloc-0123456789abcdef0", attachment_arn = "arn:aws:globalaccelerator::444455556666:attachment/abcd-1234" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "elastic_ip_with_client_ip" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "eipalloc-0123456789abcdef0", client_ip_preservation = true } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "instance_without_client_ip" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "i-0123456789abcdef0" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "dual_stack_without_client_ip" {
  command = plan

  variables {
    ip_address_type = "DUAL_STACK"
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "dual_stack_with_elastic_ip" {
  command = plan

  variables {
    ip_address_type = "DUAL_STACK"
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie = {
            region = "eu-west-1"

            endpoints = { a = { id = "eipalloc-0123456789abcdef0" } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "flow_logs_on" {
  command   = apply
  state_key = "flow"

  variables {
    flow_logs = { s3_bucket = "shop-dev-logs" }
  }

  assert {
    condition     = aws_globalaccelerator_accelerator.this.attributes[0].flow_logs_enabled && aws_globalaccelerator_accelerator.this.attributes[0].flow_logs_s3_bucket == "shop-dev-logs" && aws_globalaccelerator_accelerator.this.attributes[0].flow_logs_s3_prefix == "flow-logs"
    error_message = "The flow log settings must reach the accelerator."
  }

  assert {
    condition     = output.flow_logs_bucket_policy_statements["AcceleratorFlowLogsWrite"].resource_suffixes == tolist(["/flow-logs/AWSLogs/111122223333/*"]) && output.flow_logs_bucket_policy_statements["AcceleratorFlowLogsWrite"].actions == tolist(["s3:PutObject"]) && output.flow_logs_bucket_policy_statements["AcceleratorFlowLogsAclCheck"].actions == tolist(["s3:GetBucketAcl"])
    error_message = "The write and ACL check statements are expected."
  }

  assert {
    condition     = alltrue([for statement in values(output.flow_logs_bucket_policy_statements) : statement.principals[0].identifiers == tolist(["delivery.logs.amazonaws.com"]) && anytrue([for condition in statement.conditions : condition.variable == "aws:SourceAccount" && condition.values == tolist(["111122223333"])])])
    error_message = "Only the log delivery service of this account may use the bucket."
  }
}

run "flow_logs_off_again" {
  command   = apply
  state_key = "flow"

  assert {
    condition     = !aws_globalaccelerator_accelerator.this.attributes[0].flow_logs_enabled && length(output.flow_logs_bucket_policy_statements) == 0 && aws_globalaccelerator_accelerator.this.name == "shop-dev-edge"
    error_message = "Removing flow_logs must turn them off and keep the accelerator."
  }
}

run "flow_logs_bucket_arn" {
  command = plan

  variables {
    flow_logs = { s3_bucket = "arn:aws:s3:::shop-dev-logs" }
  }

  expect_failures = [var.flow_logs]
}

run "flow_logs_prefix_slash" {
  command = plan

  variables {
    flow_logs = { s3_bucket = "shop-dev-logs", s3_prefix = "logs/" }
  }

  expect_failures = [var.flow_logs]
}

run "alarms_on" {
  command   = apply
  state_key = "alarms"

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie    = { region = "eu-west-1", endpoints = { alb = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } } }
          empty = { region = "us-east-1" }
        }
      }
    }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-west-2:111122223333:alerts" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["web_ie_no_healthy_endpoints", "web_ie_unhealthy_endpoints"])
    error_message = "Two alarms for the group with endpoints, none for the empty group."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["web_ie_no_healthy_endpoints"].region == "us-west-2" && aws_cloudwatch_metric_alarm.this["web_ie_no_healthy_endpoints"].namespace == "AWS/GlobalAccelerator" && aws_cloudwatch_metric_alarm.this["web_ie_no_healthy_endpoints"].metric_name == "HealthyEndpointCount" && aws_cloudwatch_metric_alarm.this["web_ie_no_healthy_endpoints"].threshold == 1 && aws_cloudwatch_metric_alarm.this["web_ie_no_healthy_endpoints"].comparison_operator == "LessThanThreshold"
    error_message = "The alarm must watch the healthy endpoints in us-west-2."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["web_ie_no_healthy_endpoints"].dimensions == tomap({ Accelerator = "acc-1", Listener = "lis-1", EndpointGroup = "eu-west-1" })
    error_message = "The alarm must name the accelerator, the listener and the Region."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["web_ie_no_healthy_endpoints"].alarm_actions == toset(["arn:aws:sns:us-west-2:111122223333:alerts"])
    error_message = "The alarm must notify the topic."
  }
}

run "alarms_disabled_and_threshold" {
  command   = apply
  state_key = "alarms"

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie    = { region = "eu-west-1", endpoints = { alb = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } } }
          empty = { region = "us-east-1" }
        }
      }
    }
    alarms = { create = true, disabled = ["web_ie_no_healthy_endpoints"], thresholds = { web_ie_unhealthy_endpoints = 3 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["web_ie_unhealthy_endpoints"]) && aws_cloudwatch_metric_alarm.this["web_ie_unhealthy_endpoints"].threshold == 3
    error_message = "disabled removes one alarm and thresholds sets the other."
  }
}

run "alarms_off_again" {
  command   = apply
  state_key = "alarms"

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie    = { region = "eu-west-1", endpoints = { alb = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } } }
          empty = { region = "us-east-1" }
        }
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this) == 0 && length(aws_globalaccelerator_endpoint_group.this) == 2
    error_message = "Alarms go and the groups stay."
  }
}

run "alarms_unknown_key" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie    = { region = "eu-west-1", endpoints = { alb = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } } }
          empty = { region = "us-east-1" }
        }
      }
    }
    alarms = { create = true, disabled = ["web_empty_no_healthy_endpoints"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { no_healthy_endpoints = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_zero" {
  command = plan

  variables {
    listeners = {
      web = {
        port_ranges = [{ from_port = 443 }]
        endpoint_groups = {
          ie    = { region = "eu-west-1", endpoints = { alb = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/1a2b3c4d5e6f7a8b" } } }
          empty = { region = "us-east-1" }
        }
      }
    }
    alarms = { create = true, thresholds = { web_ie_unhealthy_endpoints = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_topic_other_region" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }
  }

  expect_failures = [var.alarms]
}

run "outputs" {
  command   = apply
  state_key = "outputs"

  assert {
    condition     = output.id == "arn:aws:globalaccelerator::111122223333:accelerator/acc-1" && output.arn == output.id && output.dns_name == "a123.awsglobalaccelerator.com" && output.hosted_zone_id == "Z2BJ6XQ5FK7U4H" && output.dual_stack_dns_name == "" && can(length(output.ip_addresses))
    error_message = "Every output is expected."
  }
}
