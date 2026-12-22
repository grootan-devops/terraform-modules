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

# Internet-facing dualstack NLB with Elastic IPs, a TLS listener with mutual TLS and
# an extra certificate, a TCP listener in front of an Application Load Balancer, an
# IPv6 source-IP rule, security group rules, access logs and alarms.
#
# The log bucket and its policy are owned by the caller. Attach
# access_logs_bucket_policy_statement_json (and, for an SSE-KMS bucket,
# access_logs_key_policy_statement_json in the key policy) and make this module depend
# on the bucket policy, or the first apply fails with AccessDenied.
module "nlb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/nlb?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "edge"

  network = {
    vpc_id                 = "vpc-0123456789abcdef0"
    internet_facing        = true
    ip_address_type        = "dualstack"
    ipv6_source_nat_prefix = true
    subnet_mappings = {
      a = { subnet_id = "subnet-0123456789abcdef0", allocation_id = "eipalloc-0123456789abcdef0" }
      b = { subnet_id = "subnet-0123456789abcdef1", allocation_id = "eipalloc-0123456789abcdef1" }
      c = { subnet_id = "subnet-0123456789abcdef2", allocation_id = "eipalloc-0123456789abcdef2" }
    }
  }

  security_group = {
    ingress = {
      tls_ipv4 = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0", description = "Clients over TLS" }
      tls_ipv6 = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv6 = "::/0", description = "Clients over TLS" }
      app_ipv4 = { ip_protocol = "tcp", from_port = 8080, to_port = 8080, cidr_ipv4 = "0.0.0.0/0", description = "Clients over TCP" }
      app_ipv6 = { ip_protocol = "tcp", from_port = 8080, to_port = 8080, cidr_ipv6 = "::/0", description = "Clients over TCP" }
    }
    egress = {
      targets_ipv4 = { ip_protocol = "tcp", from_port = 8080, to_port = 8443, cidr_ipv4 = "10.0.0.0/16", description = "Targets and health checks" }
      targets_ipv6 = { ip_protocol = "tcp", from_port = 8080, to_port = 8080, cidr_ipv6 = "2001:db8::/56", description = "IPv6 targets" }
    }
  }

  ha = {
    multi_az                  = true
    cross_zone_enabled        = false
    zonal_shift_enabled       = true
    dns_client_routing_policy = "any_availability_zone"
  }

  load_balancer = {
    deletion_protection = true
  }

  access_logs = {
    bucket = "shop-prod-lb-logs"
    prefix = "edge"
  }

  target_groups = {
    app = {
      protocol             = "TLS"
      port                 = 8443
      target_type          = "ip"
      deregistration_delay = 60
      health_check = {
        protocol = "HTTPS"
        path     = "/healthz"
        matcher  = "200-399"
      }
      target_group_health = {
        dns_failover            = { minimum_healthy_targets_percentage = "50" }
        unhealthy_state_routing = { minimum_healthy_targets_percentage = "50" }
      }
      targets = {
        a = { target_id = "10.0.1.10" }
        b = { target_id = "10.0.2.10" }
      }
    }
    tcp_v4 = {
      protocol    = "TCP"
      port        = 8080
      target_type = "ip"
      targets = {
        a = { target_id = "10.0.1.20" }
      }
    }
    tcp_v6 = {
      protocol        = "TCP"
      port            = 8080
      target_type     = "ip"
      ip_address_type = "ipv6"
      targets = {
        a = { target_id = "2001:db8::20" }
      }
    }
    web = {
      protocol    = "TCP"
      port        = 80
      target_type = "alb"
      health_check = {
        protocol = "HTTP"
        path     = "/healthz"
      }
      targets = {
        alb = { target_id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-prod-web/1a2b3c4d5e6f7a8b" }
      }
    }
  }

  listeners = {
    tls = {
      port            = 443
      protocol        = "TLS"
      certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
      additional_certificate_arns = {
        legacy_domain = "arn:aws:acm:eu-west-1:111122223333:certificate/1f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
      }
      alpn_policy = "HTTP2Preferred"
      mutual_authentication = {
        trust_store_arn                = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:truststore/shop-clients/1a2b3c4d5e6f7a8b"
        advertise_trust_store_ca_names = true
      }
      default_action = {
        target_groups = { app = {} }
      }
    }
    tcp = {
      port                     = 8080
      protocol                 = "TCP"
      tcp_idle_timeout_seconds = 900
      default_action = {
        target_groups = { tcp_v4 = {} }
      }
      rules = {
        ipv6_clients = {
          priority        = 10
          ip_address_type = "ipv6"
          target_groups   = { tcp_v6 = {} }
        }
      }
    }
    web = {
      port     = 80
      protocol = "TCP"
      default_action = {
        target_groups = { web = {} }
      }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:shop-prod-alerts"
    disabled      = ["port_allocation_errors"]
    thresholds = {
      tcp_elb_resets = 500
    }
  }

  tags = {
    CostCentre = "edge"
  }
}

output "dns_name" {
  value = module.nlb.dns_name
}

output "zone_id" {
  value = module.nlb.zone_id
}

output "target_group_arns" {
  value = module.nlb.target_group_arns
}

output "access_logs_bucket_policy" {
  value = module.nlb.access_logs_bucket_policy_statement_json
}

output "access_logs_key_policy" {
  value = module.nlb.access_logs_key_policy_statement_json
}
