mock_provider "aws" {
  override_during = plan
}

# Well-formed GWLB and target group ARNs: the provider detects gateway listeners from the
# "loadbalancer/gwy/" part of the ARN, which random mock values do not carry.
override_resource {
  target          = aws_lb.this
  override_during = plan
  values = {
    id         = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/gwy/app-dev-inspect/50dc6c495c0c9188"
    arn        = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/gwy/app-dev-inspect/50dc6c495c0c9188"
    arn_suffix = "gwy/app-dev-inspect/50dc6c495c0c9188"
    dns_name   = "app-dev-inspect-50dc6c495c0c9188.elb.us-east-1.amazonaws.com"
  }
}

override_resource {
  target          = aws_lb_target_group.this["appliances"]
  override_during = plan
  values = {
    id         = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/app-dev-inspect-appliances/73e2d6bc24d8a067"
    arn        = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/app-dev-inspect-appliances/73e2d6bc24d8a067"
    arn_suffix = "targetgroup/app-dev-inspect-appliances/73e2d6bc24d8a067"
  }
}

override_resource {
  target          = aws_lb_target_group.this["mirror"]
  override_during = plan
  values = {
    id         = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/app-dev-inspect-mirror/83f3e7cd35e1b178"
    arn        = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/app-dev-inspect-mirror/83f3e7cd35e1b178"
    arn_suffix = "targetgroup/app-dev-inspect-mirror/83f3e7cd35e1b178"
  }
}

override_resource {
  target          = aws_lb_listener.this
  override_during = plan
  values = {
    id  = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/gwy/app-dev-inspect/50dc6c495c0c9188/f1a2b3c4d5e6f708"
    arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/gwy/app-dev-inspect/50dc6c495c0c9188/f1a2b3c4d5e6f708"
  }
}

override_resource {
  target          = aws_vpc_endpoint_service.this
  override_during = plan
  values = {
    id                 = "vpce-svc-0123456789abcdef0"
    arn                = "arn:aws:ec2:us-east-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0"
    service_name       = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0"
    availability_zones = ["us-east-1a", "us-east-1b"]
  }
}

override_data {
  target = data.aws_caller_identity.current
  values = {
    account_id = "111122223333"
  }
}

override_data {
  target = data.aws_subnet.this[0]
  values = {
    id                             = "subnet-0aaaaaaaaaaaaaaa1"
    vpc_id                         = "vpc-0123456789abcdef0"
    availability_zone              = "us-east-1a"
    owner_id                       = "111122223333"
    available_ip_address_count     = 250
    ipv6_cidr_block_association_id = ""
  }
}

override_data {
  target = data.aws_subnet.this[1]
  values = {
    id                             = "subnet-0bbbbbbbbbbbbbbb2"
    vpc_id                         = "vpc-0123456789abcdef0"
    availability_zone              = "us-east-1b"
    owner_id                       = "111122223333"
    available_ip_address_count     = 250
    ipv6_cidr_block_association_id = ""
  }
}

override_data {
  target = data.aws_subnet.this[2]
  values = {
    id                             = "subnet-0ccccccccccccccc3"
    vpc_id                         = "vpc-0123456789abcdef0"
    availability_zone              = "us-east-1c"
    owner_id                       = "111122223333"
    available_ip_address_count     = 250
    ipv6_cidr_block_association_id = ""
  }
}

# Default VPC: one private primary block. Runs that test the in-VPC ip target rule override this.
override_data {
  target = data.aws_vpc.this
  values = {
    id         = "vpc-0123456789abcdef0"
    cidr_block = "10.0.0.0/16"
    cidr_block_associations = [
      { association_id = "vpc-cidr-assoc-0aaaaaaaaaaaaaaa1", cidr_block = "10.0.0.0/16", state = "associated" },
    ]
  }
}

variables {
  application = "app"
  environment = "dev"
  name        = "inspect"

  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"]
  }

  target_groups = {
    appliances = {}
  }

  listener = {
    target_group = "appliances"
  }

  endpoint_service = {
    allowed_principals = {
      consumer = "arn:aws:iam::444455556666:root"
    }
  }
}

# ---------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------

run "minimal" {
  command = plan

  assert {
    condition     = aws_lb.this.name == "app-dev-inspect"
    error_message = "The load balancer name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_lb.this.load_balancer_type == "gateway"
    error_message = "The load balancer type must be gateway."
  }

  assert {
    condition     = aws_lb.this.ip_address_type == "ipv4" && aws_lb.this.enable_cross_zone_load_balancing == false && aws_lb.this.enable_deletion_protection == true
    error_message = "Defaults must be ipv4, cross-zone off and deletion protection on."
  }

  assert {
    condition     = toset(aws_lb.this.subnets) == toset(["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"])
    error_message = "The load balancer must use network.subnet_ids."
  }

  assert {
    condition     = length(aws_lb_target_group.this) == 1 && length(aws_lb_listener.this.default_action) == 1
    error_message = "One target group and one listener action are expected."
  }

  assert {
    condition     = aws_lb_listener.this.default_action[0].type == "forward" && aws_lb_listener.this.default_action[0].target_group_arn == aws_lb_target_group.this["appliances"].arn
    error_message = "The listener must forward to listener.target_group."
  }

  assert {
    condition     = aws_lb_listener.this.load_balancer_arn == "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/gwy/app-dev-inspect/50dc6c495c0c9188"
    error_message = "The listener must attach to the GWLB ARN."
  }

  assert {
    condition     = length(aws_vpc_endpoint_service.this) == 1 && aws_vpc_endpoint_service.this[0].acceptance_required == true
    error_message = "The endpoint service is created by default with acceptance required."
  }

  assert {
    condition     = toset(aws_vpc_endpoint_service.this[0].gateway_load_balancer_arns) == toset([aws_lb.this.arn])
    error_message = "The endpoint service must front the GWLB."
  }

  assert {
    condition     = aws_vpc_endpoint_service_allowed_principal.this["consumer"].principal_arn == "arn:aws:iam::444455556666:root" && aws_vpc_endpoint_service_allowed_principal.this["consumer"].vpc_endpoint_service_id == "vpce-svc-0123456789abcdef0"
    error_message = "Each allowed principal must be a standalone resource on the endpoint service."
  }

  assert {
    condition     = length(aws_lb_target_group_attachment.this) == 0
    error_message = "No attachments by default."
  }

  assert {
    condition     = output.alarm_arns == {}
    error_message = "alarm_arns must be {} when alarms are off."
  }

  assert {
    condition     = output.id == output.arn && output.arn == aws_lb.this.arn
    error_message = "id and arn must both be the GWLB ARN."
  }

  assert {
    condition     = output.name == "app-dev-inspect" && output.arn_suffix == "gwy/app-dev-inspect/50dc6c495c0c9188" && output.dns_name == "app-dev-inspect-50dc6c495c0c9188.elb.us-east-1.amazonaws.com"
    error_message = "name, arn_suffix and dns_name outputs are wrong."
  }

  assert {
    condition     = output.target_group_arns == { appliances = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/app-dev-inspect-appliances/73e2d6bc24d8a067" }
    error_message = "target_group_arns must map key to ARN."
  }

  assert {
    condition     = output.target_group_arn_suffixes == { appliances = "targetgroup/app-dev-inspect-appliances/73e2d6bc24d8a067" }
    error_message = "target_group_arn_suffixes must map key to suffix."
  }

  assert {
    condition     = output.listener_arn == aws_lb_listener.this.arn
    error_message = "listener_arn output is wrong."
  }

  assert {
    condition     = output.endpoint_service_id == "vpce-svc-0123456789abcdef0" && output.endpoint_service_name == "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0" && output.endpoint_service_arn == "arn:aws:ec2:us-east-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0"
    error_message = "Endpoint service outputs are wrong."
  }

  assert {
    condition     = output.endpoint_service_availability_zones == toset(["us-east-1a", "us-east-1b"])
    error_message = "endpoint_service_availability_zones output is wrong."
  }
}

run "complete" {
  command = plan

  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2", "subnet-0ccccccccccccccc3"]
      ip_address_type = "dualstack"
    }
    ha = {
      cross_zone_enabled = true
    }
    load_balancer = {
      deletion_protection_enabled = false
    }
    target_groups = {
      appliances = {
        target_failover      = "rebalance"
        deregistration_delay = 120
        stickiness           = { type = "source_ip_dest_ip_proto" }
        health_check = {
          protocol = "HTTP"
          port     = 8080
          path     = "/healthz"
          matcher  = "200-299"
        }
      }
      mirror = {
        target_type = "ip"
      }
    }
    listener = {
      target_group = "mirror"
    }
    attachments = {
      appliance_a = { target_group = "appliances", target_id = "i-0123456789abcdef0" }
      mirror_a    = { target_group = "mirror", target_id = "10.0.1.10", availability_zone = "us-east-1a" }
    }
    endpoint_service = {
      acceptance_required        = true
      supported_ip_address_types = ["ipv4", "ipv6"]
      allowed_principals = {
        consumer_root = "arn:aws:iam::444455556666:root"
        consumer_role = "arn:aws:iam::444455556666:role/network-admin"
      }
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
    }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = {
      vpc_id                         = "vpc-0123456789abcdef0"
      availability_zone              = "us-east-1a"
      owner_id                       = "111122223333"
      available_ip_address_count     = 250
      ipv6_cidr_block_association_id = "subnet-cidr-assoc-0aaaaaaaaaaaaaaa1"
    }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = {
      vpc_id                         = "vpc-0123456789abcdef0"
      availability_zone              = "us-east-1b"
      owner_id                       = "111122223333"
      available_ip_address_count     = 250
      ipv6_cidr_block_association_id = "subnet-cidr-assoc-0bbbbbbbbbbbbbbb2"
    }
  }

  override_data {
    target = data.aws_subnet.this[2]
    values = {
      vpc_id                         = "vpc-0123456789abcdef0"
      availability_zone              = "us-east-1c"
      owner_id                       = "111122223333"
      available_ip_address_count     = 250
      ipv6_cidr_block_association_id = "subnet-cidr-assoc-0ccccccccccccccc3"
    }
  }

  assert {
    condition     = aws_lb.this.ip_address_type == "dualstack" && aws_lb.this.enable_cross_zone_load_balancing == true && aws_lb.this.enable_deletion_protection == false
    error_message = "dualstack, cross-zone and deletion protection inputs must reach the load balancer."
  }

  assert {
    condition     = length(aws_lb_target_group.this) == 2
    error_message = "Two target groups are expected."
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].target_failover[0].on_deregistration == "rebalance" && aws_lb_target_group.this["appliances"].target_failover[0].on_unhealthy == "rebalance"
    error_message = "target_failover must set both attributes to rebalance."
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].stickiness[0].enabled == true && aws_lb_target_group.this["appliances"].stickiness[0].type == "source_ip_dest_ip_proto"
    error_message = "3-tuple stickiness must be enabled."
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].health_check[0].protocol == "HTTP" && aws_lb_target_group.this["appliances"].health_check[0].port == "8080" && aws_lb_target_group.this["appliances"].health_check[0].path == "/healthz" && aws_lb_target_group.this["appliances"].health_check[0].matcher == "200-299"
    error_message = "HTTP health check fields must reach the target group."
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].deregistration_delay == "120"
    error_message = "deregistration_delay must reach the target group."
  }

  assert {
    condition     = aws_lb_target_group.this["mirror"].target_type == "ip"
    error_message = "target_type must reach the target group."
  }

  assert {
    condition     = aws_lb_listener.this.default_action[0].target_group_arn == "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/app-dev-inspect-mirror/83f3e7cd35e1b178"
    error_message = "The listener must forward to the mirror target group."
  }

  assert {
    condition     = aws_lb_target_group_attachment.this["appliance_a"].target_id == "i-0123456789abcdef0" && aws_lb_target_group_attachment.this["appliance_a"].availability_zone == null
    error_message = "Instance attachment is wrong."
  }

  assert {
    condition     = aws_lb_target_group_attachment.this["mirror_a"].target_id == "10.0.1.10" && aws_lb_target_group_attachment.this["mirror_a"].availability_zone == "us-east-1a" && aws_lb_target_group_attachment.this["mirror_a"].target_group_arn == aws_lb_target_group.this["mirror"].arn
    error_message = "IP attachment is wrong."
  }

  assert {
    condition     = aws_vpc_endpoint_service.this[0].supported_ip_address_types == toset(["ipv4", "ipv6"])
    error_message = "supported_ip_address_types must reach the endpoint service."
  }

  assert {
    condition     = length(aws_vpc_endpoint_service_allowed_principal.this) == 2
    error_message = "Two allowed principals are expected."
  }

  assert {
    condition = toset(keys(output.alarm_arns)) == toset([
      "rejected_flows",
      "packets_dropped_invalid_geneve_tunnel",
      "packets_dropped_invalid_endpoint_id",
      "packets_dropped_invalid_flow_cookie",
      "unhealthy_hosts__appliances",
      "healthy_hosts__appliances",
      "unhealthy_hosts__mirror",
      "healthy_hosts__mirror",
    ])
    error_message = "Every documented alarm key, with per-target-group keys, must be created."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.dimensions.LoadBalancer == "gwy/app-dev-inspect/50dc6c495c0c9188" && alarm.namespace == "AWS/GatewayELB" && alarm.treat_missing_data == "notBreaching"])
    error_message = "Every alarm must use AWS/GatewayELB, notBreaching and the GWLB arn_suffix as LoadBalancer."
  }

  assert {
    condition     = local.alarms["unhealthy_hosts__mirror"].dimensions.TargetGroup == "targetgroup/app-dev-inspect-mirror/83f3e7cd35e1b178" && local.alarms["healthy_hosts__appliances"].dimensions.TargetGroup == "targetgroup/app-dev-inspect-appliances/73e2d6bc24d8a067"
    error_message = "Per-target-group alarms must use the target group arn_suffix as TargetGroup."
  }

  assert {
    condition     = !contains(keys(local.alarms["rejected_flows"].dimensions), "TargetGroup")
    error_message = "Load balancer alarms must not carry a TargetGroup dimension."
  }

  assert {
    condition     = local.alarms["healthy_hosts__mirror"].metric_name == "HealthyHostCount" && local.alarms["healthy_hosts__mirror"].comparison_operator == "LessThanThreshold" && local.alarms["healthy_hosts__mirror"].threshold == 1 && local.alarms["healthy_hosts__mirror"].statistic == "Minimum"
    error_message = "healthy_hosts alarm must fire below 1 healthy host."
  }

  assert {
    condition     = local.alarms["packets_dropped_invalid_geneve_tunnel"].period == 300 && local.alarms["packets_dropped_invalid_geneve_tunnel"].evaluation_periods == 1 && local.alarms["rejected_flows"].period == 60 && local.alarms["rejected_flows"].evaluation_periods == 3
    error_message = "Alarm periods must be 60 s x 3 for health and rejected flows, 300 s x 1 for packet drops."
  }

  assert {
    condition     = module.alarms.alarm_names["rejected_flows"] == "app-dev-inspect-rejected_flows"
    error_message = "The alarm child must name alarms <rendered_name>-<key>."
  }
}

run "endpoint_service_off" {
  command = plan

  variables {
    endpoint_service = {
      create = false
    }
  }

  assert {
    condition     = length(aws_vpc_endpoint_service.this) == 0 && length(aws_vpc_endpoint_service_allowed_principal.this) == 0
    error_message = "No endpoint service or principal when endpoint_service.create is false."
  }

  assert {
    condition     = output.endpoint_service_id == null && output.endpoint_service_arn == null && output.endpoint_service_name == null && output.endpoint_service_availability_zones == null
    error_message = "Endpoint service outputs must be null when the service is not created."
  }
}

run "alarms_off" {
  command = plan

  variables {
    alarms = {
      create        = false
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      thresholds    = { rejected_flows = 5 }
    }
  }

  assert {
    condition     = output.alarm_arns == {} && length(local.alarms) == 0
    error_message = "No alarm is created when alarms.create is false."
  }
}

run "alarms_disabled_and_threshold" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      disabled      = ["packets_dropped_invalid_flow_cookie", "healthy_hosts__appliances"]
      thresholds    = { rejected_flows = 10, unhealthy_hosts__appliances = 2 }
    }
  }

  assert {
    condition     = length(output.alarm_arns) == 4 && !contains(keys(output.alarm_arns), "packets_dropped_invalid_flow_cookie") && !contains(keys(output.alarm_arns), "healthy_hosts__appliances")
    error_message = "disabled must skip the listed keys."
  }

  assert {
    condition     = local.alarms["rejected_flows"].threshold == 10 && local.alarms["unhealthy_hosts__appliances"].threshold == 2 && local.alarms["packets_dropped_invalid_endpoint_id"].threshold == 1
    error_message = "thresholds must override the default by key."
  }
}

run "alarms_without_topic_warns" {
  command = plan

  variables {
    alarms = {
      create = true
    }
  }

  expect_failures = [check.alarms_sns_topic]
}

# ---------------------------------------------------------------------------
# Baseline runs
# ---------------------------------------------------------------------------

run "governance_tags" {
  command = plan

  variables {
    tags = {
      Name        = "caller-name"
      Application = "caller-app"
      Environment = "caller-env"
      ManagedBy   = "caller"
      CostCentre  = "cc-42"
    }
  }

  assert {
    condition = alltrue([
      for tags in [aws_lb.this.tags, aws_lb_listener.this.tags, aws_vpc_endpoint_service.this[0].tags] :
      tags.Name == "app-dev-inspect" && tags.Application == "app" && tags.Environment == "dev" && tags.ManagedBy == "Terraform" && tags.CostCentre == "cc-42"
    ])
    error_message = "Governance tags must win over caller tags, and caller tags must be kept."
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].tags.Name == aws_lb_target_group.this["appliances"].name && aws_lb_target_group.this["appliances"].tags.Application == "app" && aws_lb_target_group.this["appliances"].tags.ManagedBy == "Terraform" && aws_lb_target_group.this["appliances"].tags.CostCentre == "cc-42"
    error_message = "Target group tags must carry the governance tags and its own Name."
  }
}

run "environment_is_a_label" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_lb.this.name == "app-prod-inspect" && aws_lb.this.tags.Environment == "prod"
    error_message = "environment only changes the rendered name and labels."
  }

  assert {
    condition     = aws_lb.this.enable_deletion_protection == true && aws_lb.this.enable_cross_zone_load_balancing == false && aws_vpc_endpoint_service.this[0].acceptance_required == true && output.alarm_arns == {}
    error_message = "No default may change with environment."
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].health_check[0].interval == 10 && aws_lb_target_group.this["appliances"].deregistration_delay == "300" && aws_lb_target_group.this["appliances"].target_failover[0].on_unhealthy == "no_rebalance"
    error_message = "Target group defaults may not change with environment."
  }
}

run "long_name_truncation" {
  command = plan

  variables {
    name = "deep-packet-inspection-fleet"
  }

  assert {
    condition     = aws_lb.this.name == "${substr("app-dev-deep-packet-inspection-fleet", 0, 27)}-${substr(md5("app-dev-deep-packet-inspection-fleet"), 0, 4)}" && length(aws_lb.this.name) == 32
    error_message = "A rendered name over 32 characters must truncate to 27 characters, a hyphen and a 4-character MD5."
  }

  assert {
    condition     = alltrue([for tg in values(aws_lb_target_group.this) : length(tg.name) <= 32])
    error_message = "Target group names must be at most 32 characters."
  }
}

run "target_group_name_always_hashed" {
  command = plan

  assert {
    condition     = aws_lb_target_group.this["appliances"].name == "app-dev-inspect-appliances-${substr(md5("app-dev-inspect-appliances-instance-vpc-0123456789abcdef0"), 0, 4)}"
    error_message = "Target group names always carry a hash of the name, target_type and vpc_id."
  }
}

run "target_group_name_stable" {
  command = plan

  variables {
    tags = { Team = "network" }
    target_groups = {
      appliances = {
        deregistration_delay = 30
        target_failover      = "rebalance"
        health_check         = { interval = 30 }
      }
    }
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].name == "app-dev-inspect-appliances-${substr(md5("app-dev-inspect-appliances-instance-vpc-0123456789abcdef0"), 0, 4)}"
    error_message = "Unrelated input changes must not change the target group name."
  }
}

run "target_group_name_follows_target_type" {
  command = plan

  variables {
    target_groups = {
      appliances = { target_type = "ip" }
    }
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].name == "app-dev-inspect-appliances-${substr(md5("app-dev-inspect-appliances-ip-vpc-0123456789abcdef0"), 0, 4)}"
    error_message = "A target_type change must change the hash, so create_before_destroy does not collide."
  }
}

run "target_group_key_underscores" {
  command = plan

  variables {
    target_groups = {
      deep_inspect = {}
    }
    listener = {
      target_group = "deep_inspect"
    }
  }

  assert {
    condition     = can(regex("^[a-zA-Z0-9-]+$", aws_lb_target_group.this["deep_inspect"].name)) && startswith(aws_lb_target_group.this["deep_inspect"].name, "app-dev-inspect-deep-inspec")
    error_message = "Underscores in keys must become hyphens in the target group name."
  }
}

run "geneve_defaults" {
  command = plan

  assert {
    condition     = aws_lb_target_group.this["appliances"].protocol == "GENEVE" && aws_lb_target_group.this["appliances"].port == 6081 && aws_lb_target_group.this["appliances"].vpc_id == "vpc-0123456789abcdef0" && aws_lb_target_group.this["appliances"].target_type == "instance"
    error_message = "Protocol GENEVE, port 6081, the network VPC and instance targets are fixed or default."
  }

  assert {
    condition = (
      aws_lb_target_group.this["appliances"].health_check[0].enabled == true &&
      aws_lb_target_group.this["appliances"].health_check[0].protocol == "TCP" &&
      aws_lb_target_group.this["appliances"].health_check[0].port == "80" &&
      aws_lb_target_group.this["appliances"].health_check[0].interval == 10 &&
      aws_lb_target_group.this["appliances"].health_check[0].timeout == 5 &&
      aws_lb_target_group.this["appliances"].health_check[0].healthy_threshold == 5 &&
      aws_lb_target_group.this["appliances"].health_check[0].unhealthy_threshold == 2
    )
    error_message = "Health check defaults must be the AWS GENEVE defaults (TCP, 80, 10, 5, 5, 2)."
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].target_failover[0].on_deregistration == "no_rebalance" && aws_lb_target_group.this["appliances"].target_failover[0].on_unhealthy == "no_rebalance"
    error_message = "target_failover must render no_rebalance in both attributes by default."
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].stickiness[0].enabled == false && aws_lb_target_group.this["appliances"].deregistration_delay == "300"
    error_message = "Stickiness must render disabled (5-tuple) and deregistration_delay defaults to 300."
  }
}

run "http_health_check_defaults" {
  command = plan

  variables {
    target_groups = {
      appliances = {
        health_check = { protocol = "HTTPS", port = 443 }
      }
    }
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].health_check[0].path == "/" && aws_lb_target_group.this["appliances"].health_check[0].matcher == "200-399"
    error_message = "HTTP and HTTPS health checks default path to / and matcher to 200-399."
  }
}

run "listener_idle_timeout" {
  command = plan

  variables {
    listener = {
      target_group             = "appliances"
      tcp_idle_timeout_seconds = 600
    }
  }

  assert {
    condition     = aws_lb_listener.this.tcp_idle_timeout_seconds == 600
    error_message = "tcp_idle_timeout_seconds must reach the listener."
  }
}

run "single_az_allowed_without_multi_az" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1"]
    }
    ha = { multi_az = false }
  }

  assert {
    condition     = length(aws_lb.this.subnets) == 1
    error_message = "One subnet is allowed when ha.multi_az is false."
  }
}

# ---------------------------------------------------------------------------
# Negative runs: names and tags
# ---------------------------------------------------------------------------

run "reject_environment" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "reject_application_underscore" {
  command = plan

  variables {
    application = "my_app"
  }

  expect_failures = [var.application]
}

run "reject_name_leading_hyphen" {
  command = plan

  variables {
    name = "-inspect"
  }

  expect_failures = [var.name]
}

run "reject_name_trailing_hyphen" {
  command = plan

  variables {
    name = "inspect-"
  }

  expect_failures = [var.name]
}

run "reject_name_underscore" {
  command = plan

  variables {
    name = "deep_inspect"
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

run "reject_too_many_tags" {
  command = plan

  variables {
    tags = { for index in range(47) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

# The rule lives in this module, so the error names var.tags here and not the alarm child. If the
# rule is removed, the child's own tags check fails instead and this run reports an unexpected error.
run "reject_aws_tag_prefix" {
  command = plan

  variables {
    tags = { "aws:cloudformation:stack-name" = "x" }
  }

  expect_failures = [var.tags]
}

run "reject_aws_tag_prefix_any_casing" {
  command = plan

  variables {
    tags = { "AWS:Owner" = "x" }
  }

  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------
# Negative runs: network
# ---------------------------------------------------------------------------

run "reject_vpc_id" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-xyz"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"]
    }
  }

  expect_failures = [var.network]
}

run "reject_subnet_id" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "sn-123"]
    }
  }

  expect_failures = [var.network]
}

run "reject_duplicate_subnets" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa1"]
    }
  }

  expect_failures = [var.network]
}

run "reject_ip_address_type" {
  command = plan

  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"]
      ip_address_type = "ipv6"
    }
  }

  expect_failures = [var.network]
}

run "reject_two_subnets_in_one_az" {
  command = plan

  variables {
    ha = { multi_az = false }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = {
      vpc_id                         = "vpc-0123456789abcdef0"
      availability_zone              = "us-east-1a"
      owner_id                       = "111122223333"
      available_ip_address_count     = 250
      ipv6_cidr_block_association_id = ""
    }
  }

  expect_failures = [aws_lb.this]
}

run "reject_multi_az_one_subnet" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0123456789abcdef0"
      subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1"]
    }
  }

  expect_failures = [var.ha]
}

# ha.multi_az = true (default) with two subnets in one zone. The var.ha rule passes (two subnets),
# so the failure must come from the aws_lb.this precondition "at most one subnet per Availability
# Zone". That rule is what keeps a multi-AZ load balancer from sitting in a single zone.
run "reject_multi_az_one_az_by_one_subnet_per_az" {
  command = plan

  variables {
    ha = { multi_az = true }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = {
      vpc_id                         = "vpc-0123456789abcdef0"
      availability_zone              = "us-east-1a"
      owner_id                       = "111122223333"
      available_ip_address_count     = 250
      ipv6_cidr_block_association_id = ""
    }
  }

  expect_failures = [aws_lb.this]
}

run "reject_subnet_in_other_vpc" {
  command = plan

  override_data {
    target = data.aws_subnet.this[1]
    values = {
      vpc_id                         = "vpc-0fedcba9876543210"
      availability_zone              = "us-east-1b"
      owner_id                       = "111122223333"
      available_ip_address_count     = 250
      ipv6_cidr_block_association_id = ""
    }
  }

  expect_failures = [data.aws_subnet.this]
}

run "reject_shared_subnet" {
  command = plan

  override_data {
    target = data.aws_subnet.this[0]
    values = {
      vpc_id                         = "vpc-0123456789abcdef0"
      availability_zone              = "us-east-1a"
      owner_id                       = "999988887777"
      available_ip_address_count     = 250
      ipv6_cidr_block_association_id = ""
    }
  }

  expect_failures = [data.aws_subnet.this]
}

run "reject_dualstack_on_ipv4_subnets" {
  command = plan

  variables {
    network = {
      vpc_id          = "vpc-0123456789abcdef0"
      subnet_ids      = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"]
      ip_address_type = "dualstack"
    }
  }

  expect_failures = [data.aws_subnet.this]
}

run "warn_low_free_ips" {
  command = plan

  override_data {
    target = data.aws_subnet.this[0]
    values = {
      vpc_id                         = "vpc-0123456789abcdef0"
      availability_zone              = "us-east-1a"
      owner_id                       = "111122223333"
      available_ip_address_count     = 5
      ipv6_cidr_block_association_id = ""
    }
  }

  expect_failures = [check.subnet_free_ips]
}

# ---------------------------------------------------------------------------
# Negative runs: target groups
# ---------------------------------------------------------------------------

run "reject_target_group_key" {
  command = plan

  variables {
    target_groups = {
      appliances = {}
      Bad-Key    = {}
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_empty_target_groups" {
  command = plan

  variables {
    target_groups = {}
  }

  expect_failures = [var.target_groups]
}

run "reject_target_type_lambda" {
  command = plan

  variables {
    target_groups = {
      appliances = { target_type = "lambda" }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_target_type_alb" {
  command = plan

  variables {
    target_groups = {
      appliances = { target_type = "alb" }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_deregistration_delay" {
  command = plan

  variables {
    target_groups = {
      appliances = { deregistration_delay = 3601 }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_target_failover" {
  command = plan

  variables {
    target_groups = {
      appliances = { target_failover = "drain" }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_stickiness_lb_cookie" {
  command = plan

  variables {
    target_groups = {
      appliances = { stickiness = { type = "lb_cookie" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_stickiness_source_ip" {
  command = plan

  variables {
    target_groups = {
      appliances = { stickiness = { type = "source_ip" } }
    }
  }

  expect_failures = [var.target_groups]
}

# ---------------------------------------------------------------------------
# Negative runs: health checks
# ---------------------------------------------------------------------------

run "reject_interval_below_timeout" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { interval = 5, timeout = 6 } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_health_check_protocol" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { protocol = "UDP" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_path_with_tcp" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { path = "/healthz" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_matcher_with_tcp" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { matcher = "200" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_matcher_out_of_range" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { protocol = "HTTP", matcher = "200-499" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_matcher_malformed" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { protocol = "HTTP", matcher = "2xx" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_path_without_slash" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { protocol = "HTTP", path = "healthz" } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_healthy_threshold" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { healthy_threshold = 11 } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_unhealthy_threshold" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { unhealthy_threshold = 1 } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_interval_range" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { interval = 301 } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_timeout_range" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { timeout = 1 } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_health_check_port_zero" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { port = 0 } }
    }
  }

  expect_failures = [var.target_groups]
}

run "reject_health_check_port_65536" {
  command = plan

  variables {
    target_groups = {
      appliances = { health_check = { port = 65536 } }
    }
  }

  expect_failures = [var.target_groups]
}

# ---------------------------------------------------------------------------
# Negative runs: listener
# ---------------------------------------------------------------------------

run "reject_listener_unknown_target_group" {
  command = plan

  variables {
    listener = { target_group = "missing" }
  }

  expect_failures = [var.listener]
}

run "reject_listener_idle_timeout_low" {
  command = plan

  variables {
    listener = { target_group = "appliances", tcp_idle_timeout_seconds = 59 }
  }

  expect_failures = [var.listener]
}

run "reject_listener_idle_timeout_high" {
  command = plan

  variables {
    listener = { target_group = "appliances", tcp_idle_timeout_seconds = 6001 }
  }

  expect_failures = [var.listener]
}

run "reject_idle_timeout_with_3_tuple_stickiness" {
  command = plan

  variables {
    target_groups = {
      appliances = { stickiness = { type = "source_ip_dest_ip_proto" } }
    }
    listener = { target_group = "appliances", tcp_idle_timeout_seconds = 600 }
  }

  expect_failures = [var.listener]
}

run "reject_idle_timeout_with_2_tuple_stickiness" {
  command = plan

  variables {
    target_groups = {
      appliances = { stickiness = { type = "source_ip_dest_ip" } }
    }
    listener = { target_group = "appliances", tcp_idle_timeout_seconds = 600 }
  }

  expect_failures = [var.listener]
}

# ---------------------------------------------------------------------------
# Negative runs: attachments
# ---------------------------------------------------------------------------

run "reject_attachment_key" {
  command = plan

  variables {
    attachments = {
      "Appliance-A" = { target_group = "appliances", target_id = "i-0123456789abcdef0" }
    }
  }

  expect_failures = [var.attachments]
}

run "reject_attachment_unknown_target_group" {
  command = plan

  variables {
    attachments = {
      appliance_a = { target_group = "missing", target_id = "i-0123456789abcdef0" }
    }
  }

  expect_failures = [var.attachments]
}

run "reject_instance_id_on_ip_group" {
  command = plan

  variables {
    target_groups = {
      appliances = { target_type = "ip" }
    }
    attachments = {
      appliance_a = { target_group = "appliances", target_id = "i-0123456789abcdef0" }
    }
  }

  expect_failures = [var.attachments]
}

run "reject_ip_on_instance_group" {
  command = plan

  variables {
    attachments = {
      appliance_a = { target_group = "appliances", target_id = "10.0.1.10" }
    }
  }

  expect_failures = [var.attachments]
}

# 198.51.100.10 is outside the VPC's blocks (primary 203.0.113.0/24, secondary 192.0.2.0/24) and
# outside RFC 1918 and RFC 6598.
run "reject_ip_target_outside_vpc_and_private_ranges" {
  command = plan

  override_data {
    target = data.aws_vpc.this
    values = {
      id         = "vpc-0123456789abcdef0"
      cidr_block = "203.0.113.0/24"
      cidr_block_associations = [
        { association_id = "vpc-cidr-assoc-0aaaaaaaaaaaaaaa1", cidr_block = "203.0.113.0/24", state = "associated" },
        { association_id = "vpc-cidr-assoc-0bbbbbbbbbbbbbbb2", cidr_block = "192.0.2.0/24", state = "associated" },
      ]
    }
  }

  variables {
    target_groups = {
      appliances = { target_type = "ip" }
    }
    attachments = {
      appliance_a = { target_group = "appliances", target_id = "198.51.100.10" }
    }
  }

  expect_failures = [var.attachments]
}

# A public address in the VPC's primary block is accepted.
run "accept_in_vpc_public_ip_target" {
  command = plan

  override_data {
    target = data.aws_vpc.this
    values = {
      id         = "vpc-0123456789abcdef0"
      cidr_block = "203.0.113.0/24"
      cidr_block_associations = [
        { association_id = "vpc-cidr-assoc-0aaaaaaaaaaaaaaa1", cidr_block = "203.0.113.0/24", state = "associated" },
      ]
    }
  }

  variables {
    target_groups = {
      appliances = { target_type = "ip" }
    }
    attachments = {
      appliance_a = { target_group = "appliances", target_id = "203.0.113.10" }
    }
  }

  assert {
    condition     = aws_lb_target_group_attachment.this["appliance_a"].target_id == "203.0.113.10"
    error_message = "An ip target inside the VPC's primary IPv4 CIDR block is accepted, even when the block is public."
  }
}

# An address in a secondary VPC block (outside the primary block and the private ranges) is accepted.
run "accept_secondary_vpc_cidr_ip_target" {
  command = plan

  override_data {
    target = data.aws_vpc.this
    values = {
      id         = "vpc-0123456789abcdef0"
      cidr_block = "10.0.0.0/16"
      cidr_block_associations = [
        { association_id = "vpc-cidr-assoc-0aaaaaaaaaaaaaaa1", cidr_block = "10.0.0.0/16", state = "associated" },
        { association_id = "vpc-cidr-assoc-0bbbbbbbbbbbbbbb2", cidr_block = "198.51.100.0/24", state = "associated" },
      ]
    }
  }

  variables {
    target_groups = {
      appliances = { target_type = "ip" }
    }
    attachments = {
      appliance_a = { target_group = "appliances", target_id = "198.51.100.20" }
    }
  }

  assert {
    condition     = aws_lb_target_group_attachment.this["appliance_a"].target_id == "198.51.100.20"
    error_message = "An ip target inside a secondary IPv4 CIDR block of the VPC is accepted."
  }
}

# A secondary block that is no longer associated does not count.
run "reject_ip_target_in_disassociated_vpc_cidr" {
  command = plan

  override_data {
    target = data.aws_vpc.this
    values = {
      id         = "vpc-0123456789abcdef0"
      cidr_block = "10.0.0.0/16"
      cidr_block_associations = [
        { association_id = "vpc-cidr-assoc-0aaaaaaaaaaaaaaa1", cidr_block = "10.0.0.0/16", state = "associated" },
        { association_id = "vpc-cidr-assoc-0bbbbbbbbbbbbbbb2", cidr_block = "198.51.100.0/24", state = "disassociated" },
      ]
    }
  }

  variables {
    target_groups = {
      appliances = { target_type = "ip" }
    }
    attachments = {
      appliance_a = { target_group = "appliances", target_id = "198.51.100.20" }
    }
  }

  expect_failures = [var.attachments]
}

run "reject_availability_zone_on_instance_group" {
  command = plan

  variables {
    attachments = {
      appliance_a = { target_group = "appliances", target_id = "i-0123456789abcdef0", availability_zone = "us-east-1a" }
    }
  }

  expect_failures = [var.attachments]
}

run "accept_rfc6598_ip_target" {
  command = plan

  variables {
    target_groups = {
      appliances = { target_type = "ip" }
    }
    attachments = {
      appliance_a = { target_group = "appliances", target_id = "100.64.0.10" }
      appliance_b = { target_group = "appliances", target_id = "172.31.255.254" }
      appliance_c = { target_group = "appliances", target_id = "192.168.1.1" }
    }
  }

  assert {
    condition     = length(aws_lb_target_group_attachment.this) == 3
    error_message = "RFC 1918 and RFC 6598 addresses are accepted on ip target groups."
  }
}

# ---------------------------------------------------------------------------
# Negative runs: endpoint service
# ---------------------------------------------------------------------------

# Only the dedicated "*" rule rejects this value (the ARN rule skips "*"), so this run fails if that
# rule is removed.
run "reject_wildcard_principal" {
  command = plan

  variables {
    endpoint_service = {
      acceptance_required = false
      allowed_principals  = { everyone = "*" }
    }
  }

  expect_failures = [var.endpoint_service]
}

run "reject_malformed_principal" {
  command = plan

  variables {
    endpoint_service = {
      allowed_principals = { consumer = "arn:aws:iam::444455556666:group/admins" }
    }
  }

  expect_failures = [var.endpoint_service]
}

run "reject_principals_without_service" {
  command = plan

  variables {
    endpoint_service = {
      create             = false
      allowed_principals = { consumer = "arn:aws:iam::444455556666:root" }
    }
  }

  expect_failures = [var.endpoint_service]
}

run "reject_ipv6_service_on_ipv4_lb" {
  command = plan

  variables {
    endpoint_service = {
      supported_ip_address_types = ["ipv4", "ipv6"]
    }
  }

  expect_failures = [var.endpoint_service]
}

run "reject_unknown_ip_address_type" {
  command = plan

  variables {
    endpoint_service = {
      supported_ip_address_types = ["ipv5"]
    }
  }

  expect_failures = [var.endpoint_service]
}

run "reject_empty_ip_address_types" {
  command = plan

  variables {
    endpoint_service = {
      supported_ip_address_types = []
    }
  }

  expect_failures = [var.endpoint_service]
}

# ---------------------------------------------------------------------------
# Negative runs: alarms
# ---------------------------------------------------------------------------

run "reject_unknown_threshold_key" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      thresholds    = { unhealthy_hosts__missing = 1 }
    }
  }

  expect_failures = [var.alarms]
}

run "reject_unknown_disabled_key" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      disabled      = ["target_response_time"]
    }
  }

  expect_failures = [var.alarms]
}

run "reject_negative_threshold" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts"
      thresholds    = { rejected_flows = -1 }
    }
  }

  expect_failures = [var.alarms]
}

run "reject_sns_topic_arn" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:ops-alerts"
    }
  }

  expect_failures = [var.alarms]
}
