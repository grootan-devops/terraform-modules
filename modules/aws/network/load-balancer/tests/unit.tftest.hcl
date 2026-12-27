variables {
  application        = "shop"
  environment        = "dev"
  name               = "web"
  type               = "application"
  subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids = ["sg-0123456789abcdef0"]
  vpc_id             = "vpc-0123456789abcdef0"
  certificate_arn    = "arn:aws:acm:eu-west-1:111122223333:certificate/web"
}

mock_provider "aws" {
  mock_resource "aws_lb" {
    defaults = {
      arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/x/0123456789abcdef"
      arn_suffix = "app/x/0123456789abcdef"
    }
  }

  mock_resource "aws_lb_target_group" {
    defaults = {
      arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/mocked/0123456789abcdef"
      arn_suffix = "targetgroup/mocked/0123456789abcdef"
    }
  }

  mock_resource "aws_lb_listener" {
    defaults = { arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:listener/app/x/0123456789abcdef/0123456789abcdef" }
  }

  mock_resource "aws_lb_trust_store" {
    defaults = { arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:truststore/mocked/0123456789abcdef" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }
}

run "application_defaults" {
  command   = apply
  state_key = "app"

  variables {
    target_groups = { web = { port = 8080, health_path = "/health" } }
    listeners     = { https = { port = 443, forward_to = "web" } }

  }

  assert {
    condition     = aws_lb.this[0].internal && aws_lb.this[0].load_balancer_type == "application" && aws_lb.this[0].enable_deletion_protection && aws_lb.this[0].drop_invalid_header_fields && aws_lb.this[0].name == "shop-dev-web" && aws_lb.this[0].idle_timeout == 60 && !aws_lb.this[0].enable_zonal_shift && length(aws_lb.this[0].access_logs) == 0
    error_message = "A load balancer must be private and protected, without logs."
  }

  assert {
    condition     = aws_lb_target_group.this["web"].target_type == "ip" && aws_lb_target_group.this["web"].protocol == "HTTP" && aws_lb_target_group.this["web"].health_check[0].path == "/health" && aws_lb_target_group.this["web"].health_check[0].matcher == "200" && aws_lb_target_group.this["web"].health_check[0].unhealthy_threshold == 2 && aws_lb_target_group.this["web"].vpc_id == "vpc-0123456789abcdef0" && length(aws_lb_target_group.this["web"].name) <= 32
    error_message = "A target group must work with a port and a path."
  }

  assert {
    condition     = aws_lb_listener.this["https"].protocol == "HTTPS" && aws_lb_listener.this["https"].ssl_policy == "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09" && aws_lb_listener.this["https"].certificate_arn == "arn:aws:acm:eu-west-1:111122223333:certificate/web" && !aws_lb_listener.this["https"].routing_http_response_server_enabled
    error_message = "The listener must use HTTPS with the newest policy."
  }

  assert {
    condition     = aws_lb_listener.redirect_http[0].port == 80 && aws_lb_listener.redirect_http[0].default_action[0].redirect[0].status_code == "HTTP_301" && aws_lb_listener.redirect_http[0].default_action[0].redirect[0].port == "443"
    error_message = "HTTP must go to HTTPS."
  }

  assert {
    condition     = output.arn == "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/x/0123456789abcdef" && output.target_group_arns["web"] == "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/mocked/0123456789abcdef" && length(output.alarm_arns) == 0 && aws_lb.this[0].tags["ManagedBy"] == "Terraform"
    error_message = "Outputs and tags must be set."
  }
}

run "application_every_feature" {
  command   = apply
  state_key = "app"

  variables {
    public                  = true
    ip_type                 = "dualstack"
    deletion_protection     = false
    zonal_shift             = true
    reserved_capacity_units = 100
    application_options     = { idle_timeout_seconds = 120, desync_mode = "strictest", forwarded_for = "remove", tls_headers = true, ipam_pool_id = "ipam-pool-0123456789abcdef0" }
    logs                    = { access = { bucket = "lb-logs", prefix = "web" }, connection = { bucket = "lb-logs" }, health_check = { bucket = "lb-logs" } }
    trust_stores            = { partners = { bucket = "certificates", key = "partners.pem", revocations = { current = { bucket = "certificates", key = "partners.crl" } } } }

    target_groups = {
      web  = { port = 8080, sticky = {}, minimum_healthy = { dns_percent = 50, routing_count = 2 }, slow_start_seconds = 30 }
      new  = { port = 8080, algorithm = "weighted_random", anomaly_mitigation = true, sticky = { cookie_name = "SESSION" }, cross_zone = false }
      grpc = { port = 9000, protocol = "HTTPS", protocol_version = "GRPC" }
      fn   = { target_type = "lambda", targets = { live = { id = "arn:aws:lambda:eu-west-1:111122223333:function:shop:live" } } }
      vm   = { target_type = "instance", port = 80, targets = { one = { id = "i-0123456789abcdef0", port = 81 } }, health_check = { status_codes = "200-299", interval_seconds = 10, timeout_seconds = 3 } }
    }

    listeners = {
      https = {
        port                  = 443
        forward_weights       = { web = 90, new = 10 }
        sticky_seconds        = 60
        more_certificate_arns = { shop = "arn:aws:acm:eu-west-1:111122223333:certificate/shop" }
        client_certificates   = { trust_store = "partners", ignore_expiry = true }
        response_headers      = { x_frame_options = "DENY", hide_server = false }
        request_header_names  = { tls_version = "X-Tls" }
        rules = {
          api   = { priority = 10, hosts = ["api.example.com"], paths = ["/v1/*"], forward_to = "fn", jwt = { issuer = "https://login.example.com", jwks_url = "https://login.example.com/keys", claims = { aud = { values = ["shop"] } } }, rewrite_path = { pattern = "^/v1/(.*)", replacement = "/$1" }, rewrite_host = { pattern = ".*", replacement = "api.internal" } }
          admin = { priority = 20, paths = ["/admin*"], forward_to = "web", login = { user_pool_arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/staff", client_id = "abc", domain = "staff" } }
          old   = { priority = 30, headers = { X-Old = ["1"] }, query = [{ key = "old", value = "1" }], methods = ["GET"], source_cidr_blocks = ["10.0.0.0/8"], redirect = { host = "new.example.com", permanent = false } }
          none  = { priority = 40, path_patterns = ["^/private"], response = { status = 404, body = "Not here" } }
          other = { priority = 50, host_patterns = ["^x"], forward_to = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/mocked/0123456789abcdef" }
        }
      }
      plain = { port = 8080, protocol = "HTTP", allow_plain_http = true, forward_to = "vm" }
    }

    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", disabled = ["login_errors"], thresholds = { target_errors = 5, web_slow_responses = 1 } }
  }

  assert {
    condition     = !aws_lb.this[0].internal && aws_lb.this[0].ip_address_type == "dualstack" && aws_lb.this[0].enable_zonal_shift && aws_lb.this[0].minimum_load_balancer_capacity[0].capacity_units == 100 && aws_lb.this[0].idle_timeout == 120 && aws_lb.this[0].xff_header_processing_mode == "remove" && aws_lb.this[0].ipam_pools[0].ipv4_ipam_pool_id == "ipam-pool-0123456789abcdef0" && aws_lb.this[0].access_logs[0].prefix == "web" && aws_lb.this[0].connection_logs[0].enabled && aws_lb.this[0].health_check_logs[0].enabled
    error_message = "Every setting must reach the load balancer."
  }

  assert {
    condition     = aws_lb_target_group.this["web"].stickiness[0].type == "lb_cookie" && aws_lb_target_group.this["new"].stickiness[0].type == "app_cookie" && aws_lb_target_group.this["new"].load_balancing_anomaly_mitigation == "on" && aws_lb_target_group.this["new"].load_balancing_cross_zone_enabled == "false" && aws_lb_target_group.this["web"].target_group_health[0].dns_failover[0].minimum_healthy_targets_percentage == "50" && aws_lb_target_group.this["grpc"].health_check[0].matcher == "12"
    error_message = "Every setting must reach the target groups."
  }

  assert {
    condition     = !aws_lb_target_group.this["vm"].stickiness[0].enabled && aws_lb_target_group.this["vm"].target_group_health[0].dns_failover[0].minimum_healthy_targets_count == "1" && aws_lb_target_group.this["vm"].target_group_health[0].unhealthy_state_routing[0].minimum_healthy_targets_count == 1
    error_message = "A group without sticky and minimum_healthy must get the settings of AWS, or an old setting would stay."
  }

  assert {
    condition     = aws_lb_target_group.this["web"].target_group_health[0].dns_failover[0].minimum_healthy_targets_count == "1" && length(aws_lb_target_group.this["fn"].stickiness) == 0
    error_message = "What minimum_healthy leaves out must stay as AWS has it, and a function has no visitors to keep."
  }

  assert {
    condition     = aws_lambda_permission.this["fn/live"].qualifier == "live" && aws_lambda_permission.this["fn/live"].function_name == "arn:aws:lambda:eu-west-1:111122223333:function:shop" && aws_lb_target_group_attachment.this["vm/one"].port == 81 && !aws_lb_target_group.this["fn"].health_check[0].enabled && aws_lb_target_group.this["vm"].health_check[0].interval == 10
    error_message = "A function gets its permission, and targets are registered."
  }

  assert {
    condition     = aws_lb_listener.this["https"].mutual_authentication[0].mode == "verify" && length(aws_lb_listener.this["plain"].mutual_authentication) == 0
    error_message = "Only an HTTPS listener can ask for a certificate."
  }

  assert {
    condition     = length(aws_lb_listener.this["https"].default_action[0].forward[0].target_group) == 2 && aws_lb_listener.this["https"].default_action[0].forward[0].stickiness[0].duration == 60 && aws_lb_listener.this["https"].mutual_authentication[0].mode == "verify" && aws_lb_listener.this["https"].routing_http_response_x_frame_options_header_value == "DENY" && aws_lb_listener.this["https"].routing_http_response_server_enabled && aws_lb_listener.this["https"].routing_http_request_x_amzn_tls_version_header_name == "X-Tls" && length(aws_lb_listener_certificate.this) == 1
    error_message = "Weights, client certificates and headers must work."
  }

  assert {
    condition     = { for key, rule in aws_lb_listener_rule.this : key => [for action in rule.action : action.type] } == { "https/admin" = ["authenticate-cognito", "forward"], "https/api" = ["jwt-validation", "forward"], "https/none" = ["fixed-response"], "https/old" = ["redirect"], "https/other" = ["forward"] }
    error_message = "Login and jwt must come before the action."
  }

  assert {
    condition     = length(aws_lb_listener_rule.this["https/api"].condition) == 2 && length(aws_lb_listener_rule.this["https/api"].transform) == 2 && length(aws_lb_listener_rule.this["https/old"].condition) == 4 && aws_lb_listener_rule.this["https/old"].action[0].redirect[0].status_code == "HTTP_302" && aws_lb_listener_rule.this["https/none"].action[0].fixed_response[0].status_code == "404"
    error_message = "Every condition and rewrite must reach the rule."
  }

  assert {
    condition     = length(aws_lb_trust_store_revocation.this) == 1 && length(output.trust_store_arns) == 1
    error_message = "A trust store must have its list of withdrawn certificates."
  }

  assert {
    condition     = !contains(keys(output.alarm_arns), "login_errors") && length(output.alarm_arns) == 14 && local.alarms["target_errors"].threshold == 5 && local.alarms["web_slow_responses"].extended_statistic == "p95" && local.alarms["web_slow_responses"].threshold == 1
    error_message = "Alarms for the load balancer and each target group."
  }
}

run "application_back_to_simple" {
  command   = apply
  state_key = "app"

  variables {
    target_groups = { web = { port = 8080, health_path = "/health" } }
    listeners     = { https = { port = 443, forward_to = "web" } }
    redirect_http = false
  }

  assert {
    condition     = length(aws_lb_listener_rule.this) + length(aws_lb_trust_store.this) + length(aws_lb_listener.redirect_http) + length(output.alarm_arns) + length(aws_lambda_permission.this) == 0 && length(aws_lb.this) == 1
    error_message = "The extras must go and the load balancer stays."
  }
}

run "network" {
  command = apply

  variables {
    type            = "network"
    certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/web"
    cross_zone      = true
    fixed_addresses = [{ private_ip = "10.0.0.5" }, { private_ip = "10.0.1.5" }]
    network_options = { zone_affinity = "availability_zone_affinity", check_private_link_traffic = false, extra_ips_per_subnet = 2 }
    target_groups = {
      db    = { port = 5432, targets = { one = { id = "10.0.0.9" } }, close_unhealthy_connections = false, unhealthy_draining_seconds = 30, preserve_client_ip = true, proxy_protocol = true, sticky = {} }
      inner = { target_type = "alb", port = 443, health_check = { protocol = "HTTPS" }, targets = { web = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/x/0123456789abcdef" } } }
      dns   = { port = 53, protocol = "UDP" }
    }
    listeners = {
      db  = { port = 5432, forward_to = "db", tcp_idle_seconds = 600, rules = { six = { priority = 1, ip_version = "ipv6", forward_to = "inner" } } }
      tls = { port = 443, protocol = "TLS", forward_weights = { db = 1, inner = 1 }, alpn_policy = "HTTP2Preferred" }
      dns = { port = 53, protocol = "UDP", forward_to = "dns" }
    }
    alarms = { create = true }
  }

  assert {
    condition     = aws_lb.this[0].load_balancer_type == "network" && aws_lb.this[0].enable_cross_zone_load_balancing && length(aws_lb.this[0].subnet_mapping) == 2 && aws_lb.this[0].dns_record_client_routing_policy == "availability_zone_affinity" && aws_lb.this[0].enforce_security_group_inbound_rules_on_private_link_traffic == "off" && aws_lb.this[0].secondary_ips_auto_assigned_per_subnet == 2
    error_message = "Fixed addresses and network settings must reach AWS."
  }

  assert {
    condition     = aws_lb_target_group.this["db"].protocol == "TCP" && aws_lb_target_group.this["db"].health_check[0].protocol == "TCP" && aws_lb_target_group.this["db"].stickiness[0].type == "source_ip" && !aws_lb_target_group.this["db"].target_health_state[0].enable_unhealthy_connection_termination && aws_lb_target_group.this["inner"].health_check[0].protocol == "HTTPS" && length(aws_lb_target_group.this["dns"].target_health_state) == 0
    error_message = "Target groups must fit TCP and UDP."
  }

  assert {
    condition     = aws_lb_listener.this["db"].protocol == "TCP" && !local.listener_encrypted["db"] && local.listener_encrypted["tls"] && aws_lb_listener.this["tls"].ssl_policy != null && aws_lb_listener.this["db"].tcp_idle_timeout_seconds == 600 && length(aws_lb_listener.redirect_http) == 0 && length(aws_lb_listener_rule.this) == 1
    error_message = "Only TLS listeners have a certificate."
  }

  assert {
    condition     = contains(keys(output.alarm_arns), "db_no_healthy_target") && !contains(keys(output.alarm_arns), "inner_unhealthy_targets") && contains(keys(output.alarm_arns), "no_free_ports")
    error_message = "Alarms must fit the type."
  }
}

run "ecs_release_application" {
  command   = apply
  state_key = "ecs_app"

  variables {
    target_groups = { blue = { port = 8080 }, green = { port = 8080 } }
    listeners = {
      https = {
        port     = 443
        response = { status = 404 }
        rules = {
          same = { priority = 10, hosts = ["a.example.com"], paths = ["/v1/*"], headers = { X-A = ["1"] }, query = [{ key = "a", value = "1" }], source_cidr_blocks = ["10.0.0.0/8"], rewrite_path = { pattern = "^/v1/(.*)", replacement = "/$1" }, rewrite_host = { pattern = ".*", replacement = "api.internal" }, login = { user_pool_arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/staff", client_id = "abc", domain = "staff" }, forward_weights = { blue = 100, green = 0 }, sticky_seconds = 60 }
          live = { priority = 20, hosts = ["a.example.com"], paths = ["/v1/*"], headers = { X-A = ["1"] }, query = [{ key = "a", value = "1" }], source_cidr_blocks = ["10.0.0.0/8"], rewrite_path = { pattern = "^/v1/(.*)", replacement = "/$1" }, rewrite_host = { pattern = ".*", replacement = "api.internal" }, login = { user_pool_arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/staff", client_id = "abc", domain = "staff" }, forward_weights = { blue = 100, green = 0 }, sticky_seconds = 60, ecs_release = true }
          test = { priority = 5, headers = { X-Test = ["1"] }, forward_to = "green", jwt = { issuer = "https://login.example.com", jwks_url = "https://login.example.com/keys", claims = { aud = { values = ["shop"] } } }, ecs_release = true }
        }
      }
    }
  }

  assert {
    condition     = jsonencode(aws_lb_listener_rule.ecs_release["https/live"].action) == jsonencode(aws_lb_listener_rule.this["https/same"].action) && jsonencode(aws_lb_listener_rule.ecs_release["https/live"].condition) == jsonencode(aws_lb_listener_rule.this["https/same"].condition) && jsonencode(aws_lb_listener_rule.ecs_release["https/live"].transform) == jsonencode(aws_lb_listener_rule.this["https/same"].transform)
    error_message = "A rule for ECS must be the same as a normal rule."
  }

  assert {
    condition     = join(",", keys(output.listener_rule_arns)) == "https/live,https/same,https/test" && length(aws_lb_listener_rule.this) == 1 && aws_lb_listener_rule.ecs_release["https/test"].action[1].target_group_arn == output.target_group_arns["green"] && aws_lb_listener_rule.ecs_release["https/live"].priority == 20 && aws_lb_listener_rule.ecs_release["https/live"].tags["Name"] == "shop-dev-web-https-live" && aws_lb_listener_rule.ecs_release["https/live"].listener_arn == output.listener_arns["https"]
    error_message = "Every rule is made once and its ARN is an output."
  }
}

run "ecs_release_is_not_set_back" {
  command   = apply
  state_key = "ecs_app"

  variables {
    target_groups = { blue = { port = 8080 }, green = { port = 8080 } }
    listeners = {
      https = {
        port     = 443
        response = { status = 404 }
        rules    = { live = { priority = 30, hosts = ["a.example.com"], forward_weights = { blue = 0, green = 100 }, ecs_release = true } }
      }
    }
  }

  assert {
    condition     = length([for group in aws_lb_listener_rule.ecs_release["https/live"].action[1].forward[0].target_group : group if group.weight == 100]) == 1 && length(aws_lb_listener_rule.ecs_release["https/live"].action) == 2 && aws_lb_listener_rule.ecs_release["https/live"].priority == 30
    error_message = "Terraform must leave the action to ECS and still change the rest."
  }
}

run "ecs_release_network" {
  command   = apply
  state_key = "ecs_network"

  variables {
    type          = "network"
    target_groups = { blue = { port = 443, protocol = "TLS" }, green = { port = 443, protocol = "TLS" } }
    listeners = {
      live  = { port = 443, protocol = "TLS", alpn_policy = "HTTP2Preferred", forward_weights = { blue = 100, green = 0 }, sticky_seconds = 60, more_certificate_arns = { shop = "arn:aws:acm:eu-west-1:111122223333:certificate/shop" }, ecs_release = true }
      same  = { port = 444, protocol = "TLS", alpn_policy = "HTTP2Preferred", forward_weights = { blue = 100, green = 0 }, sticky_seconds = 60 }
      test  = { port = 8443, forward_to = "green", tcp_idle_seconds = 600, ecs_release = true }
      plain = { port = 8080, forward_to = "blue" }
    }
  }

  assert {
    condition     = join(",", keys(output.listener_arns)) == "live,plain,same,test" && length(aws_lb_listener.this) == 2 && jsonencode(aws_lb_listener.ecs_release["live"].default_action) == jsonencode(aws_lb_listener.this["same"].default_action) && length(aws_lb_listener.ecs_release["live"].default_action[0].forward[0].target_group) == 2
    error_message = "A listener for ECS must forward like a normal one."
  }

  assert {
    condition     = aws_lb_listener.ecs_release["live"].certificate_arn == var.certificate_arn && aws_lb_listener.ecs_release["live"].ssl_policy == aws_lb_listener.this["same"].ssl_policy && aws_lb_listener.ecs_release["live"].alpn_policy == "HTTP2Preferred" && aws_lb_listener.ecs_release["live"].protocol == "TLS" && aws_lb_listener.ecs_release["live"].port == 443 && aws_lb_listener.ecs_release["live"].load_balancer_arn == output.arn && aws_lb_listener.ecs_release["live"].tags["Name"] == "shop-dev-web-live" && length(aws_lb_listener_certificate.this) == 1
    error_message = "A TLS listener for ECS must keep its settings."
  }

  assert {
    condition     = aws_lb_listener.ecs_release["test"].protocol == "TCP" && aws_lb_listener.ecs_release["test"].certificate_arn == null && aws_lb_listener.ecs_release["test"].tcp_idle_timeout_seconds == 600 && aws_lb_listener.ecs_release["test"].default_action[0].target_group_arn == output.target_group_arns["green"]
    error_message = "A TCP listener for ECS has no certificate."
  }
}

run "gateway" {
  command = apply

  variables {
    type               = "gateway"
    security_group_ids = []
    certificate_arn    = null
    target_groups      = { appliances = { target_type = "instance", health_path = "/", health_check = { protocol = "HTTP" }, rebalance_flows = true, targets = { one = { id = "i-0123456789abcdef0" } }, sticky = { type = "source_ip_dest_ip_proto" } } }
    listeners          = { all = { forward_to = "appliances", tcp_idle_seconds = 400 } }
    alarms             = { create = true }
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].protocol == "GENEVE" && aws_lb_target_group.this["appliances"].port == 6081 && aws_lb_target_group.this["appliances"].target_failover[0].on_unhealthy == "rebalance" && aws_lb_listener.this["all"].port == null && contains(keys(output.alarm_arns), "rejected_flows")
    error_message = "A gateway load balancer must use GENEVE."
  }
}

run "only_target_groups" {
  command = apply

  variables {
    create_load_balancer = false
    subnet_ids           = []
    target_groups        = { web = { port = 80 } }
    alarms               = { create = true }
  }

  assert {
    condition     = length(aws_lb.this) + length(output.alarm_arns) == 0 && length(aws_lb_target_group.this) == 1 && output.arn == null
    error_message = "Target groups must work alone."
  }
}

run "long_name" {
  command = apply

  variables {
    name = "a-very-long-name-for-one-load-balancer"
  }

  assert {
    condition     = length(aws_lb.this[0].name) == 32
    error_message = "A long name is shortened and gets a hash."
  }
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(200) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "type_fails" {
  command = plan

  variables {
    type = "classic"
  }

  expect_failures = [var.type]
}

run "subnet_id_fails" {
  command = plan

  variables {
    subnet_ids = ["a", "b"]
  }

  expect_failures = [var.subnet_ids]
}

run "one_subnet_fails" {
  command = plan

  variables {
    subnet_ids = ["subnet-0123456789abcdef0"]
  }

  expect_failures = [var.subnet_ids]
}

run "fixed_addresses_type_fails" {
  command = plan

  variables {
    fixed_addresses = [{ private_ip = "10.0.0.5" }, { private_ip = "10.0.1.5" }]
  }

  expect_failures = [var.fixed_addresses]
}

run "fixed_addresses_public_fails" {
  command = plan

  variables {
    type            = "network"
    public          = true
    fixed_addresses = [{ private_ip = "10.0.0.5" }, { private_ip = "10.0.1.5" }]
  }

  expect_failures = [var.fixed_addresses]
}

run "security_group_id_fails" {
  command = plan

  variables {
    security_group_ids = ["x"]
  }

  expect_failures = [var.security_group_ids]
}

run "security_group_missing_fails" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "public_gateway_fails" {
  command = plan

  variables {
    type               = "gateway"
    security_group_ids = []
    public             = true
  }

  expect_failures = [var.public]
}

run "vpc_id_fails" {
  command = plan

  variables {
    vpc_id = "x"
  }

  expect_failures = [var.vpc_id]
}

run "certificate_fails" {
  command = plan

  variables {
    certificate_arn = "x"
  }

  expect_failures = [var.certificate_arn]
}

run "ip_type_fails" {
  command = plan

  variables {
    type    = "network"
    ip_type = "dualstack-without-public-ipv4"
  }

  expect_failures = [var.ip_type]
}

run "cross_zone_fails" {
  command = plan

  variables {
    cross_zone = false
  }

  expect_failures = [var.cross_zone]
}

run "zonal_shift_fails" {
  command = plan

  variables {
    type               = "gateway"
    security_group_ids = []
    zonal_shift        = true
  }

  expect_failures = [var.zonal_shift]
}

run "capacity_fails" {
  command = plan

  variables {
    reserved_capacity_units = 1
  }

  expect_failures = [var.reserved_capacity_units]
}

run "capacity_network" {
  command = plan

  variables {
    type                    = "network"
    reserved_capacity_units = 5500
  }

  assert {
    condition     = aws_lb.this[0].minimum_load_balancer_capacity[0].capacity_units == 5500
    error_message = "2750 units for each of the two zones."
  }
}

run "capacity_network_fails" {
  command = plan

  variables {
    type                    = "network"
    reserved_capacity_units = 5499
  }

  expect_failures = [var.reserved_capacity_units]
}

run "application_options_type_fails" {
  command = plan

  variables {
    type                = "network"
    application_options = {}
  }

  expect_failures = [var.application_options]
}

run "application_options_idle_fails" {
  command = plan

  variables {
    application_options = { idle_timeout_seconds = 0 }
  }

  expect_failures = [var.application_options]
}

run "application_options_mode_fails" {
  command = plan

  variables {
    application_options = { desync_mode = "off" }
  }

  expect_failures = [var.application_options]
}

run "network_options_type_fails" {
  command = plan

  variables {
    network_options = {}
  }

  expect_failures = [var.network_options]
}

run "network_options_value_fails" {
  command = plan

  variables {
    type            = "network"
    network_options = { extra_ips_per_subnet = 8 }
  }

  expect_failures = [var.network_options]
}

run "network_options_ipv6_fails" {
  command = plan

  variables {
    type            = "network"
    network_options = { ipv6_source_nat = true }
  }

  expect_failures = [var.network_options]
}

run "logs_gateway_fails" {
  command = plan

  variables {
    type               = "gateway"
    security_group_ids = []
    logs               = { access = { bucket = "logs" } }
  }

  expect_failures = [var.logs]
}

run "logs_connection_fails" {
  command = plan

  variables {
    type = "network"
    logs = { connection = { bucket = "logs" } }
  }

  expect_failures = [var.logs]
}

run "logs_prefix_fails" {
  command = plan

  variables {
    logs = { access = { bucket = "logs", prefix = "/a/" } }
  }

  expect_failures = [var.logs]
}

run "target_group_key_fails" {
  command = plan

  variables {
    target_groups = { A = { port = 80 } }
  }

  expect_failures = [var.target_groups]
}

run "target_type_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80, target_type = "alb" } }
  }

  expect_failures = [var.target_groups]
}

run "target_port_missing_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = {} }
  }

  expect_failures = [var.target_groups]
}

run "target_port_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 0 } }
  }

  expect_failures = [var.target_groups]
}

run "target_protocol_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80, protocol = "TCP" } }
  }

  expect_failures = [var.target_groups]
}

run "target_version_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80, protocol_version = "HTTP3" } }
  }

  expect_failures = [var.target_groups]
}

run "target_vpc_fails" {
  command = plan

  variables {
    vpc_id        = null
    type          = "application"
    target_groups = { a = { port = 80 } }
  }

  expect_failures = [var.target_groups]
}

run "target_ip_type_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { target_type = "lambda", ip_type = "ipv6" } }
  }

  expect_failures = [var.target_groups]
}

run "target_ip_type_of_instances" {
  command   = apply
  state_key = "target_ip_type_of_instances"

  variables {
    target_groups = { a = { port = 80, target_type = "instance", ip_type = "ipv6" } }
  }

  assert {
    condition     = aws_lb_target_group.this["a"].target_type == "instance" && aws_lb_target_group.this["a"].ip_address_type == "ipv6"
    error_message = "Instances with a primary IPv6 address."
  }
}

run "target_two_functions_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { target_type = "lambda", targets = { a = { id = "arn:aws:lambda:eu-west-1:111122223333:function:a" }, b = { id = "arn:aws:lambda:eu-west-1:111122223333:function:b" } } } }
  }

  expect_failures = [var.target_groups]
}

run "target_id_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80, targets = { a = { id = "i-0123456789abcdef0" } } } }
  }

  expect_failures = [var.target_groups]
}

run "target_quic_fails" {
  command = plan

  variables {
    type          = "network"
    target_groups = { a = { port = 443, protocol = "QUIC", targets = { a = { id = "10.0.0.1" } } } }
  }

  expect_failures = [var.target_groups]
}

run "health_path_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80, health_path = "health" } }
  }

  expect_failures = [var.target_groups]
}

run "health_protocol_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80, health_check = { protocol = "TCP" } } }
  }

  expect_failures = [var.target_groups]
}

run "health_numbers_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80, health_check = { interval_seconds = 5, timeout_seconds = 10 } } }
  }

  expect_failures = [var.target_groups]
}

run "draining_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80, draining_seconds = 4000 } }
  }

  expect_failures = [var.target_groups]
}

run "sticky_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80, sticky = { type = "source_ip" } } }
  }

  expect_failures = [var.target_groups]
}

run "application_only_fails" {
  command = plan

  variables {
    type          = "network"
    target_groups = { a = { port = 80, slow_start_seconds = 30 } }
  }

  expect_failures = [var.target_groups]
}

run "algorithm_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80, anomaly_mitigation = true } }
  }

  expect_failures = [var.target_groups]
}

run "network_only_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80, proxy_protocol = true } }
  }

  expect_failures = [var.target_groups]
}

run "gateway_only_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80, rebalance_flows = true } }
  }

  expect_failures = [var.target_groups]
}

run "minimum_healthy_gateway_fails" {
  command = plan

  variables {
    type               = "gateway"
    security_group_ids = []
    target_groups      = { a = { minimum_healthy = {} } }
  }

  expect_failures = [var.target_groups]
}

run "listener_key_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { L = { port = 443, forward_to = "a" } }
  }

  expect_failures = [var.listeners]
}

run "listener_without_load_balancer_fails" {
  command = plan

  variables {
    create_load_balancer = false
    subnet_ids           = []
    type                 = "application"
    target_groups        = { a = { port = 80 } }
    listeners            = { l = { port = 443, forward_to = "a" } }
  }

  expect_failures = [var.listeners]
}

run "two_gateway_listeners_fails" {
  command = plan

  variables {
    type               = "gateway"
    security_group_ids = []
    target_groups      = { a = {} }
    listeners          = { l = { forward_to = "a" }, m = { forward_to = "a" } }
  }

  expect_failures = [var.listeners]
}

run "listener_port_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { forward_to = "a" } }
  }

  expect_failures = [var.listeners]
}

run "listener_protocol_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, protocol = "TCP", forward_to = "a" } }
  }

  expect_failures = [var.listeners]
}

run "listener_certificate_fails" {
  command = plan

  variables {
    certificate_arn = null
    type            = "application"
    target_groups   = { a = { port = 80 } }
    listeners       = { l = { port = 443, forward_to = "a" } }
  }

  expect_failures = [var.listeners]
}

run "tls_policy_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, tls_policy = "ELBSecurityPolicy-2016-08", forward_to = "a" } }
  }

  expect_failures = [var.listeners]
}

run "no_action_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443 } }
  }

  expect_failures = [var.listeners]
}

run "unknown_group_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "b" } }
  }

  expect_failures = [var.listeners]
}

run "weights_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_weights = { a = 1000 } } }
  }

  expect_failures = [var.listeners]
}

run "redirect_network_fails" {
  command = plan

  variables {
    type          = "network"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, redirect = { host = "x" } } }
  }

  expect_failures = [var.listeners]
}

run "weights_gateway_fails" {
  command = plan

  variables {
    type               = "gateway"
    security_group_ids = []
    target_groups      = { a = { target_type = "ip" } }
    listeners          = { l = { forward_weights = { a = 1 } } }
  }

  expect_failures = [var.listeners]
}

run "plain_http_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 80, protocol = "HTTP", forward_to = "a" } }
  }

  expect_failures = [var.listeners]
}

run "login_on_http_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 80, protocol = "HTTP", allow_plain_http = true, forward_to = "a", jwt = { issuer = "https://a", jwks_url = "https://a" } } }
  }

  expect_failures = [var.listeners]
}

run "login_and_jwt_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", jwt = { issuer = "https://a", jwks_url = "https://a" }, login = { user_pool_arn = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/a", client_id = "a", domain = "a" } } }
  }

  expect_failures = [var.listeners]
}

run "login_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", login = { user_pool_arn = "x", client_id = "a", domain = "a" } } }
  }

  expect_failures = [var.listeners]
}

run "jwt_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", jwt = { issuer = "http://a", jwks_url = "https://a" } } }
  }

  expect_failures = [var.listeners]
}

run "redirect_loop_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, redirect = {} } }
  }

  expect_failures = [var.listeners]
}

run "response_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, response = { status = 302 } } }
  }

  expect_failures = [var.listeners]
}

run "client_certificates_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", client_certificates = {} } }
  }

  expect_failures = [var.listeners]
}

run "client_certificates_key_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", client_certificates = { trust_store = "x" } } }
  }

  expect_failures = [var.listeners]
}

run "headers_network_fails" {
  command = plan

  variables {
    type          = "network"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", response_headers = { max_age = "1" } } }
  }

  expect_failures = [var.listeners]
}

run "request_header_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", request_header_names = { x = "y" } } }
  }

  expect_failures = [var.listeners]
}

run "alpn_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", alpn_policy = "None" } }
  }

  expect_failures = [var.listeners]
}

run "tcp_idle_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", tcp_idle_seconds = 60 } }
  }

  expect_failures = [var.listeners]
}

run "rules_gateway_fails" {
  command = plan

  variables {
    type               = "gateway"
    security_group_ids = []
    target_groups      = { a = { target_type = "ip" } }
    listeners          = { l = { forward_to = "a", rules = { r = { priority = 1, forward_to = "a" } } } }
  }

  expect_failures = [var.listeners]
}

run "rule_priority_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", rules = { r = { priority = 0, paths = ["/"], forward_to = "a" } } } }
  }

  expect_failures = [var.listeners]
}

run "rule_key_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", rules = { R = { priority = 1, paths = ["/"], forward_to = "a" } } } }
  }

  expect_failures = [var.listeners]
}

run "rule_condition_fails" {
  command = plan

  variables {
    type          = "application"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", rules = { r = { priority = 1, forward_to = "a" } } } }
  }

  expect_failures = [var.listeners]
}

run "rule_with_five_values" {
  command = plan

  variables {
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", rules = { r = { priority = 1, hosts = ["a.example.com", "b.example.com", "c.example.com"], headers = { X-Kind = ["1", "2"] }, forward_to = "a" } } } }
  }

  assert {
    condition     = length(aws_lb_listener_rule.this) == 1
    error_message = "Five values are allowed."
  }
}

run "rule_with_six_values_fails" {
  command = plan

  variables {
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", rules = { r = { priority = 1, hosts = ["a.example.com", "b.example.com", "c.example.com"], headers = { X-Kind = ["1", "2", "3"] }, forward_to = "a" } } } }
  }

  expect_failures = [var.listeners]
}

run "rule_network_fails" {
  command = plan

  variables {
    type          = "network"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", rules = { r = { priority = 1, paths = ["/"], forward_to = "a" } } } }
  }

  expect_failures = [var.listeners]
}

run "trust_store_fails" {
  command = plan

  variables {
    trust_stores = { A = { bucket = "b", key = "k" } }
  }

  expect_failures = [var.trust_stores]
}

run "trust_store_network_fails" {
  command = plan

  variables {
    type         = "network"
    trust_stores = { a = { bucket = "b", key = "k" } }
  }

  expect_failures = [var.trust_stores]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { own_errors = 0 } }
  }

  expect_failures = [var.alarms]
}

run "ecs_release_listener_type_fails" {
  command = plan

  variables {
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", ecs_release = true } }
  }

  expect_failures = [var.listeners]
}

run "ecs_release_rule_type_fails" {
  command = plan

  variables {
    type          = "network"
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 80, forward_to = "a", rules = { six = { priority = 1, ip_version = "ipv6", forward_to = "a", ecs_release = true } } } }
  }

  expect_failures = [var.listeners]
}

run "ecs_release_without_group_fails" {
  command = plan

  variables {
    target_groups = { a = { port = 80 } }
    listeners     = { l = { port = 443, forward_to = "a", rules = { x = { priority = 1, hosts = ["a.example.com"], response = { status = 404 }, ecs_release = true } } } }
  }

  expect_failures = [var.listeners]
}

run "global_accelerator_of_other_accounts" {
  command   = apply
  state_key = "accelerator"

  variables {
    tags                           = { Team = "web" }
    global_accelerator_account_ids = ["777788889999", "444455556666"]
  }

  override_resource {
    target = aws_globalaccelerator_cross_account_attachment.this
    values = { arn = "arn:aws:globalaccelerator::111122223333:attachment/0a1b2c3d" }
  }

  assert {
    condition     = aws_globalaccelerator_cross_account_attachment.this[0].name == "shop-dev-web-eu-west-1" && aws_globalaccelerator_cross_account_attachment.this[0].principals == toset(["444455556666", "777788889999"]) && one(aws_globalaccelerator_cross_account_attachment.this[0].resource).endpoint_id == aws_lb.this[0].arn && one(aws_globalaccelerator_cross_account_attachment.this[0].resource).region == "eu-west-1" && aws_globalaccelerator_cross_account_attachment.this[0].tags["Team"] == "web"
    error_message = "Only the named accounts may use only this load balancer."
  }

  assert {
    condition     = output.global_accelerator_attachment_arn == "arn:aws:globalaccelerator::111122223333:attachment/0a1b2c3d"
    error_message = "The other accounts need the ARN."
  }
}

run "no_other_accelerator" {
  command   = apply
  state_key = "accelerator"

  assert {
    condition     = length(aws_globalaccelerator_cross_account_attachment.this) == 0 && output.global_accelerator_attachment_arn == null
    error_message = "By default no other account may use the load balancer."
  }
}

run "rejects_accelerator_account" {
  command = plan

  variables {
    global_accelerator_account_ids = ["*"]
  }

  expect_failures = [var.global_accelerator_account_ids]
}
