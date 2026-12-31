terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "eu-central-1"
}

locals {
  zones  = ["eu-central-1a", "eu-central-1b"]
  spokes = { orders = 1, billing = 2 }

  # Copies all traffic of these network interfaces to the Network Load Balancer of your inspection tool. No interfaces means no copies: {}.
  mirror = {
    load_balancer_arn = "arn:aws:elasticloadbalancing:eu-central-1:111122223333:loadbalancer/net/inspection/0123456789abcdef"
    interfaces        = { orders-api = "eni-0123456789abcdef0" }
  }
}

module "hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/hub?ref=<version>"

  application  = "platform"
  environment  = "prod"
  name         = "hub"
  route_tables = ["spokes", "inspection"]

  attachments = merge(
    {
      for spoke in keys(local.spokes) : spoke => {
        id           = module.spoke_attachment[spoke].id
        route_table  = "spokes"
        propagate_to = ["inspection"]
      }
    },
    {
      egress   = { id = module.egress_attachment.id, route_table = "spokes" }
      firewall = { id = module.firewall_attachment.id, route_table = "inspection" }
    },
  )

  routes = {
    all-to-firewall = { route_table = "spokes", cidr_block = "0.0.0.0/0", attachment = "firewall" }
    to-internet     = { route_table = "inspection", cidr_block = "0.0.0.0/0", attachment = "egress" }
  }
}

module "firewall_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "firewall"
  cidr_block  = "10.250.0.0/24"
  encryption  = "aws_key"

  subnets = {
    hub = {
      type                 = "isolated"
      cidr_blocks          = { eu-central-1a = "10.250.0.0/28", eu-central-1b = "10.250.0.16/28" }
      route_table_per_zone = true
    }
    firewall = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.250.0.32/28", eu-central-1b = "10.250.0.48/28" }
    }
    # For the inspection tool of mirror. The copies reach it from the hub, without the firewall.
    tools = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.250.0.64/28", eu-central-1b = "10.250.0.80/28" }
    }
  }
}

module "firewall_attachment" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application        = "platform"
  environment        = "prod"
  name               = "firewall"
  transit_gateway_id = module.hub.id
  vpc_id             = module.firewall_vpc.id
  subnet_ids         = module.firewall_vpc.subnet_ids_by_zone["hub"]
  appliance_mode     = true

  routes = {
    route_table_ids         = { for key, id in module.firewall_vpc.route_table_ids : key => id if startswith(key, "firewall") }
    destination_cidr_blocks = ["0.0.0.0/0"]
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "firewall"
}

resource "aws_networkfirewall_rule_group" "between_vpcs" {
  name     = "platform-prod-central-between-vpcs"
  type     = "STATEFUL"
  capacity = 10

  encryption_configuration {
    type   = "CUSTOMER_KMS"
    key_id = module.kms.arn
  }

  rule_group {
    rule_variables {
      ip_sets {
        key = "HOME_NET"

        ip_set {
          definition = ["10.0.0.0/8"]
        }
      }
    }

    rules_source {
      stateful_rule {
        action = "PASS"

        header {
          protocol         = "TCP"
          source           = "$HOME_NET"
          source_port      = "ANY"
          direction        = "FORWARD"
          destination      = "$HOME_NET"
          destination_port = "443"
        }

        rule_option {
          keyword  = "sid"
          settings = ["1000"]
        }
      }
    }

    stateful_rule_options {
      rule_order = "STRICT_ORDER"
    }
  }
}

resource "aws_networkfirewall_rule_group" "allowed_domains" {
  name     = "platform-prod-central-allowed-domains"
  type     = "STATEFUL"
  capacity = 100

  encryption_configuration {
    type   = "CUSTOMER_KMS"
    key_id = module.kms.arn
  }

  rule_group {
    rule_variables {
      ip_sets {
        key = "HOME_NET"

        ip_set {
          definition = ["10.0.0.0/8"]
        }
      }
    }

    rules_source {
      rules_source_list {
        generated_rules_type = "ALLOWLIST"
        target_types         = ["TLS_SNI", "HTTP_HOST"]
        targets              = [".amazonaws.com", "api.example.com"]
      }
    }

    stateful_rule_options {
      rule_order = "STRICT_ORDER"
    }
  }
}

resource "aws_networkfirewall_firewall_policy" "central" {
  name = "platform-prod-central"

  encryption_configuration {
    type   = "CUSTOMER_KMS"
    key_id = module.kms.arn
  }

  firewall_policy {
    stateless_default_actions          = ["aws:forward_to_sfe"]
    stateless_fragment_default_actions = ["aws:forward_to_sfe"]
    stateful_default_actions           = ["aws:drop_established", "aws:alert_established"]

    stateful_engine_options {
      rule_order = "STRICT_ORDER"
    }

    stateful_rule_group_reference {
      priority     = 10
      resource_arn = aws_networkfirewall_rule_group.between_vpcs.arn
    }

    stateful_rule_group_reference {
      priority     = 20
      resource_arn = aws_networkfirewall_rule_group.allowed_domains.arn
    }
  }
}

resource "aws_networkfirewall_firewall" "central" {
  name                = "platform-prod-central"
  vpc_id              = module.firewall_vpc.id
  firewall_policy_arn = aws_networkfirewall_firewall_policy.central.arn
  delete_protection   = true

  encryption_configuration {
    type   = "CUSTOMER_KMS"
    key_id = module.kms.arn
  }

  dynamic "subnet_mapping" {
    for_each = toset(local.zones)

    content {
      subnet_id = module.firewall_vpc.subnet_ids_by_zone["firewall"][subnet_mapping.value]
    }
  }
}

locals {
  firewall_endpoint_ids = {
    for state in flatten(aws_networkfirewall_firewall.central.firewall_status[*].sync_states) : state.availability_zone => one(state.attachment[*].endpoint_id)
  }
}

resource "aws_route" "hub_to_firewall" {
  for_each = toset(local.zones)

  route_table_id         = module.firewall_vpc.route_table_ids["hub-${each.key}"]
  destination_cidr_block = "0.0.0.0/0"
  vpc_endpoint_id        = local.firewall_endpoint_ids[each.key]
}

module "egress_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "egress"
  cidr_block  = "10.251.0.0/24"
  encryption  = "aws_key"
  nat         = { mode = "single_zone", zone = "eu-central-1a" }

  subnets = {
    hub = {
      type        = "private"
      cidr_blocks = { eu-central-1a = "10.251.0.0/28", eu-central-1b = "10.251.0.16/28" }
    }
    public = {
      type        = "public"
      cidr_blocks = { eu-central-1a = "10.251.0.32/28", eu-central-1b = "10.251.0.48/28" }
    }
  }
}

module "egress_attachment" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application        = "platform"
  environment        = "prod"
  name               = "egress"
  transit_gateway_id = module.hub.id
  vpc_id             = module.egress_vpc.id
  subnet_ids         = module.egress_vpc.subnet_ids_by_zone["hub"]

  routes = {
    route_table_ids         = { for key, id in module.egress_vpc.route_table_ids : key => id if startswith(key, "public") }
    destination_cidr_blocks = ["10.0.0.0/8"]
  }
}

module "spoke_vpc" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  for_each = local.spokes

  application = each.key
  environment = "prod"
  name        = "main"
  cidr_block  = "10.${each.value}.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.${each.value}.0.0/20", eu-central-1b = "10.${each.value}.16.0/20" }
    }
    hub = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.${each.value}.255.0/28", eu-central-1b = "10.${each.value}.255.16/28" }
    }
  }
}

module "spoke_attachment" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"
  for_each = local.spokes

  application        = each.key
  environment        = "prod"
  name               = "main"
  transit_gateway_id = module.hub.id
  vpc_id             = module.spoke_vpc[each.key].id
  subnet_ids         = module.spoke_vpc[each.key].subnet_ids_by_zone["hub"]

  routes = {
    route_table_ids         = { for key, id in module.spoke_vpc[each.key].route_table_ids : key => id if startswith(key, "app") }
    destination_cidr_blocks = ["0.0.0.0/0"]
  }
}

module "mirror" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/traffic-mirror?ref=<version>"
  count  = length(local.mirror.interfaces) == 0 ? 0 : 1

  application = "platform"
  environment = "prod"
  name        = "inspection"

  targets = { tool = { network_load_balancer_arn = local.mirror.load_balancer_arn } }

  filters = {
    all = {
      ingress_rules = { all = { rule_number = 100, rule_action = "accept", source_cidr_block = "0.0.0.0/0", destination_cidr_block = "0.0.0.0/0" } }
      egress_rules  = { all = { rule_number = 100, rule_action = "accept", source_cidr_block = "0.0.0.0/0", destination_cidr_block = "0.0.0.0/0" } }
    }
  }

  sessions = {
    for label, id in local.mirror.interfaces : label => {
      network_interface_id = id
      session_number       = 1
      target               = "tool"
      filter               = "all"
      # The transit gateway drops packets above 8500 bytes, and each copy gets 54 bytes more.
      packet_length = 8400
    }
  }
}

output "hub_id" {
  description = "ID of the transit gateway."
  value       = module.hub.id
}

output "firewall_vpc_id" {
  description = "VPC of the firewall, for the inspection tool."
  value       = module.firewall_vpc.id
}

output "tool_subnet_ids" {
  description = "Subnets for the inspection tool and its Network Load Balancer."
  value       = module.firewall_vpc.subnet_ids["tools"]
}
