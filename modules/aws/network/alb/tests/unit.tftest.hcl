# Unit tests with a mocked AWS provider: plan only, no credentials, account 111122223333, Region eu-west-1.

mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:root"
      user_id    = "111122223333"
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
      region = "eu-west-1"
    }
  }

  mock_data "aws_security_group" {
    defaults = {
      name   = "shared-alb"
      vpc_id = "vpc-0123456789abcdef0"
    }
  }

  mock_resource "aws_lb_listener" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:listener/app/app-dev-web/50dc6c495c0c9188/f2f7dc8efc522ab2"
    }
  }

  mock_resource "aws_lb_listener_rule" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:listener-rule/app/app-dev-web/50dc6c495c0c9188/f2f7dc8efc522ab2/9683b2d02a6cabee"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id  = "sg-0123456789abcdef0"
      arn = "arn:aws:ec2:eu-west-1:111122223333:security-group/sg-0123456789abcdef0"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:app-dev-web"
    }
  }
}

# The load balancer and each target group get their own ARN and ARN suffix, so a wiring mix-up (one
# group's ARN in another group's action, attachment, permission or alarm) fails an assertion.
override_resource {
  target          = aws_lb.this
  override_during = plan
  values = {
    arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/app-dev-web/50dc6c495c0c9188"
    arn_suffix = "app/app-dev-web/50dc6c495c0c9188"
    dns_name   = "internal-app-dev-web-1234567890.eu-west-1.elb.amazonaws.com"
    zone_id    = "Z32O12XQLNTSW2"
  }
}

override_resource {
  target          = aws_lb_target_group.this["api"]
  override_during = plan
  values = {
    arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/app-dev-web-api-0000/73e2d6bc24d8a067"
    arn_suffix = "targetgroup/app-dev-web-api-0000/73e2d6bc24d8a067"
  }
}

override_resource {
  target          = aws_lb_target_group.this["api_canary"]
  override_during = plan
  values = {
    arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/app-dev-web-api-canar-1111/1a1a1a1a1a1a1a1a"
    arn_suffix = "targetgroup/app-dev-web-api-canar-1111/1a1a1a1a1a1a1a1a"
  }
}

override_resource {
  target          = aws_lb_target_group.this["fn"]
  override_during = plan
  values = {
    arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/app-dev-web-fn-2222/2b2b2b2b2b2b2b2b"
    arn_suffix = "targetgroup/app-dev-web-fn-2222/2b2b2b2b2b2b2b2b"
  }
}

override_data {
  target = data.aws_subnet.this["0"]
  values = {
    id                         = "subnet-0aaaaaaaaaaaaaaa1"
    vpc_id                     = "vpc-0123456789abcdef0"
    availability_zone          = "eu-west-1a"
    cidr_block                 = "10.0.0.0/24"
    ipv6_cidr_block            = ""
    available_ip_address_count = 200
  }
}

override_data {
  target = data.aws_subnet.this["1"]
  values = {
    id                         = "subnet-0aaaaaaaaaaaaaaa2"
    vpc_id                     = "vpc-0123456789abcdef0"
    availability_zone          = "eu-west-1b"
    cidr_block                 = "10.0.1.0/24"
    ipv6_cidr_block            = ""
    available_ip_address_count = 200
  }
}

variables {
  application = "app"
  environment = "dev"
  name        = "web"

  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]
  }

  access_logs = {
    bucket = "app-alb-logs"
  }

  security_group = {
    ingress = {
      vpc_https = { from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16", description = "HTTPS from the VPC" }
    }
    egress = {
      targets = { from_port = 8080, to_port = 8080, cidr_ipv4 = "10.0.0.0/16", description = "Targets and health checks" }
    }
  }

  target_groups = {
    api = {
      target_type = "instance"
      protocol    = "HTTP"
      port        = 8080
      targets = {
        a = { target_id = "i-0123456789abcdef0" }
      }
    }
  }

  listeners = {
    https = {
      port            = 443
      protocol        = "HTTPS"
      certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
      default_action = {
        forward = { target_groups = { api = {} } }
      }
    }
  }
}

# ---------------------------------------------------------------------------
# Positive: minimal ALB (internal, HTTPS, one instance target group, logs on)
# ---------------------------------------------------------------------------

run "minimal_alb" {
  command = plan

  assert {
    condition     = aws_lb.this.internal == true && aws_lb.this.load_balancer_type == "application"
    error_message = "The load balancer must be an internal application load balancer by default."
  }

  assert {
    condition     = aws_lb.this.name == "app-dev-web"
    error_message = "Load balancer name ${aws_lb.this.name} is not the rendered name app-dev-web."
  }

  assert {
    condition     = aws_lb.this.enable_deletion_protection == true && aws_lb.this.drop_invalid_header_fields == true && aws_lb.this.desync_mitigation_mode == "defensive" && aws_lb.this.enable_waf_fail_open == false && aws_lb.this.enable_http2 == true && aws_lb.this.xff_header_processing_mode == "append" && aws_lb.this.enable_zonal_shift == false && aws_lb.this.idle_timeout == 60 && aws_lb.this.client_keep_alive == 3600
    error_message = "Load balancer security and attribute defaults are wrong."
  }

  assert {
    condition     = aws_lb.this.access_logs[0].enabled == true && aws_lb.this.access_logs[0].bucket == "app-alb-logs" && aws_lb.this.access_logs[0].prefix == null
    error_message = "Access logs must be on by default with the caller's bucket."
  }

  assert {
    condition     = length(aws_lb.this.connection_logs) == 0 && length(aws_lb.this.health_check_logs) == 0
    error_message = "Connection and health check logs must be off by default."
  }

  assert {
    condition     = aws_lb.this.ip_address_type == "ipv4" && aws_lb.this.subnets == toset(["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"])
    error_message = "Load balancer subnets or IP address type are wrong."
  }

  assert {
    condition     = aws_lb.this.security_groups == toset(["sg-0123456789abcdef0"]) && output.security_group_id == "sg-0123456789abcdef0"
    error_message = "The created security group must be attached and exported."
  }

  assert {
    condition     = aws_security_group.this[0].name == "app-dev-web-alb" && aws_security_group.this[0].vpc_id == "vpc-0123456789abcdef0"
    error_message = "Security group name or VPC is wrong."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["vpc_https"].ip_protocol == "tcp" && aws_vpc_security_group_ingress_rule.this["vpc_https"].from_port == 443 && aws_vpc_security_group_ingress_rule.this["vpc_https"].cidr_ipv4 == "10.0.0.0/16"
    error_message = "Ingress rule is wrong."
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.this["targets"].from_port == 8080 && aws_vpc_security_group_egress_rule.this["targets"].security_group_id == "sg-0123456789abcdef0"
    error_message = "Egress rule is wrong."
  }

  assert {
    condition     = aws_lb_listener.this["https"].protocol == "HTTPS" && aws_lb_listener.this["https"].port == 443 && aws_lb_listener.this["https"].ssl_policy == "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09"
    error_message = "HTTPS listener must use the default TLS 1.3 policy, not the provider's legacy default."
  }

  assert {
    condition     = aws_lb_listener.this["https"].certificate_arn == "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
    error_message = "Listener certificate is wrong."
  }

  assert {
    condition     = aws_lb_listener.this["https"].default_action[0].type == "forward" && aws_lb_listener.this["https"].default_action[0].order == 1
    error_message = "Default action must forward."
  }

  assert {
    condition     = one(aws_lb_listener.this["https"].default_action[0].forward[0].target_group).arn == aws_lb_target_group.this["api"].arn && one(aws_lb_listener.this["https"].default_action[0].forward[0].target_group).weight == 1
    error_message = "Forward action must point at the api target group with weight 1."
  }

  assert {
    condition     = aws_lb_target_group.this["api"].protocol == "HTTP" && aws_lb_target_group.this["api"].port == 8080 && aws_lb_target_group.this["api"].vpc_id == "vpc-0123456789abcdef0" && aws_lb_target_group.this["api"].protocol_version == "HTTP1" && aws_lb_target_group.this["api"].target_type == "instance"
    error_message = "Target group settings are wrong."
  }

  assert {
    condition     = aws_lb_target_group.this["api"].deregistration_delay == "300" && aws_lb_target_group.this["api"].slow_start == 0 && aws_lb_target_group.this["api"].load_balancing_algorithm_type == "round_robin"
    error_message = "Target group defaults are wrong."
  }

  assert {
    condition     = aws_lb_target_group.this["api"].health_check[0].enabled == true && aws_lb_target_group.this["api"].health_check[0].path == "/" && aws_lb_target_group.this["api"].health_check[0].protocol == "HTTP" && aws_lb_target_group.this["api"].health_check[0].interval == 30 && aws_lb_target_group.this["api"].health_check[0].timeout == 5 && aws_lb_target_group.this["api"].health_check[0].healthy_threshold == 5 && aws_lb_target_group.this["api"].health_check[0].unhealthy_threshold == 2 && aws_lb_target_group.this["api"].health_check[0].matcher == "200"
    error_message = "Health check defaults must follow the AWS ALB defaults."
  }

  assert {
    condition     = aws_lb_target_group_attachment.this["api/a"].target_id == "i-0123456789abcdef0" && aws_lb_target_group_attachment.this["api/a"].target_group_arn == aws_lb_target_group.this["api"].arn
    error_message = "Target attachment is wrong."
  }

  assert {
    condition     = length(aws_lambda_permission.this) == 0 && length(aws_lb_listener_rule.this) == 0 && length(aws_lb_listener_certificate.this) == 0
    error_message = "No Lambda permission, rule or additional certificate is expected."
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "Alarms must be off by default."
  }

  assert {
    condition     = output.endpoint == output.dns_name && output.dns_name == "internal-app-dev-web-1234567890.eu-west-1.elb.amazonaws.com" && output.zone_id == "Z32O12XQLNTSW2" && output.arn_suffix == "app/app-dev-web/50dc6c495c0c9188"
    error_message = "Endpoint outputs are wrong."
  }

  assert {
    condition     = output.target_group_arns["api"] == aws_lb_target_group.this["api"].arn && output.target_group_arn_suffixes["api"] == "targetgroup/app-dev-web-api-0000/73e2d6bc24d8a067" && output.listener_arns["https"] == aws_lb_listener.this["https"].arn && output.listener_rule_arns == {}
    error_message = "Map outputs are wrong."
  }

  assert {
    condition     = jsondecode(output.access_logs_bucket_policy_statement_json).Statement[0].Principal.Service == "logdelivery.elasticloadbalancing.amazonaws.com" && jsondecode(output.access_logs_bucket_policy_statement_json).Statement[0].Action == "s3:PutObject"
    error_message = "Log bucket policy statement must name the ELB log delivery principal and s3:PutObject."
  }

  assert {
    condition     = jsondecode(output.access_logs_bucket_policy_statement_json).Statement[0].Resource == ["arn:aws:s3:::app-alb-logs/AWSLogs/111122223333/*"] && jsondecode(output.access_logs_bucket_policy_statement_json).Version == "2012-10-17"
    error_message = "Log bucket policy resource must be <bucket>/AWSLogs/<account>/*."
  }
}

# ---------------------------------------------------------------------------
# Positive: complete ALB (all actions, rules, Lambda target, Cognito, mTLS)
# ---------------------------------------------------------------------------

run "complete_alb" {
  command = plan

  variables {
    access_logs = {
      bucket = "app-alb-logs"
      prefix = "edge"
    }

    connection_logs = {
      enabled = true
      bucket  = "app-alb-logs"
      prefix  = "conn"
    }

    health_check_logs = {
      enabled = true
      bucket  = "other-alb-logs"
    }

    load_balancer = {
      deletion_protection        = false
      idle_timeout               = 120
      desync_mitigation_mode     = "strictest"
      xff_header_processing_mode = "preserve"
      zonal_shift_enabled        = true
    }

    target_groups = {
      api = {
        target_type                       = "instance"
        protocol                          = "HTTPS"
        port                              = 8443
        protocol_version                  = "HTTP2"
        load_balancing_algorithm_type     = "weighted_random"
        load_balancing_anomaly_mitigation = "on"
        health_check                      = { path = "/healthz", matcher = "200-299" }
        stickiness                        = { type = "app_cookie", cookie_name = "SESSION" }
        target_group_health               = { dns_failover = { minimum_healthy_targets_count = "1" } }
        targets = {
          a = { target_id = "i-0123456789abcdef0" }
          b = { target_id = "i-0123456789abcdef1", port = 9443 }
        }
      }
      api_canary = {
        target_type = "ip"
        protocol    = "HTTP"
        port        = 8080
        slow_start  = 60
        targets = {
          a   = { target_id = "10.0.1.10" }
          ext = { target_id = "192.168.5.5", availability_zone = "all" }
        }
      }
      fn = {
        target_type                        = "lambda"
        lambda_multi_value_headers_enabled = true
        targets = {
          live = { target_id = "arn:aws:lambda:eu-west-1:111122223333:function:app-handler:live" }
        }
      }
    }

    listeners = {
      http = {
        port     = 80
        protocol = "HTTP"
        default_action = {
          redirect = { protocol = "HTTPS", port = "443" }
        }
        rules = {
          ping = {
            priority   = 1
            conditions = { path_pattern = { values = ["/ping"] } }
            action     = { fixed_response = { content_type = "text/plain", status_code = "200", message_body = "ok" } }
          }
        }
      }
      https = {
        port                        = 443
        protocol                    = "HTTPS"
        certificate_arn             = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        additional_certificate_arns = { second = "arn:aws:acm:eu-west-1:111122223333:certificate/22345678-1234-1234-1234-123456789012" }
        ssl_policy                  = "ELBSecurityPolicy-TLS13-1-3-PQ-2025-09"
        mutual_authentication = {
          mode                           = "verify"
          trust_store_arn                = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:truststore/clients/0123456789abcdef"
          advertise_trust_store_ca_names = "on"
        }
        response_headers     = { strict_transport_security = "max-age=31536000; includeSubDomains", x_content_type_options = "nosniff", x_frame_options = "DENY", server_enabled = false }
        request_header_names = { tls_version = "X-Tls-Version" }
        default_action = {
          forward = {
            target_groups       = { api = { weight = 80 }, api_canary = { weight = 20 } }
            stickiness_duration = 300
          }
        }
        rules = {
          admin = {
            priority   = 10
            conditions = { host_header = { values = ["admin.example.com"] }, path_pattern = { values = ["/admin/*"] } }
            action = {
              authenticate_cognito = {
                user_pool_arn       = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_AbCdEf123"
                user_pool_client_id = "client123"
                user_pool_domain    = "auth.example.com"
              }
              forward = { target_groups = { api = {} } }
            }
          }
          fn = {
            priority   = 20
            conditions = { path_pattern = { regex_values = ["^/fn/.*"] }, http_request_method = ["GET", "POST"] }
            action     = { forward = { target_groups = { fn = {} } } }
            transforms = { url_rewrite = { regex = "^/fn/(.*)$", replace = "/$1" } }
          }
          legacy = {
            priority   = 30
            conditions = { http_headers = [{ name = "X-Legacy", values = ["1"] }], query_strings = [{ key = "v", value = "1" }] }
            action     = { redirect = { host = "legacy.example.com", status_code = "HTTP_302" } }
          }
          blocked = {
            priority   = 40
            conditions = { source_ip = ["192.0.2.0/24"] }
            action     = { fixed_response = { content_type = "application/json", status_code = "403" } }
          }
        }
      }
    }

    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:ops-alerts"
      disabled      = ["rejected_connections"]
      thresholds    = { elb_5xx = 50 }
    }
  }

  assert {
    condition     = aws_lb.this.enable_deletion_protection == false && aws_lb.this.idle_timeout == 120 && aws_lb.this.desync_mitigation_mode == "strictest" && aws_lb.this.xff_header_processing_mode == "preserve" && aws_lb.this.enable_zonal_shift == true
    error_message = "load_balancer overrides are not applied."
  }

  assert {
    condition     = aws_lb.this.access_logs[0].prefix == "edge" && aws_lb.this.connection_logs[0].enabled == true && aws_lb.this.connection_logs[0].prefix == "conn" && aws_lb.this.health_check_logs[0].bucket == "other-alb-logs"
    error_message = "Log settings are not applied."
  }

  assert {
    condition     = jsondecode(output.access_logs_bucket_policy_statement_json).Statement[0].Resource == ["arn:aws:s3:::app-alb-logs/conn/AWSLogs/111122223333/*", "arn:aws:s3:::app-alb-logs/edge/AWSLogs/111122223333/*"]
    error_message = "Log bucket policy must cover the access and connection log paths in the access-log bucket only."
  }

  assert {
    condition     = aws_lb_listener.this["http"].protocol == "HTTP" && aws_lb_listener.this["http"].certificate_arn == null && aws_lb_listener.this["http"].default_action[0].type == "redirect" && aws_lb_listener.this["http"].default_action[0].redirect[0].protocol == "HTTPS" && aws_lb_listener.this["http"].default_action[0].redirect[0].status_code == "HTTP_301"
    error_message = "HTTP listener must redirect to HTTPS without a certificate."
  }

  assert {
    condition     = aws_lb_listener.this["https"].ssl_policy == "ELBSecurityPolicy-TLS13-1-3-PQ-2025-09" && aws_lb_listener.this["https"].mutual_authentication[0].mode == "verify" && aws_lb_listener.this["https"].mutual_authentication[0].advertise_trust_store_ca_names == "on"
    error_message = "HTTPS listener policy or mTLS settings are wrong."
  }

  assert {
    condition     = aws_lb_listener.this["https"].routing_http_response_x_content_type_options_header_value == "nosniff" && aws_lb_listener.this["https"].routing_http_response_server_enabled == false && aws_lb_listener.this["https"].routing_http_request_x_amzn_tls_version_header_name == "X-Tls-Version"
    error_message = "Listener header settings are wrong."
  }

  assert {
    condition     = length(aws_lb_listener.this["https"].default_action[0].forward[0].target_group) == 2 && aws_lb_listener.this["https"].default_action[0].forward[0].stickiness[0].duration == 300 && aws_lb_listener.this["https"].default_action[0].forward[0].stickiness[0].enabled == true
    error_message = "Weighted forward with stickiness is wrong."
  }

  assert {
    condition     = aws_lb_listener_certificate.this["https/second"].certificate_arn == "arn:aws:acm:eu-west-1:111122223333:certificate/22345678-1234-1234-1234-123456789012" && aws_lb_listener_certificate.this["https/second"].listener_arn == aws_lb_listener.this["https"].arn
    error_message = "Additional certificate is wrong."
  }

  assert {
    condition     = aws_lb_listener_rule.this["https/admin"].priority == 10 && aws_lb_listener_rule.this["https/admin"].action[0].type == "authenticate-cognito" && aws_lb_listener_rule.this["https/admin"].action[0].order == 1 && aws_lb_listener_rule.this["https/admin"].action[1].type == "forward" && aws_lb_listener_rule.this["https/admin"].action[1].order == 2
    error_message = "Cognito rule must authenticate first (order 1) and then forward (order 2)."
  }

  assert {
    condition     = aws_lb_listener_rule.this["https/admin"].action[0].authenticate_cognito[0].on_unauthenticated_request == "authenticate" && aws_lb_listener_rule.this["https/admin"].action[0].authenticate_cognito[0].scope == "openid" && aws_lb_listener_rule.this["https/admin"].action[0].authenticate_cognito[0].session_timeout == 604800
    error_message = "Cognito defaults are wrong."
  }

  assert {
    condition     = length(aws_lb_listener_rule.this["https/admin"].condition) == 2
    error_message = "Admin rule must have a host-header and a path-pattern condition."
  }

  assert {
    condition     = one([for transform in aws_lb_listener_rule.this["https/fn"].transform : transform.type]) == "url-rewrite" && length(aws_lb_listener_rule.this["https/fn"].condition) == 2
    error_message = "Function rule transform or conditions are wrong."
  }

  assert {
    condition     = aws_lb_listener_rule.this["https/legacy"].action[0].redirect[0].host == "legacy.example.com" && aws_lb_listener_rule.this["https/legacy"].action[0].redirect[0].status_code == "HTTP_302" && length(aws_lb_listener_rule.this["https/legacy"].condition) == 2
    error_message = "Redirect rule is wrong."
  }

  assert {
    condition     = aws_lb_listener_rule.this["https/blocked"].action[0].fixed_response[0].status_code == "403" && aws_lb_listener_rule.this["http/ping"].action[0].fixed_response[0].message_body == "ok"
    error_message = "Fixed-response rules are wrong."
  }

  assert {
    condition     = keys(output.listener_rule_arns) == ["http/ping", "https/admin", "https/blocked", "https/fn", "https/legacy"]
    error_message = "listener_rule_arns keys are wrong: ${jsonencode(keys(output.listener_rule_arns))}."
  }

  assert {
    condition     = aws_lb_target_group.this["fn"].target_type == "lambda" && aws_lb_target_group.this["fn"].protocol == null && aws_lb_target_group.this["fn"].port == null && aws_lb_target_group.this["fn"].vpc_id == null && aws_lb_target_group.this["fn"].lambda_multi_value_headers_enabled == true && aws_lb_target_group.this["fn"].health_check[0].enabled == false
    error_message = "Lambda target group must have no protocol, port or VPC, and health checks off by default."
  }

  assert {
    condition     = aws_lambda_permission.this["fn/live"].function_name == "arn:aws:lambda:eu-west-1:111122223333:function:app-handler" && aws_lambda_permission.this["fn/live"].qualifier == "live"
    error_message = "Lambda permission must target the unqualified function with the alias as qualifier."
  }

  assert {
    condition     = aws_lambda_permission.this["fn/live"].principal == "elasticloadbalancing.amazonaws.com" && aws_lambda_permission.this["fn/live"].action == "lambda:InvokeFunction" && aws_lambda_permission.this["fn/live"].source_account == "111122223333" && aws_lambda_permission.this["fn/live"].source_arn == aws_lb_target_group.this["fn"].arn
    error_message = "Lambda permission must be scoped to the target group ARN and the account."
  }

  assert {
    condition     = aws_lb_target_group_attachment.this["fn/live"].target_id == "arn:aws:lambda:eu-west-1:111122223333:function:app-handler:live" && aws_lb_target_group_attachment.this["fn/live"].port == null
    error_message = "Lambda attachment is wrong."
  }

  assert {
    condition     = aws_lb_target_group_attachment.this["api_canary/ext"].availability_zone == "all" && aws_lb_target_group_attachment.this["api/b"].port == 9443
    error_message = "Target port or availability zone is wrong."
  }

  assert {
    condition     = aws_lb_target_group.this["api"].protocol_version == "HTTP2" && aws_lb_target_group.this["api"].health_check[0].protocol == "HTTPS" && aws_lb_target_group.this["api"].health_check[0].path == "/healthz" && aws_lb_target_group.this["api"].health_check[0].matcher == "200-299"
    error_message = "HTTPS target group health check must default to the group protocol."
  }

  assert {
    condition     = aws_lb_target_group.this["api"].stickiness[0].type == "app_cookie" && aws_lb_target_group.this["api"].stickiness[0].cookie_name == "SESSION" && aws_lb_target_group.this["api"].load_balancing_anomaly_mitigation == "on"
    error_message = "Stickiness or anomaly mitigation is wrong."
  }

  assert {
    condition     = aws_lb_target_group.this["api_canary"].ip_address_type == "ipv4" && aws_lb_target_group.this["api_canary"].slow_start == 60
    error_message = "ip target group settings are wrong."
  }

  assert {
    condition = toset(keys(output.alarm_arns)) == toset([
      "elb_5xx", "target_5xx", "target_connection_errors", "auth_errors",
      "unhealthy_hosts__api", "unhealthy_hosts__api_canary",
      "target_response_time__api", "target_response_time__api_canary", "target_response_time__fn",
      "lambda_user_errors__fn", "lambda_internal_errors__fn",
    ])
    error_message = "Alarm keys are wrong: ${jsonencode(keys(output.alarm_arns))}."
  }
}

# ---------------------------------------------------------------------------
# Positive: variants
# ---------------------------------------------------------------------------

run "public_alb_with_open_https" {
  command = plan

  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]
      internet_facing = true
    }
    security_group = {
      ingress = {
        https = { from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0" }
        v6    = { from_port = 443, to_port = 443, cidr_ipv6 = "::/0" }
      }
    }
  }

  assert {
    condition     = aws_lb.this.internal == false
    error_message = "internet_facing = true must create a public load balancer."
  }
}

run "existing_security_group_only" {
  command = plan

  variables {
    security_group = {
      create       = false
      existing_ids = ["sg-0aaaaaaaaaaaaaaa1"]
    }
  }

  assert {
    condition     = length(aws_security_group.this) == 0 && output.security_group_id == null
    error_message = "No security group may be created and security_group_id must be null."
  }

  assert {
    condition     = aws_lb.this.security_groups == toset(["sg-0aaaaaaaaaaaaaaa1"])
    error_message = "The existing security group must be attached."
  }
}

run "dualstack_with_ipv6_targets" {
  command = plan

  override_data {
    target = data.aws_subnet.this["0"]
    values = {
      id                         = "subnet-0aaaaaaaaaaaaaaa1"
      vpc_id                     = "vpc-0123456789abcdef0"
      availability_zone          = "eu-west-1a"
      cidr_block                 = "10.0.0.0/24"
      ipv6_cidr_block            = "2001:db8:0:1::/64"
      available_ip_address_count = 200
    }
  }

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      id                         = "subnet-0aaaaaaaaaaaaaaa2"
      vpc_id                     = "vpc-0123456789abcdef0"
      availability_zone          = "eu-west-1b"
      cidr_block                 = "10.0.1.0/24"
      ipv6_cidr_block            = "2001:db8:0:2::/64"
      available_ip_address_count = 200
    }
  }

  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]
      ip_address_type = "dualstack"
    }
    target_groups = {
      api = {
        target_type     = "ip"
        protocol        = "HTTP"
        port            = 8080
        ip_address_type = "ipv6"
        targets = {
          a = { target_id = "2001:db8:0:1::10" }
        }
      }
    }
  }

  assert {
    condition     = aws_lb.this.ip_address_type == "dualstack" && aws_lb_target_group.this["api"].ip_address_type == "ipv6"
    error_message = "Dualstack load balancer with an IPv6 target group is wrong."
  }
}

run "logs_off_gives_null_policy" {
  command = plan

  variables {
    access_logs = { enabled = false }
  }

  assert {
    condition     = output.access_logs_bucket_policy_statement_json == null && length(aws_lb.this.access_logs) == 0
    error_message = "With access logs off, no log block and a null policy are expected."
  }
}

run "grpc_behind_https" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "ip", protocol = "HTTP", port = 50051, protocol_version = "GRPC" }
    }
  }

  assert {
    condition     = aws_lb_target_group.this["api"].health_check[0].path == "/AWS.ALB/healthcheck" && aws_lb_target_group.this["api"].health_check[0].matcher == "12"
    error_message = "GRPC target groups must default to the gRPC health check path and matcher."
  }
}

run "health_check_matcher_ranges_accepted" {
  command = plan

  variables {
    target_groups = {
      api  = { target_type = "instance", protocol = "HTTP", port = 8080, health_check = { matcher = "200-499,302" } }
      grpc = { target_type = "ip", protocol = "HTTP", port = 50051, protocol_version = "GRPC", health_check = { matcher = "0-99" } }
    }
  }

  assert {
    condition     = aws_lb_target_group.this["api"].health_check[0].matcher == "200-499,302" && aws_lb_target_group.this["grpc"].health_check[0].matcher == "0-99"
    error_message = "Matchers at the edges of the AWS ranges must be accepted and passed through."
  }
}

# ---------------------------------------------------------------------------
# Baseline: names, tags, alarms
# ---------------------------------------------------------------------------

run "name_truncation" {
  command = plan

  variables {
    application = "verylongapplicationname"
    name        = "frontend-public"
  }

  assert {
    condition     = aws_lb.this.name == "${substr("verylongapplicationname-dev-frontend-public", 0, 27)}-${substr(md5("verylongapplicationname-dev-frontend-public"), 0, 4)}" && length(aws_lb.this.name) == 32
    error_message = "Load balancer name ${aws_lb.this.name} is not truncated to 27 characters, -, and a 4-character MD5."
  }

  assert {
    condition     = length(aws_lb_target_group.this["api"].name) == 32 && startswith(aws_lb_target_group.this["api"].name, "${substr("verylongapplicationname-dev-frontend-public-api", 0, 27)}-")
    error_message = "Target group name ${aws_lb_target_group.this["api"].name} is not truncated."
  }

  assert {
    condition     = aws_lb.this.tags["Name"] == "verylongapplicationname-dev-frontend-public"
    error_message = "The Name tag must carry the full rendered name."
  }
}

run "target_group_name_hash_covers_replacing_attributes" {
  command = plan

  assert {
    condition     = aws_lb_target_group.this["api"].name == "app-dev-web-api-${substr(md5(jsonencode(["app-dev-web", "api", "instance", "HTTP", 8080, "HTTP1", null, "vpc-0123456789abcdef0"])), 0, 4)}"
    error_message = "Target group name ${aws_lb_target_group.this["api"].name} must hash the name, key, type, protocol, port, protocol version, IP type and VPC."
  }

  assert {
    condition     = can(regex("^[a-zA-Z0-9][a-zA-Z0-9-]{0,30}[a-zA-Z0-9]$", aws_lb_target_group.this["api"].name))
    error_message = "Target group name must be a valid ELB name."
  }
}

run "governance_tags_win" {
  command = plan

  variables {
    tags = {
      Name        = "override"
      Application = "other"
      Environment = "prod"
      ManagedBy   = "Hand"
      CostCenter  = "42"
    }
  }

  assert {
    condition     = aws_lb.this.tags["Name"] == "app-dev-web" && aws_lb.this.tags["Application"] == "app" && aws_lb.this.tags["Environment"] == "dev" && aws_lb.this.tags["ManagedBy"] == "Terraform" && aws_lb.this.tags["CostCenter"] == "42"
    error_message = "Governance tags must win over caller tags; caller metadata must remain."
  }

  assert {
    condition     = aws_lb_target_group.this["api"].tags["Name"] == aws_lb_target_group.this["api"].name && aws_security_group.this[0].tags["Name"] == "app-dev-web-alb" && aws_lb_listener.this["https"].tags["Name"] == "app-dev-web-https" && aws_lb_target_group.this["api"].tags["ManagedBy"] == "Terraform"
    error_message = "Sub-resources must override only Name."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["vpc_https"].tags["Name"] == "app-dev-web-alb-ingress-vpc_https" && aws_vpc_security_group_ingress_rule.this["vpc_https"].tags["Application"] == "app"
    error_message = "Security group rules must be tagged."
  }
}

run "alarms_on_default_keys" {
  command = plan

  variables {
    alarms = { create = true }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["elb_5xx", "target_5xx", "rejected_connections", "target_connection_errors", "unhealthy_hosts__api", "target_response_time__api"])
    error_message = "Default alarm keys are wrong: ${jsonencode(keys(output.alarm_arns))}."
  }
}

run "alarms_disabled_keys_skipped" {
  command = plan

  variables {
    alarms = {
      create     = true
      disabled   = ["elb_5xx", "target_response_time__api"]
      thresholds = { target_5xx = 100 }
    }
  }

  assert {
    condition     = !contains(keys(output.alarm_arns), "elb_5xx") && !contains(keys(output.alarm_arns), "target_response_time__api") && contains(keys(output.alarm_arns), "target_5xx")
    error_message = "disabled keys must be skipped."
  }
}

run "alarm_dimensions_match_arn_suffixes" {
  command = plan

  variables {
    target_groups = {
      api        = { target_type = "instance", protocol = "HTTP", port = 8080 }
      api_canary = { target_type = "ip", protocol = "HTTP", port = 8081 }
      fn = {
        target_type  = "lambda"
        health_check = { enabled = true }
        targets      = { live = { target_id = "arn:aws:lambda:eu-west-1:111122223333:function:app-handler" } }
      }
    }
    alarms = { create = true }
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.dimensions.LoadBalancer == aws_lb.this.arn_suffix && alarm.dimensions.LoadBalancer == "app/app-dev-web/50dc6c495c0c9188"])
    error_message = "Every alarm's LoadBalancer dimension must be the load balancer's arn_suffix: ${jsonencode({ for key, alarm in local.alarms : key => alarm.dimensions })}."
  }

  assert {
    condition = alltrue([
      for key, alarm in local.alarms : length(split("__", key)) == 1 ? !contains(keys(alarm.dimensions), "TargetGroup") : alarm.dimensions.TargetGroup == aws_lb_target_group.this[split("__", key)[1]].arn_suffix
    ])
    error_message = "Per-group alarms must use their own group's arn_suffix as TargetGroup; load balancer alarms must have none: ${jsonencode({ for key, alarm in local.alarms : key => alarm.dimensions })}."
  }

  assert {
    condition = (
      local.alarms["unhealthy_hosts__api"].dimensions.TargetGroup == "targetgroup/app-dev-web-api-0000/73e2d6bc24d8a067" &&
      local.alarms["target_response_time__api_canary"].dimensions.TargetGroup == "targetgroup/app-dev-web-api-canar-1111/1a1a1a1a1a1a1a1a" &&
      local.alarms["unhealthy_hosts__fn"].dimensions.TargetGroup == "targetgroup/app-dev-web-fn-2222/2b2b2b2b2b2b2b2b" &&
      local.alarms["lambda_user_errors__fn"].dimensions.TargetGroup == "targetgroup/app-dev-web-fn-2222/2b2b2b2b2b2b2b2b" &&
      local.alarms["lambda_internal_errors__fn"].dimensions.TargetGroup == "targetgroup/app-dev-web-fn-2222/2b2b2b2b2b2b2b2b"
    )
    error_message = "TargetGroup dimensions do not match each group's own suffix: ${jsonencode({ for key, alarm in local.alarms : key => alarm.dimensions })}."
  }

  assert {
    condition     = output.target_group_arn_suffixes == { api = "targetgroup/app-dev-web-api-0000/73e2d6bc24d8a067", api_canary = "targetgroup/app-dev-web-api-canar-1111/1a1a1a1a1a1a1a1a", fn = "targetgroup/app-dev-web-fn-2222/2b2b2b2b2b2b2b2b" }
    error_message = "target_group_arn_suffixes must map each key to its own group's suffix: ${jsonencode(output.target_group_arn_suffixes)}."
  }

  assert {
    condition     = aws_lambda_permission.this["fn/live"].source_arn == "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/app-dev-web-fn-2222/2b2b2b2b2b2b2b2b" && aws_lb_target_group_attachment.this["fn/live"].target_group_arn == "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/app-dev-web-fn-2222/2b2b2b2b2b2b2b2b"
    error_message = "The Lambda permission and attachment must use the fn group's own ARN."
  }
}

run "alarms_unknown_threshold_key" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { not_an_alarm = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled_key" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["lambda_user_errors__api"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_auth_key_without_authenticate" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { auth_errors = 5 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_invalid_sns_topic" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sqs:eu-west-1:111122223333:ops" }
  }

  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------
# Negative: identity and tags
# ---------------------------------------------------------------------------

run "environment_invalid" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "application_with_underscore" {
  command = plan

  variables {
    application = "my_app"
  }

  expect_failures = [var.application]
}

run "name_with_trailing_hyphen" {
  command = plan

  variables {
    name = "web-"
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for index in range(47) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_reserved_prefix" {
  command = plan

  variables {
    tags = { "AWS:Owner" = "x" }
  }

  expect_failures = [var.tags]
}

run "lb_name_starts_with_internal" {
  command = plan

  variables {
    application = "internal"
  }

  expect_failures = [aws_lb.this]
}

run "security_group_name_starts_with_sg" {
  command = plan

  variables {
    application = "sg"
  }

  expect_failures = [aws_security_group.this]
}

# 226 characters of application render app...-dev-web (234 characters); the description
# "Application Load Balancer <rendered>" is then 260 characters, over the EC2 limit of 255.
run "security_group_name_too_long" {
  command = plan

  variables {
    application = join("", [for index in range(226) : "a"])
  }

  expect_failures = [var.security_group]
}

# ---------------------------------------------------------------------------
# Negative: network and subnets
# ---------------------------------------------------------------------------

run "vpc_id_invalid" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-123"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]
    }
  }

  expect_failures = [var.network]
}

run "subnet_id_invalid" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "sn-2"]
    }
  }

  expect_failures = [var.network]
}

run "subnet_count_one" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1"]
    }
  }

  expect_failures = [var.network]
}

run "subnet_ids_repeated" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa1"]
    }
  }

  expect_failures = [var.network]
}

run "ip_address_type_invalid" {
  command = plan

  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]
      ip_address_type = "ipv6"
    }
  }

  expect_failures = [var.network]
}

run "subnets_in_one_az" {
  command = plan

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      id                         = "subnet-0aaaaaaaaaaaaaaa2"
      vpc_id                     = "vpc-0123456789abcdef0"
      availability_zone          = "eu-west-1a"
      cidr_block                 = "10.0.1.0/24"
      ipv6_cidr_block            = ""
      available_ip_address_count = 200
    }
  }

  expect_failures = [aws_lb.this]
}

run "subnet_in_other_vpc" {
  command = plan

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      id                         = "subnet-0aaaaaaaaaaaaaaa2"
      vpc_id                     = "vpc-0fffffffffffffff0"
      availability_zone          = "eu-west-1b"
      cidr_block                 = "10.1.1.0/24"
      ipv6_cidr_block            = ""
      available_ip_address_count = 200
    }
  }

  expect_failures = [data.aws_subnet.this]
}

run "subnet_smaller_than_27" {
  command = plan

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      id                         = "subnet-0aaaaaaaaaaaaaaa2"
      vpc_id                     = "vpc-0123456789abcdef0"
      availability_zone          = "eu-west-1b"
      cidr_block                 = "10.0.1.0/28"
      ipv6_cidr_block            = ""
      available_ip_address_count = 11
    }
  }

  expect_failures = [data.aws_subnet.this]
}

run "subnet_too_few_free_ips" {
  command = plan

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      id                         = "subnet-0aaaaaaaaaaaaaaa2"
      vpc_id                     = "vpc-0123456789abcdef0"
      availability_zone          = "eu-west-1b"
      cidr_block                 = "10.0.1.0/24"
      ipv6_cidr_block            = ""
      available_ip_address_count = 7
    }
  }

  expect_failures = [data.aws_subnet.this]
}

run "dualstack_without_ipv6_subnets" {
  command = plan

  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]
      ip_address_type = "dualstack"
    }
  }

  expect_failures = [data.aws_subnet.this]
}

# ---------------------------------------------------------------------------
# Negative: security groups
# ---------------------------------------------------------------------------

run "security_group_missing" {
  command = plan

  variables {
    security_group = { create = false }
  }

  expect_failures = [var.security_group]
}

run "security_groups_more_than_five" {
  command = plan

  variables {
    security_group = {
      existing_ids = ["sg-0aaaaaaaaaaaaaaa1", "sg-0aaaaaaaaaaaaaaa2", "sg-0aaaaaaaaaaaaaaa3", "sg-0aaaaaaaaaaaaaaa4", "sg-0aaaaaaaaaaaaaaa5"]
    }
  }

  expect_failures = [var.security_group]
}

run "security_group_existing_id_invalid" {
  command = plan

  variables {
    security_group = { existing_ids = ["vpc-0aaaaaaaaaaaaaaa1"] }
  }

  expect_failures = [var.security_group]
}

run "security_group_rules_without_create" {
  command = plan

  variables {
    security_group = {
      create       = false
      existing_ids = ["sg-0aaaaaaaaaaaaaaa1"]
      ingress      = { https = { from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16" } }
    }
  }

  expect_failures = [var.security_group]
}

run "security_group_rule_key_invalid" {
  command = plan

  variables {
    security_group = {
      ingress = { "Https-In" = { from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16" } }
    }
  }

  expect_failures = [var.security_group]
}

run "security_group_rule_two_sources" {
  command = plan

  variables {
    security_group = {
      ingress = { https = { from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16", prefix_list_id = "pl-0123456789abcdef0" } }
    }
  }

  expect_failures = [var.security_group]
}

run "security_group_rule_ports_invalid" {
  command = plan

  variables {
    security_group = {
      egress = { targets = { from_port = 9000, to_port = 8000, cidr_ipv4 = "10.0.0.0/16" } }
    }
  }

  expect_failures = [var.security_group]
}

run "security_group_rule_cidr_invalid" {
  command = plan

  variables {
    security_group = {
      ingress = { https = { from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/33" } }
    }
  }

  expect_failures = [var.security_group]
}

run "public_ingress_on_internal" {
  command = plan

  variables {
    security_group = {
      ingress = { https = { from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0" } }
    }
  }

  expect_failures = [var.security_group]
}

run "public_ipv6_ingress_on_internal" {
  command = plan

  variables {
    security_group = {
      ingress = { https = { from_port = 443, to_port = 443, cidr_ipv6 = "::/0" } }
    }
  }

  expect_failures = [var.security_group]
}

run "default_vpc_security_group" {
  command = plan

  override_data {
    target = data.aws_security_group.existing["0"]
    values = {
      id     = "sg-0aaaaaaaaaaaaaaa1"
      name   = "default"
      vpc_id = "vpc-0123456789abcdef0"
    }
  }

  variables {
    security_group = { create = false, existing_ids = ["sg-0aaaaaaaaaaaaaaa1"] }
  }

  expect_failures = [data.aws_security_group.existing]
}

run "existing_security_group_other_vpc" {
  command = plan

  override_data {
    target = data.aws_security_group.existing["0"]
    values = {
      id     = "sg-0aaaaaaaaaaaaaaa1"
      name   = "shared"
      vpc_id = "vpc-0fffffffffffffff0"
    }
  }

  variables {
    security_group = { create = false, existing_ids = ["sg-0aaaaaaaaaaaaaaa1"] }
  }

  expect_failures = [data.aws_security_group.existing]
}

# ---------------------------------------------------------------------------
# Negative: load balancer attributes and logs
# ---------------------------------------------------------------------------

run "idle_timeout_out_of_range" {
  command = plan

  variables {
    load_balancer = { idle_timeout = 4001 }
  }

  expect_failures = [var.load_balancer]
}

run "client_keep_alive_out_of_range" {
  command = plan

  variables {
    load_balancer = { client_keep_alive = 59 }
  }

  expect_failures = [var.load_balancer]
}

run "desync_mode_invalid" {
  command = plan

  variables {
    load_balancer = { desync_mitigation_mode = "off" }
  }

  expect_failures = [var.load_balancer]
}

run "xff_mode_invalid" {
  command = plan

  variables {
    load_balancer = { xff_header_processing_mode = "drop" }
  }

  expect_failures = [var.load_balancer]
}

run "access_logs_without_bucket" {
  command = plan

  variables {
    access_logs = { enabled = true }
  }

  expect_failures = [var.access_logs]
}

run "access_logs_bucket_is_arn" {
  command = plan

  variables {
    access_logs = { bucket = "arn:aws:s3:::app-alb-logs" }
  }

  expect_failures = [var.access_logs]
}

run "access_logs_prefix_awslogs" {
  command = plan

  variables {
    access_logs = { bucket = "app-alb-logs", prefix = "edge/AWSLogs" }
  }

  expect_failures = [var.access_logs]
}

run "connection_logs_without_bucket" {
  command = plan

  variables {
    connection_logs = { enabled = true }
  }

  expect_failures = [var.connection_logs]
}

run "connection_logs_bucket_invalid" {
  command = plan

  variables {
    connection_logs = { enabled = true, bucket = "Bad_Bucket" }
  }

  expect_failures = [var.connection_logs]
}

run "connection_logs_prefix_awslogs" {
  command = plan

  variables {
    connection_logs = { enabled = true, bucket = "app-alb-logs", prefix = "AWSLogs" }
  }

  expect_failures = [var.connection_logs]
}

run "health_check_logs_without_bucket" {
  command = plan

  variables {
    health_check_logs = { enabled = true }
  }

  expect_failures = [var.health_check_logs]
}

run "health_check_logs_bucket_invalid" {
  command = plan

  variables {
    health_check_logs = { enabled = true, bucket = "x" }
  }

  expect_failures = [var.health_check_logs]
}

run "health_check_logs_prefix_awslogs" {
  command = plan

  variables {
    health_check_logs = { enabled = true, bucket = "app-alb-logs", prefix = "hc/AWSLogs/x" }
  }

  expect_failures = [var.health_check_logs]
}

# ---------------------------------------------------------------------------
# Negative: target groups and targets
# ---------------------------------------------------------------------------

run "target_group_key_invalid" {
  command = plan

  variables {
    target_groups = {
      Api = { target_type = "instance", protocol = "HTTP", port = 8080 }
    }
    listeners = {}
  }

  expect_failures = [var.target_groups]
}

run "target_type_alb_rejected" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "alb", protocol = "HTTP", port = 80 }
    }
  }

  expect_failures = [var.target_groups]
}

run "target_group_without_protocol" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", port = 8080 }
    }
  }

  expect_failures = [var.target_groups]
}

run "target_group_tcp_protocol" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "ip", protocol = "TCP", port = 8080 }
    }
  }

  expect_failures = [var.target_groups]
}

run "lambda_with_protocol_and_port" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080 }
      fn  = { target_type = "lambda", protocol = "HTTP", port = 80 }
    }
  }

  expect_failures = [var.target_groups]
}

run "lambda_with_two_targets" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080 }
      fn = {
        target_type = "lambda"
        targets = {
          a = { target_id = "arn:aws:lambda:eu-west-1:111122223333:function:one" }
          b = { target_id = "arn:aws:lambda:eu-west-1:111122223333:function:two" }
        }
      }
    }
  }

  expect_failures = [var.target_groups]
}

run "lambda_with_health_check_protocol" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080 }
      fn  = { target_type = "lambda", health_check = { enabled = true, protocol = "HTTP" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "lambda_target_with_wrong_service_arn" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080 }
      fn = {
        target_type = "lambda"
        targets     = { live = { target_id = "arn:aws:sqs:eu-west-1:111122223333:queue" } }
      }
    }
  }

  expect_failures = [var.target_groups]
}

run "instance_target_with_ip" {
  command = plan

  variables {
    target_groups = {
      api = {
        target_type = "instance"
        protocol    = "HTTP"
        port        = 8080
        targets     = { a = { target_id = "10.0.0.5" } }
      }
    }
  }

  expect_failures = [var.target_groups]
}

run "ip_target_invalid_address" {
  command = plan

  variables {
    target_groups = {
      api = {
        target_type = "ip"
        protocol    = "HTTP"
        port        = 8080
        targets     = { a = { target_id = "10.0.0.256" } }
      }
    }
  }

  expect_failures = [var.target_groups]
}

run "availability_zone_on_instance_target" {
  command = plan

  variables {
    target_groups = {
      api = {
        target_type = "instance"
        protocol    = "HTTP"
        port        = 8080
        targets     = { a = { target_id = "i-0123456789abcdef0", availability_zone = "all" } }
      }
    }
  }

  expect_failures = [var.target_groups]
}

run "target_port_out_of_range" {
  command = plan

  variables {
    target_groups = {
      api = {
        target_type = "instance"
        protocol    = "HTTP"
        port        = 8080
        targets     = { a = { target_id = "i-0123456789abcdef0", port = 70000 } }
      }
    }
  }

  expect_failures = [var.target_groups]
}

run "protocol_version_invalid" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, protocol_version = "HTTP3" }
    }
  }

  expect_failures = [var.target_groups]
}

run "ip_address_type_on_instance_group" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, ip_address_type = "ipv4" }
    }
  }

  expect_failures = [var.target_groups]
}

run "ipv6_target_group_on_ipv4_lb" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "ip", protocol = "HTTP", port = 8080, ip_address_type = "ipv6" }
    }
  }

  expect_failures = [var.target_groups]
}

run "anomaly_mitigation_without_weighted_random" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, load_balancing_anomaly_mitigation = "on" }
    }
  }

  expect_failures = [var.target_groups]
}

run "cross_zone_value_invalid" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, load_balancing_cross_zone_enabled = "yes" }
    }
  }

  expect_failures = [var.target_groups]
}

run "deregistration_delay_out_of_range" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, deregistration_delay = 3601 }
    }
  }

  expect_failures = [var.target_groups]
}

run "slow_start_out_of_range" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, slow_start = 10 }
    }
  }

  expect_failures = [var.target_groups]
}

run "health_check_tcp" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, health_check = { protocol = "TCP" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "health_check_disabled_on_instance_group" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, health_check = { enabled = false } }
    }
  }

  expect_failures = [var.target_groups]
}

run "health_check_interval_out_of_range" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, health_check = { interval = 4 } }
    }
  }

  expect_failures = [var.target_groups]
}

run "health_check_timeout_out_of_range" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, health_check = { timeout = 121 } }
    }
  }

  expect_failures = [var.target_groups]
}

run "health_check_threshold_out_of_range" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, health_check = { healthy_threshold = 11 } }
    }
  }

  expect_failures = [var.target_groups]
}

run "health_check_matcher_out_of_range_http" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, protocol_version = "HTTP2", health_check = { matcher = "200,500" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "health_check_matcher_out_of_range_grpc" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "ip", protocol = "HTTP", port = 50051, protocol_version = "GRPC", health_check = { matcher = "0-100" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "app_cookie_reserved_prefix" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, stickiness = { type = "app_cookie", cookie_name = "AWSALBTGSESSION" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "lb_cookie_with_cookie_name" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, stickiness = { type = "lb_cookie", cookie_name = "SESSION" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "target_group_health_invalid" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "instance", protocol = "HTTP", port = 8080, target_group_health = { dns_failover = { minimum_healthy_targets_percentage = "150" } } }
    }
  }

  expect_failures = [var.target_groups]
}

# ---------------------------------------------------------------------------
# Negative: listeners, TLS and mutual authentication
# ---------------------------------------------------------------------------

run "listener_key_invalid" {
  command = plan

  variables {
    listeners = {
      HTTPS = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "listener_protocol_invalid" {
  command = plan

  variables {
    listeners = {
      tcp = {
        port           = 443
        protocol       = "TCP"
        default_action = { fixed_response = { content_type = "text/plain", status_code = "404" } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "listener_ports_repeated" {
  command = plan

  variables {
    listeners = {
      a = {
        port           = 80
        protocol       = "HTTP"
        default_action = { fixed_response = { content_type = "text/plain", status_code = "404" } }
      }
      b = {
        port           = 80
        protocol       = "HTTP"
        default_action = { fixed_response = { content_type = "text/plain", status_code = "404" } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "https_without_certificate" {
  command = plan

  variables {
    listeners = {
      https = {
        port           = 443
        protocol       = "HTTPS"
        default_action = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "http_with_certificate" {
  command = plan

  variables {
    listeners = {
      http = {
        port            = 80
        protocol        = "HTTP"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { redirect = { protocol = "HTTPS", port = "443" } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "http_with_ssl_policy" {
  command = plan

  variables {
    listeners = {
      http = {
        port           = 80
        protocol       = "HTTP"
        ssl_policy     = "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09"
        default_action = { redirect = { protocol = "HTTPS", port = "443" } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "http_with_request_header_names" {
  command = plan

  variables {
    listeners = {
      http = {
        port                 = 80
        protocol             = "HTTP"
        request_header_names = { tls_version = "X-Tls" }
        default_action       = { redirect = { protocol = "HTTPS", port = "443" } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "certificate_wrong_service_arn" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:iam::111122223333:server-certificate/web"
        default_action  = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "ssl_policy_legacy" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        ssl_policy      = "ELBSecurityPolicy-2016-08"
        default_action  = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "ssl_policy_backend_only" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        ssl_policy      = "ELBSecurityPolicy-TLS13-1-2-CNSA2-INTEROP3-FIPS-PQ-2026-07"
        default_action  = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "too_many_additional_certificates" {
  command = plan

  variables {
    listeners = {
      https = {
        port                        = 443
        protocol                    = "HTTPS"
        certificate_arn             = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        additional_certificate_arns = { for index in range(26) : "cert${index}" => "arn:aws:acm:eu-west-1:111122223333:certificate/${format("%08d", index)}-1234-1234-1234-123456789012" }
        default_action              = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "certificate_in_other_region" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [aws_lb_listener.this]
}

run "certificate_in_other_account" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:000000000000:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [aws_lb_listener.this]
}

run "additional_certificate_in_other_region" {
  command = plan

  variables {
    listeners = {
      https = {
        port                        = 443
        protocol                    = "HTTPS"
        certificate_arn             = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        additional_certificate_arns = { other = "arn:aws:acm:us-east-1:111122223333:certificate/22345678-1234-1234-1234-123456789012" }
        default_action              = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [aws_lb_listener_certificate.this]
}

run "verify_without_trust_store" {
  command = plan

  variables {
    listeners = {
      https = {
        port                  = 443
        protocol              = "HTTPS"
        certificate_arn       = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        mutual_authentication = { mode = "verify" }
        default_action        = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "passthrough_with_trust_store" {
  command = plan

  variables {
    listeners = {
      https = {
        port                  = 443
        protocol              = "HTTPS"
        certificate_arn       = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        mutual_authentication = { mode = "passthrough", trust_store_arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:truststore/clients/0123456789abcdef" }
        default_action        = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "verify_options_without_verify" {
  command = plan

  variables {
    listeners = {
      https = {
        port                  = 443
        protocol              = "HTTPS"
        certificate_arn       = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        mutual_authentication = { mode = "passthrough", ignore_client_certificate_expiry = true }
        default_action        = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "three_verify_listeners" {
  command = plan

  variables {
    listeners = {
      for index in range(3) : "https${index}" => {
        port                  = 443 + index
        protocol              = "HTTPS"
        certificate_arn       = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        mutual_authentication = { mode = "verify", trust_store_arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:truststore/clients/0123456789abcdef" }
        default_action        = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "response_headers_invalid" {
  command = plan

  variables {
    listeners = {
      https = {
        port             = 443
        protocol         = "HTTPS"
        certificate_arn  = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        response_headers = { x_content_type_options = "sniff" }
        default_action   = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

# ---------------------------------------------------------------------------
# Negative: actions
# ---------------------------------------------------------------------------

run "action_without_terminal_step" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = {}
      }
    }
  }

  expect_failures = [var.listeners]
}

run "action_with_two_terminal_steps" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action = {
          forward        = { target_groups = { api = {} } }
          fixed_response = { content_type = "text/plain", status_code = "404" }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "http_listener_forwards" {
  command = plan

  variables {
    listeners = {
      http = {
        port           = 80
        protocol       = "HTTP"
        default_action = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "authenticate_on_http" {
  command = plan

  variables {
    listeners = {
      http = {
        port     = 80
        protocol = "HTTP"
        default_action = {
          authenticate_cognito = {
            user_pool_arn       = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_AbCdEf123"
            user_pool_client_id = "client123"
            user_pool_domain    = "auth.example.com"
          }
          fixed_response = { content_type = "text/plain", status_code = "200" }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "forward_without_target_groups" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = {} } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "forward_with_six_target_groups" {
  command = plan

  variables {
    target_groups = { for index in range(6) : "tg${index}" => { target_type = "instance", protocol = "HTTP", port = 8080 + index } }
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = { for index in range(6) : "tg${index}" => {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "forward_weight_out_of_range" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = { api = { weight = 1000 } } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "forward_stickiness_out_of_range" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = { api = {} }, stickiness_duration = 604801 } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "forward_unknown_target_group" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = { web = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

# GRPC target groups are allowed only behind HTTPS listeners. HTTP listeners cannot forward at all,
# so the HTTP-forward rule of var.listeners rejects this case; there is no separate GRPC rule.
run "grpc_behind_http" {
  command = plan

  variables {
    target_groups = {
      api = { target_type = "ip", protocol = "HTTP", port = 50051, protocol_version = "GRPC" }
    }
    listeners = {
      http = {
        port           = 80
        protocol       = "HTTP"
        default_action = { forward = { target_groups = { api = {} } } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "redirect_status_invalid" {
  command = plan

  variables {
    listeners = {
      http = {
        port           = 80
        protocol       = "HTTP"
        default_action = { redirect = { protocol = "HTTPS", port = "443", status_code = "HTTP_307" } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "redirect_port_invalid" {
  command = plan

  variables {
    listeners = {
      http = {
        port           = 80
        protocol       = "HTTP"
        default_action = { redirect = { protocol = "HTTPS", port = "99999" } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "fixed_response_status_invalid" {
  command = plan

  variables {
    listeners = {
      http = {
        port           = 80
        protocol       = "HTTP"
        default_action = { fixed_response = { content_type = "text/plain", status_code = "302" } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "fixed_response_content_type_invalid" {
  command = plan

  variables {
    listeners = {
      http = {
        port           = 80
        protocol       = "HTTP"
        default_action = { fixed_response = { content_type = "image/png", status_code = "200" } }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "cognito_wrong_service_arn" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action = {
          authenticate_cognito = {
            user_pool_arn       = "arn:aws:iam::111122223333:role/pool"
            user_pool_client_id = "client123"
            user_pool_domain    = "auth.example.com"
          }
          forward = { target_groups = { api = {} } }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "cognito_session_timeout_out_of_range" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action = {
          authenticate_cognito = {
            user_pool_arn       = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/eu-west-1_AbCdEf123"
            user_pool_client_id = "client123"
            user_pool_domain    = "auth.example.com"
            session_timeout     = 604801
          }
          forward = { target_groups = { api = {} } }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

# ---------------------------------------------------------------------------
# Negative: listener rules
# ---------------------------------------------------------------------------

run "rule_priority_out_of_range" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = { api = {} } } }
        rules = {
          a = { priority = 50001, conditions = { path_pattern = { values = ["/a"] } }, action = { forward = { target_groups = { api = {} } } } }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "rule_priority_repeated" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = { api = {} } } }
        rules = {
          a = { priority = 10, conditions = { path_pattern = { values = ["/a"] } }, action = { forward = { target_groups = { api = {} } } } }
          b = { priority = 10, conditions = { path_pattern = { values = ["/b"] } }, action = { forward = { target_groups = { api = {} } } } }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "rule_without_conditions" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = { api = {} } } }
        rules = {
          a = { priority = 10, conditions = {}, action = { forward = { target_groups = { api = {} } } } }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "rule_more_than_five_condition_values" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = { api = {} } } }
        rules = {
          a = {
            priority   = 10
            conditions = { path_pattern = { values = ["/a", "/b", "/c", "/d"] }, host_header = { values = ["a.example.com", "b.example.com"] } }
            action     = { forward = { target_groups = { api = {} } } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}

run "rule_values_and_regex_values" {
  command = plan

  variables {
    listeners = {
      https = {
        port            = 443
        protocol        = "HTTPS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
        default_action  = { forward = { target_groups = { api = {} } } }
        rules = {
          a = {
            priority   = 10
            conditions = { path_pattern = { values = ["/a"], regex_values = ["^/a$"] } }
            action     = { forward = { target_groups = { api = {} } } }
          }
        }
      }
    }
  }

  expect_failures = [var.listeners]
}
