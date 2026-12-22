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
  region = "us-east-1"
}

# A dual-stack GWLB in three Availability Zones with two GENEVE target groups, static
# registrations, an IPv4 and IPv6 endpoint service for two consumer principals, and alarms.
module "gwlb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/gwlb?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "inspect"

  tags = {
    DataClassification = "internal"
  }

  network = {
    vpc_id          = "vpc-0123456789abcdef0"
    subnet_ids      = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2", "subnet-0ccccccccccccccc3"]
    ip_address_type = "dualstack"
  }

  ha = {
    multi_az           = true
    cross_zone_enabled = true
  }

  load_balancer = {
    deletion_protection_enabled = true
  }

  target_groups = {
    firewall = {
      target_type          = "instance"
      deregistration_delay = 120
      target_failover      = "rebalance"
      stickiness           = { type = "source_ip_dest_ip_proto" }
      health_check = {
        protocol = "HTTPS"
        port     = 443
        path     = "/health"
        matcher  = "200"
        interval = 10
        timeout  = 5
      }
    }
    ids = {
      target_type = "ip"
    }
  }

  listener = {
    target_group = "firewall"
  }

  attachments = {
    firewall_a = { target_group = "firewall", target_id = "i-0123456789abcdef0" }
    firewall_b = { target_group = "firewall", target_id = "i-0fedcba9876543210" }
    ids_a      = { target_group = "ids", target_id = "10.0.1.20", availability_zone = "us-east-1a" }
  }

  endpoint_service = {
    create                     = true
    acceptance_required        = true
    supported_ip_address_types = ["ipv4", "ipv6"]
    allowed_principals = {
      spoke_dev  = "arn:aws:iam::444455556666:root"
      spoke_prod = "arn:aws:iam::777788889999:role/network-endpoint-admin"
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:network-alerts"
    disabled      = ["packets_dropped_invalid_flow_cookie"]
    thresholds = {
      rejected_flows = 5
    }
  }
}

output "endpoint_service_name" {
  description = "Service name consumers use for their GatewayLoadBalancer VPC endpoints."
  value       = module.gwlb.endpoint_service_name
}

output "target_group_arns" {
  description = "Target group ARNs to pass to the appliance Auto Scaling groups."
  value       = module.gwlb.target_group_arns
}

output "alarm_arns" {
  description = "Alarm key to ARN."
  value       = module.gwlb.alarm_arns
}
