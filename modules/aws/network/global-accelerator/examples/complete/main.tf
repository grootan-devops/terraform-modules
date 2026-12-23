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

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

provider "aws" {
  alias  = "oregon"
  region = "us-west-2"
}

provider "aws" {
  alias  = "partner"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "kms_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "edge-logs"

  service_principals = {
    flow_logs = {
      service         = "delivery.logs.amazonaws.com"
      actions         = ["kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }
  }
}

#trivy:ignore:AWS-0089
module "flow_log_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "edge-logs"
  kms_key_arn = module.kms_logs.arn

  policy_statements = module.global_accelerator.flow_logs_bucket_policy_statements

  lifecycle_configuration = {
    rules = {
      expire = {
        expiration                    = { days = 3 }
        noncurrent_version_expiration = { noncurrent_days = 1 }
      }
    }
  }
}

module "kms_alarms" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.oregon }

  application = "shop"
  environment = "prod"
  name        = "edge-alarms"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alerts" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"
  providers = { aws = aws.oregon }

  application = "shop"
  environment = "prod"
  name        = "edge-alerts"
  kms_key_arn = module.kms_alarms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-west-2:111122223333:alarm:*" }
}

module "vpc" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "web"

  cidr_block = "10.20.0.0/16"
  encryption = "aws_key"

  subnets = {
    public = {
      type        = "public"
      cidr_blocks = { "eu-west-1a" = "10.20.0.0/24", "eu-west-1b" = "10.20.1.0/24" }
    }
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.20.10.0/24", "eu-west-1b" = "10.20.11.0/24" }
    }
  }
}

module "alb_security_group" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "web-alb"
  vpc_id      = module.vpc.id

  ingress = {
    https = { from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0", description = "Clients of the accelerator" }
    alt   = { from_port = 8443, to_port = 8443, cidr_ipv4 = "0.0.0.0/0", description = "Port override of the accelerator" }
  }
}

module "alb" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/alb?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "web"

  network = {
    vpc_id     = module.vpc.id
    subnet_ids = module.vpc.subnet_ids["private"]
  }

  security_group = {
    create       = false
    existing_ids = [module.alb_security_group.id]
  }

  listeners = {
    https = {
      port            = 443
      protocol        = "HTTPS"
      certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
      default_action = {
        fixed_response = { content_type = "text/plain", status_code = "200", message_body = "ok" }
      }
    }
    alt = {
      port            = 8443
      protocol        = "HTTPS"
      certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
      default_action = {
        fixed_response = { content_type = "text/plain", status_code = "200", message_body = "ok" }
      }
    }
  }

  access_logs = { enabled = false }
}

resource "aws_eip" "standby" {
  domain = "vpc"
}

resource "aws_globalaccelerator_cross_account_attachment" "partner" {
  provider = aws.partner

  name       = "shop-prod-edge"
  principals = ["111122223333"]

  resource {
    endpoint_id = "arn:aws:elasticloadbalancing:us-east-1:444455556666:loadbalancer/net/partner-prod-api/1a2b3c4d5e6f7a8b"
    region      = "us-east-1"
  }
}

module "global_accelerator" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/global-accelerator?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "edge"
  tags        = { Team = "network" }

  enabled         = true
  ip_address_type = "IPV4"
  ip_addresses    = ["203.0.113.10"]

  listeners = {
    web = {
      protocol        = "TCP"
      port_ranges     = [{ from_port = 443, to_port = 443 }]
      client_affinity = "SOURCE_IP"

      endpoint_groups = {
        ireland = {
          region                  = "eu-west-1"
          traffic_dial_percentage = 100

          health_check = {
            protocol         = "HTTPS"
            port             = 443
            path             = "/healthz"
            interval_seconds = 10
            threshold_count  = 3
          }

          port_overrides = [{ listener_port = 443, endpoint_port = 8443 }]

          endpoints = {
            alb = {
              id                     = module.alb.arn
              weight                 = 128
              client_ip_preservation = true
            }
          }
        }

        virginia = {
          region                  = "us-east-1"
          traffic_dial_percentage = 20

          endpoints = {
            partner = {
              id             = "arn:aws:elasticloadbalancing:us-east-1:444455556666:loadbalancer/net/partner-prod-api/1a2b3c4d5e6f7a8b"
              attachment_arn = aws_globalaccelerator_cross_account_attachment.partner.arn
            }
          }
        }
      }
    }

    dns = {
      protocol    = "UDP"
      port_ranges = [{ from_port = 53 }]

      endpoint_groups = {
        virginia = {
          region = "us-east-1"
          endpoints = {
            standby = { id = aws_eip.standby.allocation_id, weight = 10 }
          }
        }
      }
    }
  }

  flow_logs = {
    s3_bucket = module.flow_log_bucket.name
    s3_prefix = "edge"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["web_virginia_unhealthy_endpoints"]
    thresholds    = { web_ireland_unhealthy_endpoints = 2 }
  }
}

output "dns_name" {
  description = "Point your alias record at this name."
  value       = module.global_accelerator.dns_name
}

output "ip_addresses" {
  description = "The fixed addresses, for allow lists."
  value       = module.global_accelerator.ip_addresses
}
