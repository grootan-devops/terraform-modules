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
  region = "eu-west-1"
}

locals {
  # Route table of each protected (workload) subnet, keyed by the AZ the firewall endpoint is in.
  protected_route_table_ids = {
    "eu-west-1a" = "rtb-0123456789abcdef0"
    "eu-west-1b" = "rtb-0123456789abcdef1"
    "eu-west-1c" = "rtb-0123456789abcdef2"
  }
}

module "network_firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/network-firewall?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "egress"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d7ad3d5-8f4c-4a1e-9c7a-3e2f5b6c7d8e"

  firewall = {
    vpc_id      = "vpc-0123456789abcdef0"
    description = "Egress inspection for the shop VPC"
    subnet_mappings = {
      a = { subnet_id = "subnet-0123456789abcdef0" }
      b = { subnet_id = "subnet-0123456789abcdef1" }
      c = { subnet_id = "subnet-0123456789abcdef2" }
    }
    delete_protection                 = true
    subnet_change_protection          = true
    firewall_policy_change_protection = true
    enabled_analysis_types            = ["TLS_SNI", "HTTP_HOST"]
  }

  ha = {
    min_availability_zones = 3
  }

  policy = {
    description              = "Strict order: allow listed egress, drop the rest"
    stateful_rule_order      = "STRICT_ORDER"
    stateful_default_actions = ["aws:drop_established", "aws:alert_established"]
    stream_exception_policy  = "REJECT"
    home_net_cidrs           = ["10.0.0.0/16"]
    stateful_rule_group_references = {
      botnet = {
        arn      = "arn:aws:network-firewall:eu-west-1:aws-managed:stateful-rulegroup/ThreatSignaturesBotnetStrictOrder"
        priority = 1
      }
    }
  }

  rule_groups = {
    block-ssh-in = {
      type     = "STATELESS"
      capacity = 10
      priority = 10
      stateless_rules = [
        {
          priority          = 1
          action            = "aws:drop"
          protocols         = [6]
          sources           = ["0.0.0.0/0"]
          destination_ports = [{ from_port = 22, to_port = 22 }]
        },
      ]
    }
    allowed-domains = {
      type     = "STATEFUL"
      capacity = 100
      priority = 20
      domain_list = {
        generated_rules_type = "ALLOWLIST"
        target_types         = ["TLS_SNI", "HTTP_HOST"]
        targets              = [".amazonaws.com", "api.example.com"]
      }
      ip_sets = { HOME_NET = ["10.0.0.0/16"] }
    }
    ntp-out = {
      type     = "STATEFUL"
      capacity = 10
      priority = 30
      stateful_rules = [
        {
          action           = "PASS"
          protocol         = "NTP"
          source           = "$HOME_NET"
          destination      = "ANY"
          destination_port = "123"
          sid              = 1000
        },
      ]
    }
    suricata = {
      type         = "STATEFUL"
      capacity     = 50
      priority     = 40
      rules_string = <<-EOT
        alert tls $HOME_NET any -> $EXTERNAL_NET 443 (tls.sni; content:"example.org"; nocase; endswith; msg:"TLS to example.org"; sid:2000; rev:1;)
        pass tcp $HOME_NET any -> $EXTERNAL_NET $WEB_PORTS (flow:established,to_server; msg:"web"; sid:2001; rev:1;)
      EOT
      port_sets    = { WEB_PORTS = ["443", "8443"] }
    }
  }

  logging = {
    retention_in_days = 400
    destinations = {
      ALERT = {}
      FLOW  = { type = "S3", bucket_name = "shop-prod-nfw-flow-logs", prefix = "flow" }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:shop-prod-ops"
    thresholds    = { invalid_dropped_packets = 500 }
  }

  tags = {
    DataClassification = "internal"
  }
}

# Send each protected subnet's internet-bound traffic to the firewall endpoint in its own AZ.
resource "aws_route" "protected_to_firewall" {
  for_each = local.protected_route_table_ids

  route_table_id         = each.value
  destination_cidr_block = "0.0.0.0/0"
  vpc_endpoint_id        = module.network_firewall.endpoint_ids[each.key]
}

output "firewall_arn" {
  description = "ARN of the firewall."
  value       = module.network_firewall.arn
}

output "endpoint_ids" {
  description = "Firewall endpoint ID per Availability Zone."
  value       = module.network_firewall.endpoint_ids
}

output "policy_arn" {
  description = "ARN of the firewall policy."
  value       = module.network_firewall.policy_arn
}
