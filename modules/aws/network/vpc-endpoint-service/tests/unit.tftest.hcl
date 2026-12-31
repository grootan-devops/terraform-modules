variables {
  application = "orders"
  environment = "dev"
  name        = "api"

  network_load_balancer_arns = { main = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/net/orders-dev-api/0123456789abcdef" }
}

mock_provider "aws" {
  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_vpc_endpoint_service" {
    defaults = {
      id                             = "vpce-svc-0123456789abcdef0"
      arn                            = "arn:aws:ec2:us-east-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0"
      service_name                   = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0"
      availability_zones             = ["us-east-1a", "us-east-1b"]
      private_dns_name_configuration = [{ name = "_abc123", type = "TXT", value = "vpce:abc123", state = "pendingVerification" }]
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_vpc_endpoint_service.this.acceptance_required == true
    error_message = "Connections are accepted by hand by default."
  }

  assert {
    condition     = aws_vpc_endpoint_service.this.network_load_balancer_arns == toset(values(var.network_load_balancer_arns))
    error_message = "The load balancer is behind the service."
  }

  assert {
    condition     = aws_vpc_endpoint_service.this.supported_ip_address_types == toset(["ipv4"])
    error_message = "IPv4 only."
  }

  assert {
    condition     = length(aws_vpc_endpoint_service_allowed_principal.this) == 0 && length(aws_vpc_endpoint_connection_accepter.this) == 0
    error_message = "Nobody is allowed and nothing is accepted."
  }

  assert {
    condition     = length(aws_vpc_endpoint_service_private_dns_verification.this) == 0 && length(aws_vpc_endpoint_connection_notification.this) == 0 && length(local.alarms) == 0
    error_message = "Private DNS, notifications and alarms are off."
  }

  assert {
    condition     = aws_vpc_endpoint_service.this.tags == tomap({ Application = "orders", Environment = "dev", Name = "orders-dev-api", ManagedBy = "Terraform" })
    error_message = "The service has the governance tags."
  }
}

run "outputs" {
  command = apply

  assert {
    condition     = output.id == "vpce-svc-0123456789abcdef0" && endswith(output.arn, "vpc-endpoint-service/vpce-svc-0123456789abcdef0")
    error_message = "id and arn are set."
  }

  assert {
    condition     = output.service_name == "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0" && output.availability_zones == toset(["us-east-1a", "us-east-1b"])
    error_message = "Consumers get the name and the zones."
  }

  assert {
    condition     = output.private_dns_name_configuration == null && length(output.alarm_arns) == 0
    error_message = "No private DNS and no alarms."
  }
}

run "tags_merge" {
  command = plan

  variables {
    tags = {
      Team = "orders"
      Name = "other"
    }
  }

  assert {
    condition     = aws_vpc_endpoint_service.this.tags["Team"] == "orders" && aws_vpc_endpoint_service.this.tags["Name"] == "orders-dev-api"
    error_message = "Caller tags stay, and governance tags win."
  }
}

run "gateway_load_balancer" {
  command = plan

  variables {
    network_load_balancer_arns = {}
    gateway_load_balancer_arns = { main = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/gwy/inspection/0123456789abcdef" }
  }

  assert {
    condition     = aws_vpc_endpoint_service.this.gateway_load_balancer_arns == toset(values(var.gateway_load_balancer_arns)) && local.network == false
    error_message = "The Gateway Load Balancer is behind the service."
  }
}

run "principals" {
  command = plan

  variables {
    allowed_principals = {
      spoke = "arn:aws:iam::444455556666:root"
      role  = "arn:aws:iam::444455556666:role/app"
    }
  }

  assert {
    condition     = length(aws_vpc_endpoint_service_allowed_principal.this) == 2 && aws_vpc_endpoint_service_allowed_principal.this["spoke"].principal_arn == "arn:aws:iam::444455556666:root"
    error_message = "One entry for each principal."
  }
}

run "all_principals" {
  command = plan

  variables {
    allow_all_principals = true
  }

  assert {
    condition     = length(aws_vpc_endpoint_service_allowed_principal.this) == 1 && aws_vpc_endpoint_service_allowed_principal.this["everyone"].principal_arn == "*"
    error_message = "Everyone is allowed only with the own input."
  }
}

run "accept_connections" {
  command = apply

  variables {
    accept_connections = { shop = "vpce-0123456789abcdef0" }
  }

  assert {
    condition     = aws_vpc_endpoint_connection_accepter.this["shop"].vpc_endpoint_id == "vpce-0123456789abcdef0"
    error_message = "The connection is accepted."
  }
}

run "automatic_acceptance" {
  command = plan

  variables {
    acceptance_required = false
  }

  assert {
    condition     = aws_vpc_endpoint_service.this.acceptance_required == false
    error_message = "AWS accepts by itself."
  }
}

run "private_dns_without_verification" {
  command = apply

  variables {
    private_dns = { name = "api.example.com" }
  }

  assert {
    condition     = aws_vpc_endpoint_service.this.private_dns_name == "api.example.com" && length(aws_vpc_endpoint_service_private_dns_verification.this) == 0
    error_message = "The name is set and not yet verified."
  }

  assert {
    condition     = output.private_dns_name_configuration.name == "_abc123" && output.private_dns_name_configuration.type == "TXT" && output.private_dns_name_configuration.value == "vpce:abc123"
    error_message = "The output holds the record to create."
  }
}

run "private_dns_with_verification" {
  command = apply

  variables {
    private_dns = { name = "*.example.com", verify = true, wait_for_verification = true }
  }

  assert {
    condition     = aws_vpc_endpoint_service_private_dns_verification.this[0].wait_for_verification == true
    error_message = "The verification waits."
  }
}

run "more_regions_and_ip_types" {
  command = plan

  variables {
    supported_regions          = ["eu-central-1"]
    supported_ip_address_types = ["ipv4", "ipv6"]
  }

  assert {
    condition     = aws_vpc_endpoint_service.this.supported_regions == toset(["us-east-1", "eu-central-1"])
    error_message = "The own Region stays in the list."
  }

  assert {
    condition     = aws_vpc_endpoint_service.this.supported_ip_address_types == toset(["ipv4", "ipv6"])
    error_message = "Both IP versions."
  }
}

run "notifications" {
  command = plan

  variables {
    notifications = {
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:endpoint-events"
    }
  }

  assert {
    condition     = aws_vpc_endpoint_connection_notification.this[0].connection_events == toset(["Connect", "Accept", "Reject", "Delete"]) && aws_vpc_endpoint_connection_notification.this[0].connection_notification_arn == "arn:aws:sns:us-east-1:111122223333:endpoint-events"
    error_message = "All events by default."
  }
}

run "alarms_need_thresholds" {
  command = plan

  variables {
    alarms = { create = true }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "No alarm has a default threshold."
  }
}

run "alarms" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:endpoint-events"
      thresholds    = { rst_packets_sent = 0, endpoints_count = 1 }
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["rst_packets_sent", "endpoints_count"])
    error_message = "Both alarms are created."
  }

  assert {
    condition     = local.alarms["endpoints_count"].comparison_operator == "LessThanThreshold" && local.alarms["rst_packets_sent"].dimensions["Service Id"] == "vpce-svc-0123456789abcdef0"
    error_message = "The alarms watch this service."
  }
}

run "alarms_disabled" {
  command = plan

  variables {
    alarms = {
      create     = true
      disabled   = ["rst_packets_sent"]
      thresholds = { rst_packets_sent = 0, endpoints_count = 1 }
    }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["endpoints_count"])
    error_message = "disabled wins over thresholds."
  }
}

run "everything_on" {
  command = apply

  state_key = "lifecycle"

  variables {
    allowed_principals = { spoke = "arn:aws:iam::444455556666:root" }
    accept_connections = { shop = "vpce-0123456789abcdef0" }
    private_dns        = { name = "api.example.com", verify = true }
    supported_regions  = ["eu-central-1"]
    notifications = {
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:endpoint-events"
    }
    alarms = {
      create     = true
      thresholds = { endpoints_count = 1 }
    }
  }

  assert {
    condition     = length(aws_vpc_endpoint_connection_accepter.this) == 1 && length(aws_vpc_endpoint_service_private_dns_verification.this) == 1 && length(output.alarm_arns) == 1
    error_message = "Every option is on."
  }
}

run "everything_off_again" {
  command = apply

  state_key = "lifecycle"

  variables {
    supported_regions = ["us-east-1"]
  }

  assert {
    condition     = length(aws_vpc_endpoint_service_allowed_principal.this) == 0 && length(aws_vpc_endpoint_connection_accepter.this) == 0 && length(aws_vpc_endpoint_service_private_dns_verification.this) == 0
    error_message = "The options go."
  }

  assert {
    condition     = length(aws_vpc_endpoint_connection_notification.this) == 0 && length(output.alarm_arns) == 0 && output.id == "vpce-svc-0123456789abcdef0"
    error_message = "The service stays."
  }

  assert {
    condition     = aws_vpc_endpoint_service.this.supported_regions == toset(["us-east-1"])
    error_message = "Only the own Region again."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                       = null
    gateway_load_balancer_arns = null
    allowed_principals         = null
    allow_all_principals       = null
    acceptance_required        = null
    accept_connections         = null
    private_dns                = null
    supported_regions          = null
    supported_ip_address_types = null
    notifications              = null
    alarms                     = null
  }

  assert {
    condition     = aws_vpc_endpoint_service.this.acceptance_required == true && aws_vpc_endpoint_service.this.supported_ip_address_types == toset(["ipv4"])
    error_message = "null behaves as not set."
  }

  assert {
    condition     = length(aws_vpc_endpoint_service_allowed_principal.this) == 0 && length(aws_vpc_endpoint_connection_notification.this) == 0
    error_message = "Options stay off."
  }
}

run "wrong_application" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "reserved_tag" {
  command = plan

  variables {
    tags = { "aws:x" = "y" }
  }

  expect_failures = [var.tags]
}

run "no_load_balancer" {
  command = plan

  variables {
    network_load_balancer_arns = {}
  }

  expect_failures = [var.network_load_balancer_arns]
}

run "two_kinds_of_load_balancer" {
  command = plan

  variables {
    gateway_load_balancer_arns = { main = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/gwy/inspection/0123456789abcdef" }
  }

  expect_failures = [var.network_load_balancer_arns]
}

run "application_load_balancer" {
  command = plan

  variables {
    network_load_balancer_arns = { main = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/web/0123456789abcdef" }
  }

  expect_failures = [var.network_load_balancer_arns]
}

run "wrong_gateway_load_balancer" {
  command = plan

  variables {
    network_load_balancer_arns = {}
    gateway_load_balancer_arns = { main = "inspection" }
  }

  expect_failures = [var.gateway_load_balancer_arns]
}

run "star_principal" {
  command = plan

  variables {
    allowed_principals = { all = "*" }
  }

  expect_failures = [var.allowed_principals]
}

run "reserved_principal_key" {
  command = plan

  variables {
    allowed_principals = { everyone = "arn:aws:iam::444455556666:root" }
  }

  expect_failures = [var.allowed_principals]
}

run "wrong_endpoint_id" {
  command = plan

  variables {
    accept_connections = { shop = "shop" }
  }

  expect_failures = [var.accept_connections]
}

run "accept_without_acceptance" {
  command = plan

  variables {
    acceptance_required = false
    accept_connections  = { shop = "vpce-0123456789abcdef0" }
  }

  expect_failures = [var.accept_connections]
}

run "wrong_domain" {
  command = plan

  variables {
    private_dns = { name = "API" }
  }

  expect_failures = [var.private_dns]
}

run "private_dns_on_gateway_load_balancer" {
  command = plan

  variables {
    network_load_balancer_arns = {}
    gateway_load_balancer_arns = { main = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/gwy/inspection/0123456789abcdef" }
    private_dns                = { name = "api.example.com" }
  }

  expect_failures = [var.private_dns]
}

run "wait_without_verify" {
  command = plan

  variables {
    private_dns = { name = "api.example.com", wait_for_verification = true }
  }

  expect_failures = [var.private_dns]
}

run "wrong_region" {
  command = plan

  variables {
    supported_regions = ["europe"]
  }

  expect_failures = [var.supported_regions]
}

run "regions_on_gateway_load_balancer" {
  command = plan

  variables {
    network_load_balancer_arns = {}
    gateway_load_balancer_arns = { main = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/gwy/inspection/0123456789abcdef" }
    supported_regions          = ["eu-central-1"]
  }

  expect_failures = [var.supported_regions]
}

run "wrong_ip_type" {
  command = plan

  variables {
    supported_ip_address_types = ["dualstack"]
  }

  expect_failures = [var.supported_ip_address_types]
}

run "wrong_topic" {
  command = plan

  variables {
    notifications = { sns_topic_arn = "topic" }
  }

  expect_failures = [var.notifications]
}

run "wrong_event" {
  command = plan

  variables {
    notifications = {
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:endpoint-events"
      events        = []
    }
  }

  expect_failures = [var.notifications]
}

run "unknown_alarm_key" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { active_connections = 1 } }
  }

  expect_failures = [var.alarms]
}

run "negative_threshold" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { endpoints_count = -1 } }
  }

  expect_failures = [var.alarms]
}

run "name_too_long_fails" {
  command = plan

  variables {
    name = join("", [for index in range(200) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_too_many_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "team-${index}" => "x" }
  }

  expect_failures = [var.tags]
}
