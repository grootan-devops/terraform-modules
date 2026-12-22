# Unit tests: mock provider only, no AWS access. Account 111122223333, Region eu-west-1.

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
      region = "eu-west-1"
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id                     = "vpc-0123456789abcdef0"
      availability_zone          = "eu-west-1a"
      available_ip_address_count = 250
    }
  }

  mock_data "aws_availability_zone" {
    defaults = {
      zone_type = "availability-zone"
    }
  }

  mock_data "aws_security_group" {
    defaults = {
      name   = "shop-dev-shared"
      vpc_id = "vpc-0123456789abcdef0"
    }
  }

  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      vpc_id                     = "vpc-0123456789abcdef0"
      availability_zone          = "eu-west-1b"
      available_ip_address_count = 250
    }
  }

  override_data {
    target = data.aws_subnet.this["2"]
    values = {
      vpc_id                     = "vpc-0123456789abcdef0"
      availability_zone          = "eu-west-1c"
      available_ip_address_count = 250
    }
  }

  override_data {
    target = data.aws_subnet.this["b"]
    values = {
      vpc_id                     = "vpc-0123456789abcdef0"
      availability_zone          = "eu-west-1b"
      available_ip_address_count = 250
    }
  }

  mock_resource "aws_lb" {
    defaults = {
      arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/net/shop-dev-edge/50dc6c495c0c9188"
      id         = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/net/shop-dev-edge/50dc6c495c0c9188"
      arn_suffix = "net/shop-dev-edge/50dc6c495c0c9188"
      dns_name   = "shop-dev-edge-50dc6c495c0c9188.elb.eu-west-1.amazonaws.com"
      zone_id    = "Z2IFOLAFXWLO4F"
    }
  }

  mock_resource "aws_lb_target_group" {
    defaults = {
      arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/shop-dev-edge-tg/1111111111111111"
      arn_suffix = "targetgroup/shop-dev-edge-tg/1111111111111111"
    }
  }

  mock_resource "aws_lb_listener" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:listener/net/shop-dev-edge/50dc6c495c0c9188/2222222222222222"
    }
  }

  mock_resource "aws_lb_listener_rule" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:listener-rule/net/shop-dev-edge/50dc6c495c0c9188/2222222222222222/3333333333333333"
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
      arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:shop-dev-edge"
    }
  }

  override_resource {
    target = aws_lb_target_group.this["app"]
    values = {
      arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/shop-dev-edge-app/aaaaaaaaaaaaaaaa"
      arn_suffix = "targetgroup/shop-dev-edge-app/aaaaaaaaaaaaaaaa"
    }
  }

  override_resource {
    target = aws_lb_target_group.this["web"]
    values = {
      arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/shop-dev-edge-web/bbbbbbbbbbbbbbbb"
      arn_suffix = "targetgroup/shop-dev-edge-web/bbbbbbbbbbbbbbbb"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "edge"

  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  }

  access_logs = {
    bucket = "shop-dev-lb-logs"
  }

  target_groups = {
    app = {
      protocol    = "TCP"
      port        = 8443
      target_type = "ip"
      targets = {
        a = { target_id = "10.0.1.10" }
      }
    }
  }

  listeners = {
    tls = {
      port            = 443
      protocol        = "TLS"
      certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
      default_action = {
        target_groups = { app = {} }
      }
    }
  }
}

# ---------------------------------------------------------------------------
# Positive runs (spec section 10)
# ---------------------------------------------------------------------------

run "minimal_tls_internal" {
  command = plan

  assert {
    condition     = aws_lb.this.name == "shop-dev-edge" && aws_lb.this.load_balancer_type == "network" && aws_lb.this.internal
    error_message = "The load balancer must be an internal network load balancer named shop-dev-edge."
  }

  assert {
    condition     = aws_lb.this.enable_deletion_protection && !aws_lb.this.enable_cross_zone_load_balancing && !aws_lb.this.enable_zonal_shift && aws_lb.this.dns_record_client_routing_policy == "any_availability_zone"
    error_message = "Defaults: deletion protection on, cross-zone off, zonal shift off, any_availability_zone."
  }

  assert {
    condition     = length(aws_security_group.this) == 1 && aws_security_group.this[0].name == "shop-dev-edge" && aws_lb.this.security_groups == toset(["sg-0123456789abcdef0"])
    error_message = "A module security group must be created and attached."
  }

  assert {
    condition     = aws_lb.this.enforce_security_group_inbound_rules_on_private_link_traffic == "on"
    error_message = "PrivateLink inbound rule enforcement must default to on."
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) == 0 && length(aws_vpc_security_group_egress_rule.this) == 0
    error_message = "The security group must have no rules by default (default deny)."
  }

  assert {
    condition     = aws_lb_listener.this["tls"].ssl_policy == "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09"
    error_message = "TLS listeners must default to ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09."
  }

  assert {
    condition     = aws_lb_listener.this["tls"].default_action[0].type == "forward" && length(aws_lb_listener.this["tls"].default_action[0].forward[0].target_group) == 1
    error_message = "The listener must forward to the app target group."
  }

  assert {
    condition = (
      aws_lb_target_group.this["app"].health_check[0].protocol == "TCP" &&
      aws_lb_target_group.this["app"].health_check[0].interval == 30 &&
      aws_lb_target_group.this["app"].health_check[0].healthy_threshold == 5 &&
      aws_lb_target_group.this["app"].health_check[0].unhealthy_threshold == 2 &&
      aws_lb_target_group.this["app"].health_check[0].port == "traffic-port"
    )
    error_message = "Health checks must default to the AWS API defaults (TCP, 30 s, 5 healthy, 2 unhealthy, traffic-port)."
  }

  assert {
    condition     = aws_lb_target_group.this["app"].deregistration_delay == "300" && aws_lb_target_group.this["app"].proxy_protocol_v2 == false && aws_lb_target_group.this["app"].vpc_id == "vpc-0123456789abcdef0"
    error_message = "Target group defaults: deregistration delay 300, proxy protocol v2 off, network.vpc_id."
  }

  assert {
    condition     = startswith(aws_lb_target_group.this["app"].name, "shop-dev-edge-app-") && length(aws_lb_target_group.this["app"].name) == 22
    error_message = "Target group names are <rendered>-<key>-<4 hash characters>."
  }

  assert {
    condition     = aws_lb_target_group_attachment.this["app/a"].target_id == "10.0.1.10"
    error_message = "The attachment is keyed <target group>/<target>."
  }

  assert {
    condition     = aws_lb.this.access_logs[0].enabled && aws_lb.this.access_logs[0].bucket == "shop-dev-lb-logs"
    error_message = "Access logs must be on, to the caller's bucket."
  }

  assert {
    condition = alltrue([for t in [aws_lb.this.tags, aws_lb_target_group.this["app"].tags, aws_lb_listener.this["tls"].tags, aws_security_group.this[0].tags] :
    t["Application"] == "shop" && t["Environment"] == "dev" && t["ManagedBy"] == "Terraform" && can(t["Name"])])
    error_message = "Every taggable resource carries the four mandatory tags."
  }

  assert {
    condition     = output.endpoint == output.dns_name && output.zone_id == "Z2IFOLAFXWLO4F" && output.arn_suffix == "net/shop-dev-edge/50dc6c495c0c9188"
    error_message = "endpoint equals dns_name; zone_id and arn_suffix come from the load balancer."
  }

  assert {
    condition     = output.security_group_id == "sg-0123456789abcdef0" && output.security_group_ids == tolist(["sg-0123456789abcdef0"])
    error_message = "security_group_id and security_group_ids name the module group."
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "Alarms are off by default."
  }

  assert {
    condition = (
      jsondecode(output.access_logs_bucket_policy_statement_json).Statement[1].Resource == "arn:aws:s3:::shop-dev-lb-logs/AWSLogs/111122223333/*" &&
      jsondecode(output.access_logs_bucket_policy_statement_json).Statement[0].Resource == "arn:aws:s3:::shop-dev-lb-logs" &&
      jsondecode(output.access_logs_bucket_policy_statement_json).Statement[1].Condition.StringEquals["s3:x-amz-acl"] == "bucket-owner-full-control" &&
      jsondecode(output.access_logs_bucket_policy_statement_json).Statement[1].Condition.ArnLike["aws:SourceArn"] == "arn:aws:logs:eu-west-1:111122223333:*"
    )
    error_message = "The bucket policy statements must scope to the bucket, the AWSLogs path, the account and the Region."
  }

  assert {
    condition = alltrue(flatten([for s in jsondecode(output.access_logs_bucket_policy_statement_json).Statement : [
      for a in flatten([s.Action]) : !strcontains(a, "*")
    ]]))
    error_message = "The bucket policy must not contain a wildcard action."
  }

  assert {
    condition = (
      jsondecode(output.access_logs_key_policy_statement_json).Statement[0].Principal.Service == "delivery.logs.amazonaws.com" &&
      jsondecode(output.access_logs_key_policy_statement_json).Statement[0].Condition.StringEquals["aws:SourceAccount"] == "111122223333" &&
      jsondecode(output.access_logs_key_policy_statement_json).Statement[0].Condition.ArnLike["aws:SourceArn"] == "arn:aws:logs:eu-west-1:111122223333:*"
    )
    error_message = "The key policy statement names delivery.logs.amazonaws.com scoped to the account (aws:SourceAccount) and to the log delivery source in the Region (aws:SourceArn)."
  }

  # security/kms service_principals rejects wildcard actions, so the key statement lists the
  # exact actions the README tells the caller to pass there.
  assert {
    condition = jsondecode(output.access_logs_key_policy_statement_json).Statement[0].Action == [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncryptFrom",
      "kms:ReEncryptTo",
      "kms:GenerateDataKey",
      "kms:GenerateDataKeyWithoutPlaintext",
      "kms:DescribeKey",
    ]
    error_message = "The key policy statement must list the seven exact log delivery actions."
  }

  assert {
    condition     = alltrue([for a in jsondecode(output.access_logs_key_policy_statement_json).Statement[0].Action : can(regex("^kms:[A-Za-z0-9]+$", a))])
    error_message = "The key policy statement must not contain a wildcard action (security/kms rejects them)."
  }
}

# The key statement's aws:SourceArn follows the caller's partition, Region and account, and
# equals the bucket policy value, so both policies scope log delivery the same way.
run "access_logs_key_statement_source_arn" {
  command = plan

  variables {
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws-us-gov:acm:us-gov-west-1:444455556666:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {} } }
      }
    }
  }

  override_data {
    target = data.aws_partition.current
    values = {
      partition  = "aws-us-gov"
      dns_suffix = "amazonaws.com"
    }
  }

  override_data {
    target = data.aws_region.current
    values = {
      region = "us-gov-west-1"
    }
  }

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "444455556666"
      arn        = "arn:aws-us-gov:iam::444455556666:role/terraform"
      user_id    = "AROAEXAMPLE"
    }
  }

  assert {
    condition = (
      jsondecode(output.access_logs_key_policy_statement_json).Statement[0].Condition.ArnLike["aws:SourceArn"] == "arn:aws-us-gov:logs:us-gov-west-1:444455556666:*" &&
      jsondecode(output.access_logs_key_policy_statement_json).Statement[0].Condition.StringEquals["aws:SourceAccount"] == "444455556666"
    )
    error_message = "The key statement must scope aws:SourceArn to arn:<partition>:logs:<region>:<account>:* and aws:SourceAccount to the caller account."
  }

  assert {
    condition = alltrue([for s in jsondecode(output.access_logs_bucket_policy_statement_json).Statement :
      s.Condition.ArnLike["aws:SourceArn"] == jsondecode(output.access_logs_key_policy_statement_json).Statement[0].Condition.ArnLike["aws:SourceArn"]
    ])
    error_message = "The key statement's aws:SourceArn must equal the bucket policy's."
  }

  assert {
    condition     = length(jsondecode(output.access_logs_key_policy_statement_json).Statement[0].Action) == 7 && keys(jsondecode(output.access_logs_key_policy_statement_json).Statement[0].Condition) == ["ArnLike", "StringEquals"]
    error_message = "The key statement keeps the seven exact actions and carries only the ArnLike and StringEquals conditions."
  }
}

run "tcp_only_logs_off" {
  command = plan

  variables {
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port           = 5432
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
      }
    }
  }

  assert {
    condition     = length(aws_lb.this.access_logs) == 0 && output.access_logs_bucket_policy_statement_json == null && output.access_logs_key_policy_statement_json == null
    error_message = "With access logs off there is no access_logs block and no policy output."
  }

  assert {
    condition     = aws_lb_listener.this["tcp"].certificate_arn == null && aws_lb_listener.this["tcp"].protocol == "TCP" && length(aws_lb_listener.this["tcp"].mutual_authentication) == 0
    error_message = "A TCP listener has no certificate and no mutual authentication."
  }
}

run "subnet_mappings_eip_internet_facing" {
  command = plan

  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      internet_facing = true
      subnet_mappings = {
        a = { subnet_id = "subnet-0123456789abcdef0", allocation_id = "eipalloc-0123456789abcdef0" }
        b = { subnet_id = "subnet-0123456789abcdef1", allocation_id = "eipalloc-0123456789abcdef1" }
      }
    }
  }

  assert {
    condition     = !aws_lb.this.internal && length(aws_lb.this.subnet_mapping) == 2
    error_message = "An internet-facing load balancer with two subnet mappings."
  }

  assert {
    condition     = contains([for m in aws_lb.this.subnet_mapping : m.allocation_id], "eipalloc-0123456789abcdef0")
    error_message = "The Elastic IP allocation must reach the subnet mapping."
  }
}

run "subnet_mappings_private_ip_internal" {
  command = plan

  variables {
    network = {
      vpc_id = "vpc-0123456789abcdef0"
      subnet_mappings = {
        a = { subnet_id = "subnet-0123456789abcdef0", private_ipv4_address = "10.0.1.5" }
        b = { subnet_id = "subnet-0123456789abcdef1", private_ipv4_address = "10.0.2.5" }
      }
    }
  }

  # A subnet with fewer than 8 free addresses is accepted when the caller picks the private IP.
  override_data {
    target = data.aws_subnet.this["a"]
    values = {
      vpc_id                     = "vpc-0123456789abcdef0"
      availability_zone          = "eu-west-1a"
      available_ip_address_count = 3
    }
  }

  assert {
    condition     = aws_lb.this.internal && contains([for m in aws_lb.this.subnet_mapping : m.private_ipv4_address], "10.0.1.5")
    error_message = "The private IPv4 address must reach the subnet mapping."
  }
}

run "tcp_to_alb_target" {
  command = plan

  variables {
    access_logs = { enabled = false }
    target_groups = {
      alb = {
        protocol     = "TCP"
        port         = 80
        target_type  = "alb"
        health_check = { protocol = "HTTP", path = "/healthz", matcher = "200-399" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
    listeners = {
      http = {
        port           = 80
        protocol       = "TCP"
        default_action = { target_groups = { alb = {} } }
      }
    }
    alarms = { create = true }
  }

  assert {
    condition     = aws_lb_target_group.this["alb"].target_type == "alb" && aws_lb_target_group.this["alb"].deregistration_delay == null && aws_lb_target_group.this["alb"].health_check[0].protocol == "HTTP"
    error_message = "An alb target group sets no attributes and checks health over HTTP."
  }

  assert {
    condition     = !contains(keys(output.alarm_arns), "unhealthy_hosts__alb") && !contains(keys(output.alarm_arns), "healthy_hosts__alb")
    error_message = "No host-count alarms for alb target groups."
  }
}

run "dualstack_rules_ipv6_source_nat" {
  command = plan

  variables {
    network = {
      vpc_id                 = "vpc-0123456789abcdef0"
      subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ip_address_type        = "dualstack"
      ipv6_source_nat_prefix = true
    }
    access_logs = { enabled = false }
    target_groups = {
      app = {
        protocol    = "TCP"
        port        = 8080
        target_type = "ip"
      }
      app6 = {
        protocol        = "TCP"
        port            = 8080
        target_type     = "ip"
        ip_address_type = "ipv6"
        targets = {
          a = { target_id = "2001:db8::10" }
        }
      }
    }
    listeners = {
      tcp = {
        port           = 8080
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
        rules = {
          v6 = {
            priority        = 10
            ip_address_type = "ipv6"
            target_groups   = { app6 = {} }
          }
        }
      }
    }
  }

  assert {
    condition     = aws_lb.this.ip_address_type == "dualstack" && aws_lb.this.enable_prefix_for_ipv6_source_nat == "on"
    error_message = "Dualstack with the IPv6 source NAT prefix on."
  }

  assert {
    condition     = aws_lb_listener_rule.this["tcp/v6"].priority == 10 && one(one(aws_lb_listener_rule.this["tcp/v6"].condition).source_ip).ip_address_type == "ipv6"
    error_message = "The rule matches IPv6 sources at priority 10."
  }

  assert {
    condition     = aws_lb_target_group.this["app6"].ip_address_type == "ipv6"
    error_message = "The IPv6 target group keeps its IP address type."
  }

  assert {
    condition     = keys(output.listener_rule_arns) == ["tcp/v6"]
    error_message = "listener_rule_arns is keyed <listener>/<rule>."
  }
}

run "mtls_verify_listener" {
  command = plan

  variables {
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        additional_certificate_arns = {
          legacy = "arn:aws:acm:eu-west-1:111122223333:certificate/1f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        }
        alpn_policy = "HTTP2Preferred"
        mutual_authentication = {
          trust_store_arn                = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:truststore/shop-ca/1a2b3c4d5e6f7a8b"
          advertise_trust_store_ca_names = true
        }
        default_action = { target_groups = { app = {} } }
      }
    }
  }

  assert {
    condition     = aws_lb_listener.this["tls"].mutual_authentication[0].mode == "verify" && aws_lb_listener.this["tls"].mutual_authentication[0].advertise_trust_store_ca_names == "on"
    error_message = "mTLS runs in verify mode with the trust store."
  }

  assert {
    condition     = aws_lb_listener_certificate.this["tls/legacy"].certificate_arn == "arn:aws:acm:eu-west-1:111122223333:certificate/1f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
    error_message = "Additional certificates are keyed <listener>/<label>."
  }
}

run "security_group_off_internal" {
  command = plan

  variables {
    security_group = { enabled = false }
  }

  assert {
    condition     = length(aws_security_group.this) == 0 && length(aws_vpc_security_group_ingress_rule.this) == 0
    error_message = "With security groups off, no group or rule is created."
  }

  assert {
    condition     = output.security_group_id == null && length(output.security_group_ids) == 0
    error_message = "security_group_id is null and security_group_ids is empty when off."
  }
}

run "existing_security_group_only" {
  command = plan

  variables {
    security_group = {
      create         = false
      additional_ids = ["sg-0aaaaaaaaaaaaaaaa"]
    }
  }

  assert {
    condition     = length(aws_security_group.this) == 0 && aws_lb.this.security_groups == toset(["sg-0aaaaaaaaaaaaaaaa"])
    error_message = "Only the existing security group is attached."
  }

  assert {
    condition     = output.security_group_id == null && output.security_group_ids == tolist(["sg-0aaaaaaaaaaaaaaaa"])
    error_message = "security_group_id is null when the module creates no group."
  }
}

run "weighted_forward_two_target_groups" {
  command = plan

  variables {
    target_groups = {
      app = {
        protocol    = "TCP"
        port        = 8443
        target_type = "ip"
      }
      web = {
        protocol    = "TCP"
        port        = 9443
        target_type = "ip"
      }
    }
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action = {
          target_groups = {
            app = { weight = 80 }
            web = { weight = 20 }
          }
        }
      }
    }
  }

  assert {
    condition     = toset([for tg in aws_lb_listener.this["tls"].default_action[0].forward[0].target_group : tg.weight]) == toset([80, 20])
    error_message = "The forward action carries both weights."
  }

  assert {
    condition     = output.target_group_arn_suffixes == { app = "targetgroup/shop-dev-edge-app/aaaaaaaaaaaaaaaa", web = "targetgroup/shop-dev-edge-web/bbbbbbbbbbbbbbbb" }
    error_message = "target_group_arn_suffixes is keyed by target group key."
  }
}

run "security_group_rules_internet_facing" {
  command = plan

  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      internet_facing = true
    }
    security_group = {
      ingress = {
        tls_any = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0" }
      }
      egress = {
        targets = { ip_protocol = "tcp", from_port = 8443, to_port = 8443, cidr_ipv4 = "10.0.0.0/16" }
      }
    }
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["tls_any"].cidr_ipv4 == "0.0.0.0/0" && aws_vpc_security_group_egress_rule.this["targets"].from_port == 8443
    error_message = "Ingress and egress rules are separate resources keyed by rule key."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["tls_any"].tags["Name"] == "shop-dev-edge-ingress-tls_any"
    error_message = "Rule Name tags are <rendered>-<direction>-<key>."
  }
}

# ---------------------------------------------------------------------------
# Baseline runs (plan B3, B4, B5, B7, B8)
# ---------------------------------------------------------------------------

run "long_name_truncates_with_hash" {
  command = plan

  variables {
    name = "payments-settlement-gateway"
  }

  assert {
    condition     = aws_lb.this.name == "${substr("shop-dev-payments-settlement-gateway", 0, 27)}-${substr(md5("shop-dev-payments-settlement-gateway"), 0, 4)}" && length(aws_lb.this.name) == 32
    error_message = "A rendered name over 32 characters keeps 27 characters, then - and 4 MD5 characters."
  }

  assert {
    condition     = length(aws_lb_target_group.this["app"].name) == 32 && startswith(aws_lb_target_group.this["app"].name, substr("shop-dev-payments-settlement-gateway-app", 0, 27))
    error_message = "Target group names truncate to 27 characters plus - and 4 hash characters."
  }

  assert {
    condition     = output.name == aws_lb.this.name
    error_message = "The name output is the final, truncated name."
  }
}

run "target_group_name_hash_tracks_force_new_attributes" {
  command = plan

  variables {
    target_groups = {
      app = {
        protocol    = "TCP"
        port        = 9443
        target_type = "ip"
      }
    }
  }

  assert {
    condition     = aws_lb_target_group.this["app"].name == "shop-dev-edge-app-${substr(md5(join("|", ["app", "TCP", "9443", "ip", "ipv4", "vpc-0123456789abcdef0"])), 0, 4)}"
    error_message = "The target group hash covers key, protocol, port, target type, IP address type and VPC."
  }
}

run "tag_precedence" {
  command = plan

  variables {
    tags = {
      Name        = "caller-name"
      Application = "caller-app"
      Environment = "caller-env"
      ManagedBy   = "caller"
      Team        = "payments"
    }
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {} } }
        tags            = { Name = "listener-name", ManagedBy = "caller", Owner = "edge-team" }
      }
    }
  }

  assert {
    condition = alltrue([for t in [aws_lb.this.tags, aws_lb_target_group.this["app"].tags, aws_security_group.this[0].tags, aws_lb_listener.this["tls"].tags] :
    t["Application"] == "shop" && t["Environment"] == "dev" && t["ManagedBy"] == "Terraform" && t["Team"] == "payments"])
    error_message = "Governance tags win over caller tags; caller metadata is kept."
  }

  assert {
    condition     = aws_lb.this.tags["Name"] == "shop-dev-edge" && aws_lb_listener.this["tls"].tags["Name"] == "shop-dev-edge-tls" && aws_lb_listener.this["tls"].tags["Owner"] == "edge-team"
    error_message = "Name is the rendered name or the sub-resource name; listener tags are kept."
  }
}

run "environment_prod_same_defaults" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_lb.this.enable_deletion_protection && !aws_lb.this.enable_cross_zone_load_balancing && aws_lb.this.internal && aws_lb.this.name == "shop-prod-edge"
    error_message = "prod uses the same defaults as dev; only the labels change."
  }
}

run "alarms_on_all_keys" {
  command = plan

  variables {
    target_groups = {
      app = {
        protocol    = "TCP"
        port        = 8443
        target_type = "ip"
      }
      web = {
        protocol    = "TLS"
        port        = 9443
        target_type = "ip"
      }
      alb = {
        protocol     = "TCP"
        port         = 80
        target_type  = "alb"
        health_check = { protocol = "HTTP" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { web = {} } }
      }
      tcp = {
        port           = 80
        protocol       = "TCP"
        default_action = { target_groups = { alb = {} } }
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:shop-alerts"
      thresholds    = { tcp_elb_resets = 250 }
    }
  }

  assert {
    condition = toset(keys(output.alarm_arns)) == toset([
      "port_allocation_errors", "tcp_elb_resets", "target_tls_negotiation_errors",
      "unhealthy_hosts__app", "healthy_hosts__app", "unhealthy_hosts__web", "healthy_hosts__web",
    ])
    error_message = "Every documented key is created; none for the alb target group."
  }

  assert {
    condition     = local.alarms["unhealthy_hosts__app"].dimensions.TargetGroup == aws_lb_target_group.this["app"].arn_suffix && local.alarms["unhealthy_hosts__web"].dimensions.TargetGroup == aws_lb_target_group.this["web"].arn_suffix
    error_message = "TargetGroup dimensions equal the target group arn_suffix values."
  }

  assert {
    condition     = alltrue([for a in values(local.alarms) : a.dimensions.LoadBalancer == aws_lb.this.arn_suffix && a.namespace == "AWS/NetworkELB" && a.treat_missing_data == "notBreaching"])
    error_message = "LoadBalancer dimensions equal the load balancer arn_suffix; namespace AWS/NetworkELB; missing data notBreaching."
  }

  assert {
    condition     = local.alarms["tcp_elb_resets"].threshold == 250 && local.alarms["port_allocation_errors"].threshold == 1
    error_message = "thresholds overrides one key; the others keep the module defaults."
  }

  assert {
    condition     = module.alarms.alarm_names["tcp_elb_resets"] == "shop-dev-edge-tcp_elb_resets"
    error_message = "Alarm names come from the alarm child as <rendered>-<key>."
  }

  assert {
    condition     = alltrue([for a in values(module.alarms.alarm_arns) : a == "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:shop-dev-edge"])
    error_message = "alarm_arns re-exports the child output."
  }
}

# Terraform test cannot read a child module's resources, so the SNS wiring is checked
# through the child's outputs: every alarm key reaches the child with the topic set.
# The child's own unit tests check that alarm_actions = [sns_topic_arn].
run "alarms_child_receives_sns_topic" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:shop-alerts"
    }
  }

  assert {
    condition     = var.alarms.sns_topic_arn == "arn:aws:sns:eu-west-1:111122223333:shop-alerts" && toset(keys(module.alarms.alarm_names)) == toset(keys(local.alarms))
    error_message = "The alarm child receives every alarm with the SNS topic."
  }
}

run "alarms_disabled_key_skipped" {
  command = plan

  variables {
    alarms = {
      create   = true
      disabled = ["tcp_elb_resets", "healthy_hosts__app"]
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["port_allocation_errors", "unhealthy_hosts__app"])
    error_message = "disabled skips single keys; no TLS alarm without a TLS target group."
  }
}

# ---------------------------------------------------------------------------
# Negative runs: identity and tags
# ---------------------------------------------------------------------------

run "reject_environment_qa" {
  command = plan
  variables {
    environment = "qa"
  }
  expect_failures = [var.environment]
}

run "reject_application_pattern" {
  command = plan
  variables {
    application = "shop_api"
  }
  expect_failures = [var.application]
}

run "reject_name_pattern" {
  command = plan
  variables {
    name = "-edge"
  }
  expect_failures = [var.name]
}

run "reject_internal_prefix" {
  command = plan
  variables {
    application = "internal"
  }
  expect_failures = [var.application]
}

run "reject_sg_prefix" {
  command = plan
  variables {
    application = "sg"
  }
  expect_failures = [var.application]
}

# 43 caller keys plus the 4 mandatory tags is 47: the cap counts the mandatory tags.
run "reject_too_many_tags" {
  command = plan
  variables {
    tags = { for i in range(43) : "k${i}" => "v" }
  }
  expect_failures = [var.tags]
}

run "reject_aws_tag_prefix" {
  command = plan
  variables {
    tags = { "aws:owner" = "x" }
  }
  expect_failures = [var.tags]
}

# 40 caller keys plus the 4 mandatory tags (44) pass the tags rule; 3 more listener keys make the
# listener's tag set 47, so only the listener tag rule fails.
run "reject_listener_too_many_tags" {
  command = plan
  variables {
    tags = { for i in range(40) : "k${i}" => "v" }
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {} } }
        tags            = { l0 = "v", l1 = "v", l2 = "v" }
      }
    }
  }
  expect_failures = [var.listeners]
}

# ---------------------------------------------------------------------------
# Tag caps and key/value rules on tags and listeners[*].tags
# ---------------------------------------------------------------------------

# Positive limit: 42 caller keys plus the 4 mandatory tags is 46 keys.
run "tags_42_caller_keys_pass" {
  command = plan
  variables {
    tags = { for i in range(42) : "k${i}" => "v" }
  }
  assert {
    condition     = length(aws_lb.this.tags) == 46 && length(aws_lb_listener.this["tls"].tags) == 46
    error_message = "42 caller tags plus the 4 mandatory tags (46 keys) must pass on the load balancer and the listener."
  }
}

# Positive limit: 40 module tags, 2 listener tags and the 4 mandatory tags is 46 keys on the listener.
run "listener_tags_40_plus_2_pass" {
  command = plan
  variables {
    tags = { for i in range(40) : "k${i}" => "v" }
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {} } }
        tags            = { l0 = "v", l1 = "v" }
      }
    }
  }
  assert {
    condition     = length(aws_lb_listener.this["tls"].tags) == 46 && length(aws_lb.this.tags) == 44
    error_message = "40 module tags plus 2 listener tags plus the 4 mandatory tags (46 keys) must pass."
  }
}

# Keys repeated across caller, listener and mandatory tags count once: 42 caller keys, a listener
# that repeats k0, k1, Name and ManagedBy is still 46 distinct keys (50 if counted per map).
run "tags_repeated_keys_counted_once" {
  command = plan
  variables {
    tags = { for i in range(42) : "k${i}" => "v" }
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {} } }
        tags            = { k0 = "listener", k1 = "listener", Name = "listener", ManagedBy = "listener" }
      }
    }
  }
  assert {
    condition     = length(aws_lb_listener.this["tls"].tags) == 46 && aws_lb_listener.this["tls"].tags["k0"] == "listener" && aws_lb_listener.this["tls"].tags["Name"] == "shop-dev-edge-tls"
    error_message = "Repeated keys must count once; listener tags win over caller tags and mandatory tags win over both."
  }
}

# Positive limit: a 128-character key and a 256-character value pass on tags and listener tags.
run "tag_key_value_at_limits" {
  command = plan
  variables {
    tags = { (join("", [for i in range(128) : "a"])) = join("", [for i in range(256) : "v"]) }
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {} } }
        tags            = { (join("", [for i in range(128) : "b"])) = join("", [for i in range(256) : "w"]) }
      }
    }
  }
  assert {
    condition     = length(aws_lb_listener.this["tls"].tags) == 6
    error_message = "A 128-character key and a 256-character value must pass on tags and listener tags."
  }
}

run "reject_tag_key_too_long" {
  command = plan
  variables {
    tags = { (join("", [for i in range(129) : "a"])) = "v" }
  }
  expect_failures = [var.tags]
}

run "reject_tag_value_too_long" {
  command = plan
  variables {
    tags = { Team = join("", [for i in range(257) : "v"]) }
  }
  expect_failures = [var.tags]
}

run "reject_listener_aws_tag_prefix" {
  command = plan
  variables {
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {} } }
        tags            = { "AWS:owner" = "x" }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_listener_tag_key_too_long" {
  command = plan
  variables {
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {} } }
        tags            = { (join("", [for i in range(129) : "a"])) = "v" }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_listener_tag_value_too_long" {
  command = plan
  variables {
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {} } }
        tags            = { Owner = join("", [for i in range(257) : "v"]) }
      }
    }
  }
  expect_failures = [var.listeners]
}

# ---------------------------------------------------------------------------
# Negative runs: network
# ---------------------------------------------------------------------------

run "reject_vpc_id_format" {
  command = plan
  variables {
    network = {
      vpc_id     = "vpc-xyz"
      subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    }
  }
  expect_failures = [var.network]
}

run "reject_both_subnet_inputs" {
  command = plan
  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      subnet_mappings = {
        a = { subnet_id = "subnet-0123456789abcdef2" }
      }
    }
  }
  expect_failures = [var.network]
}

run "reject_no_subnet_input" {
  command = plan
  variables {
    network = {
      vpc_id = "vpc-0123456789abcdef0"
    }
    ha = { multi_az = false }
  }
  expect_failures = [var.network]
}

run "reject_duplicate_subnet_ids" {
  command = plan
  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef0"]
    }
  }
  expect_failures = [var.network]
}

run "reject_subnet_mapping_values" {
  command = plan
  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      internet_facing = true
      subnet_mappings = {
        a = { subnet_id = "subnet-0123456789abcdef0", allocation_id = "eip-123" }
        b = { subnet_id = "subnet-0123456789abcdef1" }
      }
    }
  }
  expect_failures = [var.network]
}

run "reject_eip_on_internal" {
  command = plan
  variables {
    network = {
      vpc_id = "vpc-0123456789abcdef0"
      subnet_mappings = {
        a = { subnet_id = "subnet-0123456789abcdef0", allocation_id = "eipalloc-0123456789abcdef0" }
        b = { subnet_id = "subnet-0123456789abcdef1" }
      }
    }
  }
  expect_failures = [var.network]
}

run "reject_private_ip_on_internet_facing" {
  command = plan
  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      internet_facing = true
      subnet_mappings = {
        a = { subnet_id = "subnet-0123456789abcdef0", private_ipv4_address = "10.0.1.5" }
        b = { subnet_id = "subnet-0123456789abcdef1" }
      }
    }
  }
  expect_failures = [var.network]
}

run "reject_ipv6_address_on_ipv4" {
  command = plan
  variables {
    network = {
      vpc_id = "vpc-0123456789abcdef0"
      subnet_mappings = {
        a = { subnet_id = "subnet-0123456789abcdef0", ipv6_address = "2001:db8::5" }
        b = { subnet_id = "subnet-0123456789abcdef1" }
      }
    }
  }
  expect_failures = [var.network]
}

run "reject_ip_address_type_value" {
  command = plan
  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ip_address_type = "dualstack-without-public-ipv4"
    }
  }
  expect_failures = [var.network]
}

run "reject_source_nat_prefix_without_dualstack" {
  command = plan
  variables {
    network = {
      vpc_id                 = "vpc-0123456789abcdef0"
      subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ipv6_source_nat_prefix = true
    }
  }
  expect_failures = [var.network]
}

run "reject_secondary_ips_out_of_range" {
  command = plan
  variables {
    network = {
      vpc_id                   = "vpc-0123456789abcdef0"
      subnet_ids               = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      secondary_ips_per_subnet = 8
    }
  }
  expect_failures = [var.network]
}

run "reject_subnet_in_other_vpc" {
  command = plan
  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      vpc_id                     = "vpc-0fedcba9876543210"
      availability_zone          = "eu-west-1b"
      available_ip_address_count = 250
    }
  }
  expect_failures = [data.aws_subnet.this]
}

run "reject_duplicate_availability_zone" {
  command = plan
  override_data {
    target = data.aws_subnet.this["1"]
    values = {
      vpc_id                     = "vpc-0123456789abcdef0"
      availability_zone          = "eu-west-1a"
      available_ip_address_count = 250
    }
  }
  expect_failures = [aws_lb.this]
}

run "reject_single_az_with_multi_az" {
  command = plan
  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0123456789abcdef0"]
    }
  }
  expect_failures = [var.ha]
}

run "reject_local_zone_subnet" {
  command = plan
  override_data {
    target = data.aws_availability_zone.this["1"]
    values = {
      zone_type = "local-zone"
    }
  }
  expect_failures = [data.aws_availability_zone.this]
}

run "reject_subnet_with_few_free_ips" {
  command = plan
  override_data {
    target = data.aws_subnet.this["0"]
    values = {
      vpc_id                     = "vpc-0123456789abcdef0"
      availability_zone          = "eu-west-1a"
      available_ip_address_count = 7
    }
  }
  expect_failures = [data.aws_subnet.this]
}

run "reject_dns_routing_policy_value" {
  command = plan
  variables {
    ha = { dns_client_routing_policy = "nearest" }
  }
  expect_failures = [var.ha]
}

# ---------------------------------------------------------------------------
# Negative runs: security group
# ---------------------------------------------------------------------------

run "reject_sg_off_with_sg_inputs" {
  command = plan
  variables {
    security_group = {
      enabled        = false
      additional_ids = ["sg-0aaaaaaaaaaaaaaaa"]
    }
  }
  expect_failures = [var.security_group]
}

# One run per remaining field of the "enabled = false forbids ..." rule. Each input is valid
# with enabled = true, so only that rule fails.
run "reject_sg_off_with_create" {
  command = plan
  variables {
    security_group = {
      enabled = false
      create  = true
    }
  }
  expect_failures = [var.security_group]
}

run "reject_sg_off_with_ingress" {
  command = plan
  variables {
    security_group = {
      enabled = false
      ingress = {
        clients = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16" }
      }
    }
  }
  expect_failures = [var.security_group]
}

run "reject_sg_off_with_egress" {
  command = plan
  variables {
    security_group = {
      enabled = false
      egress = {
        targets = { ip_protocol = "tcp", from_port = 8443, to_port = 8443, cidr_ipv4 = "10.0.0.0/16" }
      }
    }
  }
  expect_failures = [var.security_group]
}

run "reject_sg_off_with_private_link_enforcement" {
  command = plan
  variables {
    security_group = {
      enabled                                       = false
      enforce_inbound_rules_on_private_link_traffic = false
    }
  }
  expect_failures = [var.security_group]
}

run "reject_sg_on_without_any_group" {
  command = plan
  variables {
    security_group = { create = false }
  }
  expect_failures = [var.security_group]
}

run "reject_sg_id_format" {
  command = plan
  variables {
    security_group = { additional_ids = ["sg-123"] }
  }
  expect_failures = [var.security_group]
}

run "reject_default_security_group" {
  command = plan
  variables {
    security_group = { additional_ids = ["sg-0bbbbbbbbbbbbbbbb"] }
  }
  override_data {
    target = data.aws_security_group.additional["0"]
    values = {
      name   = "default"
      vpc_id = "vpc-0123456789abcdef0"
    }
  }
  expect_failures = [data.aws_security_group.additional]
}

run "reject_security_group_in_other_vpc" {
  command = plan
  variables {
    security_group = { additional_ids = ["sg-0bbbbbbbbbbbbbbbb"] }
  }
  override_data {
    target = data.aws_security_group.additional["0"]
    values = {
      name   = "shared"
      vpc_id = "vpc-0fedcba9876543210"
    }
  }
  expect_failures = [data.aws_security_group.additional]
}

run "reject_open_ingress_on_internal" {
  command = plan
  variables {
    security_group = {
      ingress = {
        any = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0" }
      }
    }
  }
  expect_failures = [var.security_group]
}

run "reject_rules_without_module_group" {
  command = plan
  variables {
    security_group = {
      create         = false
      additional_ids = ["sg-0aaaaaaaaaaaaaaaa"]
      ingress = {
        vpc = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16" }
      }
    }
  }
  expect_failures = [var.security_group]
}

run "reject_rule_with_two_sources" {
  command = plan
  variables {
    security_group = {
      ingress = {
        vpc = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16", prefix_list_id = "pl-0123456789abcdef0" }
      }
    }
  }
  expect_failures = [var.security_group]
}

run "reject_rule_without_ports" {
  command = plan
  variables {
    security_group = {
      ingress = {
        vpc = { ip_protocol = "tcp", cidr_ipv4 = "10.0.0.0/16" }
      }
    }
  }
  expect_failures = [var.security_group]
}

run "reject_rule_bad_cidr" {
  command = plan
  variables {
    security_group = {
      ingress = {
        vpc = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/33" }
      }
    }
  }
  expect_failures = [var.security_group]
}

run "reject_security_group_name_too_long" {
  command = plan
  variables {
    name = join("", [for i in range(250) : "a"])
  }
  expect_failures = [var.security_group]
}

# ---------------------------------------------------------------------------
# Negative runs: listeners
# ---------------------------------------------------------------------------

run "reject_listener_key" {
  command = plan
  variables {
    listeners = {
      TLS = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_quic_listener" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners = {
      quic = {
        port           = 443
        protocol       = "QUIC"
        default_action = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_tcp_quic_listener" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners = {
      quic = {
        port           = 443
        protocol       = "TCP_QUIC"
        default_action = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_listener_port" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port           = 70000
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_duplicate_protocol_port" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners = {
      one = {
        port           = 5432
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
      }
      two = {
        port           = 5432
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_more_than_50_listeners" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners = {
      for i in range(51) : "l${i}" => {
        port           = 1000 + i
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_tls_without_certificate" {
  command = plan
  variables {
    listeners = {
      tls = {
        port           = 443
        protocol       = "TLS"
        default_action = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_disallowed_tls_policy" {
  command = plan
  variables {
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        ssl_policy      = "ELBSecurityPolicy-2016-08"
        default_action  = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_wrong_service_certificate_arn" {
  command = plan
  variables {
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:iam::111122223333:server-certificate/shop"
        default_action  = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_cross_region_certificate" {
  command = plan
  variables {
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [data.aws_region.current]
}

run "reject_certificate_on_tcp_listener" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port            = 443
        protocol        = "TCP"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_alpn_policy_value" {
  command = plan
  variables {
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        alpn_policy     = "HTTP3"
        default_action  = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_idle_timeout_on_tls" {
  command = plan
  variables {
    listeners = {
      tls = {
        port                     = 443
        protocol                 = "TLS"
        certificate_arn          = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        tcp_idle_timeout_seconds = 600
        default_action           = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_idle_timeout_out_of_range" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port                     = 5432
        protocol                 = "TCP"
        tcp_idle_timeout_seconds = 30
        default_action           = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_mtls_on_tcp_listener" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port     = 5432
        protocol = "TCP"
        mutual_authentication = {
          trust_store_arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:truststore/shop-ca/1a2b3c4d5e6f7a8b"
        }
        default_action = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_mtls_without_trust_store" {
  command = plan
  variables {
    listeners = {
      tls = {
        port                  = 443
        protocol              = "TLS"
        certificate_arn       = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        mutual_authentication = { ignore_client_certificate_expiry = true }
        default_action        = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_third_mtls_listener" {
  command = plan
  variables {
    listeners = {
      for i in range(3) : "tls${i}" => {
        port            = 443 + i
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        mutual_authentication = {
          trust_store_arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:truststore/shop-ca/1a2b3c4d5e6f7a8b"
        }
        default_action = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_unknown_target_group_key" {
  command = plan
  variables {
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { missing = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_protocol_type_mismatch" {
  command = plan
  variables {
    access_logs = { enabled = false }
    target_groups = {
      app = {
        protocol    = "UDP"
        port        = 53
        target_type = "ip"
      }
    }
    listeners = {
      tcp = {
        port           = 53
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_tls_listener_to_alb_target" {
  command = plan
  variables {
    target_groups = {
      app = {
        protocol     = "TCP"
        port         = 443
        target_type  = "alb"
        health_check = { protocol = "HTTPS" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_mixed_tls_target_group_protocols" {
  command = plan
  variables {
    target_groups = {
      app = {
        protocol    = "TCP"
        port        = 8443
        target_type = "ip"
      }
      web = {
        protocol    = "TLS"
        port        = 9443
        target_type = "ip"
      }
    }
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = {}, web = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_mixed_ip_types_in_action" {
  command = plan
  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ip_address_type = "dualstack"
    }
    access_logs = { enabled = false }
    target_groups = {
      app = {
        protocol    = "TCP"
        port        = 8080
        target_type = "ip"
      }
      app6 = {
        protocol        = "TCP"
        port            = 8080
        target_type     = "ip"
        ip_address_type = "ipv6"
      }
    }
    listeners = {
      tcp = {
        port           = 8080
        protocol       = "TCP"
        default_action = { target_groups = { app = {}, app6 = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_weight_out_of_range" {
  command = plan
  variables {
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action  = { target_groups = { app = { weight = 1000 } } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_more_than_5_target_groups" {
  command = plan
  variables {
    access_logs = { enabled = false }
    target_groups = {
      for i in range(6) : "tg${i}" => {
        protocol    = "TCP"
        port        = 8000 + i
        target_type = "ip"
      }
    }
    listeners = {
      tcp = {
        port           = 80
        protocol       = "TCP"
        default_action = { target_groups = { for i in range(6) : "tg${i}" => {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_empty_forward_action" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port           = 80
        protocol       = "TCP"
        default_action = { target_groups = {} }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_forward_stickiness_on_tls_listener" {
  command = plan
  variables {
    listeners = {
      tls = {
        port            = 443
        protocol        = "TLS"
        certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
        default_action = {
          target_groups = { app = {} }
          stickiness    = { duration = 3600 }
        }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_forward_stickiness_duration" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port     = 80
        protocol = "TCP"
        default_action = {
          target_groups = { app = {} }
          stickiness    = { duration = 0 }
        }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_sticky_group_in_weighted_action_without_stickiness" {
  command = plan
  variables {
    access_logs = { enabled = false }
    target_groups = {
      app = {
        protocol    = "TCP"
        port        = 8080
        target_type = "ip"
        stickiness  = { enabled = true }
      }
      web = {
        protocol    = "TCP"
        port        = 9090
        target_type = "ip"
      }
    }
    listeners = {
      tcp = {
        port           = 80
        protocol       = "TCP"
        default_action = { target_groups = { app = {}, web = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

# Spec O6 and O18 share one rule on var.listeners: UDP and TCP_UDP listeners on dualstack are
# rejected, which covers a UDP listener forwarding to an ipv4 target group. The other
# var.listeners rules pass for this input (UDP listener to a UDP ip target group is allowed by
# the protocol table, one target group, no stickiness, no rules).
run "reject_udp_on_dualstack_with_ipv4_target_group" {
  command = plan
  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ip_address_type = "dualstack"
    }
    access_logs = { enabled = false }
    target_groups = {
      dns = {
        protocol    = "UDP"
        port        = 53
        target_type = "ip"
      }
    }
    listeners = {
      dns = {
        port           = 53
        protocol       = "UDP"
        default_action = { target_groups = { dns = {} } }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_rules_on_ipv4_load_balancer" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port           = 80
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
        rules = {
          v4 = { priority = 10, ip_address_type = "ipv4", target_groups = { app = {} } }
        }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_rules_on_quic_listener" {
  command = plan
  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ip_address_type = "dualstack"
    }
    access_logs = { enabled = false }
    listeners = {
      quic = {
        port           = 443
        protocol       = "QUIC"
        default_action = { target_groups = { app = {} } }
        rules = {
          v4 = { priority = 10, ip_address_type = "ipv4", target_groups = { app = {} } }
        }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_duplicate_rule_priority" {
  command = plan
  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ip_address_type = "dualstack"
    }
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port           = 80
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
        rules = {
          a = { priority = 10, ip_address_type = "ipv4", target_groups = { app = {} } }
          b = { priority = 10, ip_address_type = "ipv4", target_groups = { app = {} } }
        }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_rule_priority_out_of_range" {
  command = plan
  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ip_address_type = "dualstack"
    }
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port           = 80
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
        rules = {
          a = { priority = 50001, ip_address_type = "ipv4", target_groups = { app = {} } }
        }
      }
    }
  }
  expect_failures = [var.listeners]
}

run "reject_more_than_100_rules" {
  command = plan
  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ip_address_type = "dualstack"
    }
    access_logs = { enabled = false }
    listeners = {
      tcp = {
        port           = 80
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
        rules = {
          for i in range(101) : "r${i}" => { priority = i + 1, ip_address_type = "ipv4", target_groups = { app = {} } }
        }
      }
    }
  }
  expect_failures = [var.listeners]
}

# ---------------------------------------------------------------------------
# Negative runs: target groups and attachments
# ---------------------------------------------------------------------------

run "reject_target_group_key" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      App = {
        protocol = "TCP"
        port     = 80
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_lambda_target_type" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      fn = {
        protocol    = "TCP"
        port        = 80
        target_type = "lambda"
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_quic_target_group" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol    = "QUIC"
        port        = 443
        target_type = "ip"
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_target_group_port" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol = "TCP"
        port     = 0
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_target_group_ip_address_type_value" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol        = "TCP"
        port            = 80
        ip_address_type = "dualstack"
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_ipv6_target_group_on_ipv4_load_balancer" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app6 = {
        protocol        = "TCP"
        port            = 80
        target_type     = "ip"
        ip_address_type = "ipv6"
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_deregistration_delay_range" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol             = "TCP"
        port                 = 80
        deregistration_delay = 3601
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_alb_target_group_protocol" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol     = "TLS"
        port         = 443
        target_type  = "alb"
        health_check = { protocol = "HTTPS" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_alb_target_group_tcp_health_check" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol    = "TCP"
        port        = 80
        target_type = "alb"
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_alb_target_group_attributes" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol             = "TCP"
        port                 = 80
        target_type          = "alb"
        deregistration_delay = 60
        health_check         = { protocol = "HTTP" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

# One run per remaining field of the "must be unset for alb targets" rule. Each value is
# valid on an instance or ip target group, so only that rule fails.
run "reject_alb_target_group_connection_termination" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol               = "TCP"
        port                   = 80
        target_type            = "alb"
        connection_termination = true
        health_check           = { protocol = "HTTP" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_alb_target_group_preserve_client_ip" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol           = "TCP"
        port               = 80
        target_type        = "alb"
        preserve_client_ip = true
        health_check       = { protocol = "HTTP" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

# false is the value AWS uses for ALB targets; the rule rejects any explicit value.
run "reject_alb_target_group_proxy_protocol_v2" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol          = "TCP"
        port              = 80
        target_type       = "alb"
        proxy_protocol_v2 = false
        health_check      = { protocol = "HTTP" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_alb_target_group_stickiness" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol     = "TCP"
        port         = 80
        target_type  = "alb"
        stickiness   = { enabled = true }
        health_check = { protocol = "HTTP" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_alb_target_group_cross_zone" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol     = "TCP"
        port         = 80
        target_type  = "alb"
        cross_zone   = "true"
        health_check = { protocol = "HTTP" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_alb_target_group_target_health_state" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol            = "TCP"
        port                = 80
        target_type         = "alb"
        target_health_state = { enable_unhealthy_connection_termination = false }
        health_check        = { protocol = "HTTP" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_alb_target_group_target_group_health" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol            = "TCP"
        port                = 80
        target_type         = "alb"
        target_group_health = { dns_failover = { minimum_healthy_targets_count = "1" } }
        health_check        = { protocol = "HTTP" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

# Dualstack load balancer, so only the "ipv6 needs instance or ip" half of the rule fails.
run "reject_alb_target_group_ipv6" {
  command = plan
  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      ip_address_type = "dualstack"
    }
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol        = "TCP"
        port            = 80
        target_type     = "alb"
        ip_address_type = "ipv6"
        health_check    = { protocol = "HTTP" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_alb_target_group_nlb_arn_target" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol     = "TCP"
        port         = 80
        target_type  = "alb"
        health_check = { protocol = "HTTP" }
        targets = {
          db = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/net/shop-dev-db/1a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_availability_zone_on_alb_target" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol     = "TCP"
        port         = 80
        target_type  = "alb"
        health_check = { protocol = "HTTP" }
        targets = {
          web = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b", availability_zone = "all" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_alb_target_group_two_targets" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      alb = {
        protocol     = "TCP"
        port         = 80
        target_type  = "alb"
        health_check = { protocol = "HTTP" }
        targets = {
          one = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
          two = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-api/2a2b3c4d5e6f7a8b" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_health_check_protocol" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol     = "TCP"
        port         = 80
        health_check = { protocol = "UDP" }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_health_check_path_with_tcp" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol     = "TCP"
        port         = 80
        health_check = { path = "/healthz" }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_health_check_matcher" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol     = "TCP"
        port         = 80
        health_check = { protocol = "HTTP", matcher = "100-199" }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_health_check_path_format" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol     = "TCP"
        port         = 80
        health_check = { protocol = "HTTP", path = "healthz" }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_health_check_ranges" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol     = "TCP"
        port         = 80
        health_check = { interval = 400, healthy_threshold = 11 }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_health_check_port" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol     = "TCP"
        port         = 80
        health_check = { port = "0" }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_preserve_client_ip_false_on_udp" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      dns = {
        protocol           = "UDP"
        port               = 53
        target_type        = "ip"
        preserve_client_ip = false
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_target_health_state_on_udp" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      dns = {
        protocol            = "UDP"
        port                = 53
        target_health_state = { enable_unhealthy_connection_termination = false }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_draining_interval_with_termination_on" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol = "TCP"
        port     = 80
        target_health_state = {
          enable_unhealthy_connection_termination = true
          unhealthy_draining_interval             = 300
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_target_group_health_values" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol = "TCP"
        port     = 80
        target_group_health = {
          dns_failover = { minimum_healthy_targets_percentage = "150" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_dns_failover_below_routing_threshold" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol = "TCP"
        port     = 80
        target_group_health = {
          dns_failover            = { minimum_healthy_targets_count = "1" }
          unhealthy_state_routing = { minimum_healthy_targets_count = 2 }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_cross_zone_value" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol   = "TCP"
        port       = 80
        cross_zone = "on"
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_stickiness_on_tls_target_group" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol   = "TLS"
        port       = 443
        stickiness = { enabled = true }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_instance_target_id_format" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol = "TCP"
        port     = 80
        targets = {
          a = { target_id = "10.0.1.10" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_ip_target_id_format" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol    = "TCP"
        port        = 80
        target_type = "ip"
        targets = {
          a = { target_id = "i-0123456789abcdef0" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_availability_zone_on_instance_target" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol = "TCP"
        port     = 80
        targets = {
          a = { target_id = "i-0123456789abcdef0", availability_zone = "all" }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

run "reject_target_port" {
  command = plan
  variables {
    access_logs = { enabled = false }
    listeners   = {}
    target_groups = {
      app = {
        protocol = "TCP"
        port     = 80
        targets = {
          a = { target_id = "i-0123456789abcdef0", port = 0 }
        }
      }
    }
  }
  expect_failures = [var.target_groups]
}

# ---------------------------------------------------------------------------
# Negative runs: access logs
# ---------------------------------------------------------------------------

run "reject_logs_without_bucket" {
  command = plan
  variables {
    access_logs = {}
  }
  expect_failures = [var.access_logs]
}

run "reject_logs_bucket_name" {
  command = plan
  variables {
    access_logs = { bucket = "Shop_Logs" }
  }
  expect_failures = [var.access_logs]
}

run "reject_logs_awslogs_prefix" {
  command = plan
  variables {
    access_logs = { bucket = "shop-dev-lb-logs", prefix = "nlb/AWSLogs" }
  }
  expect_failures = [var.access_logs]
}

run "reject_logs_without_tls_listener" {
  command = plan
  variables {
    listeners = {
      tcp = {
        port           = 5432
        protocol       = "TCP"
        default_action = { target_groups = { app = {} } }
      }
    }
  }
  expect_failures = [var.access_logs]
}

# ---------------------------------------------------------------------------
# Negative runs: alarms
# ---------------------------------------------------------------------------

run "reject_unknown_threshold_key" {
  command = plan
  variables {
    alarms = {
      create     = true
      thresholds = { elb_5xx = 10 }
    }
  }
  expect_failures = [var.alarms]
}

run "reject_unknown_disabled_key" {
  command = plan
  variables {
    alarms = {
      create   = true
      disabled = ["unhealthy_hosts__missing"]
    }
  }
  expect_failures = [var.alarms]
}

run "reject_threshold_not_positive" {
  command = plan
  variables {
    alarms = {
      create     = true
      thresholds = { tcp_elb_resets = 0 }
    }
  }
  expect_failures = [var.alarms]
}

run "reject_wrong_service_sns_topic_arn" {
  command = plan
  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sqs:eu-west-1:111122223333:shop-alerts"
    }
  }
  expect_failures = [var.alarms]
}
