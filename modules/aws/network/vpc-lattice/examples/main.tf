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
  alias  = "reports"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lattice"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:*"] },
      ]
    }
  }

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lattice-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  kms_key_arn = module.kms.arn

  subnets = {
    app      = { type = "private", cidr_blocks = { "us-east-1a" = "10.20.16.0/20", "us-east-1b" = "10.20.32.0/20" } }
    database = { type = "isolated", cidr_blocks = { "us-east-1a" = "10.20.64.0/24", "us-east-1b" = "10.20.65.0/24" } }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "app"
  description = "Apps that call services and databases"
  vpc_id      = module.vpc.id

  egress = {
    services = { prefix_list_id = module.lattice.prefix_list_id, from_port = 443 }
    postgres = { cidr_ipv4 = "129.224.0.0/17", from_port = 5432 }
  }
}

module "network_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "service-network"
  description = "Who in the VPC may use the service network"
  vpc_id      = module.vpc.id

  ingress = {
    services = { security_group_id = module.app_security_group.id, from_port = 443 }
    postgres = { security_group_id = module.app_security_group.id, from_port = 5432 }
  }
}

module "targets_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "prices"
  description = "Prices containers"
  vpc_id      = module.vpc.id

  ingress = { lattice = { prefix_list_id = module.lattice.prefix_list_id, from_port = 8443 } }
}

module "gateway_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "db-gateway"
  description = "Resource gateway to the databases"
  vpc_id      = module.vpc.id

  egress = {
    postgres = { security_group_id = module.database_security_group.id, from_port = 5432 }
    others   = { cidr_ipv4 = module.vpc.cidr_block, from_port = 1024, to_port = 65535 }
  }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "database"
  description = "Orders database"
  vpc_id      = module.vpc.id

  ingress = { lattice = { security_group_id = module.gateway_security_group.id, from_port = 5432 } }
}

module "lattice" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-lattice?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lattice"
  tags        = { Team = "platform" }

  service_network = {
    auth_type = "AWS_IAM"
    access    = { organization_ids = ["o-exampleorgid"] }

    vpcs = {
      main = {
        vpc_id             = module.vpc.id
        security_group_ids = [module.network_security_group.id]

        private_dns = {
          enabled    = true
          preference = "VERIFIED_DOMAINS_AND_SPECIFIED_DOMAINS"
          domains    = ["*.db.example.com"]
        }
      }
    }

    other_services = {
      billing = "arn:aws:vpc-lattice:us-east-1:444455556666:service/svc-0123456789abcdef0"
    }

    other_resources = {
      archive = {
        id                  = "arn:aws:vpc-lattice:us-east-1:444455556666:resourceconfiguration/rcfg-0123456789abcdef0"
        private_dns_enabled = false
      }
    }
  }

  services = {
    prices = {
      auth_type            = "AWS_IAM"
      idle_timeout_seconds = 120

      access = {
        account_ids    = ["111122223333"]
        principal_arns = ["arn:aws:iam::444455556666:role/shop-prod-reports"]
      }

      custom_domain = {
        name            = "prices.example.com"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
        route53         = { zone_id = "Z0123456789ABCDEFGHIJ" }
      }

      target_groups = {
        containers = {
          type            = "IP"
          vpc_id          = module.vpc.id
          port            = 8443
          protocol        = "HTTPS"
          ip_address_type = "IPV4"

          health_check = {
            enabled             = true
            path                = "/health"
            port                = 8443
            protocol            = "HTTPS"
            protocol_version    = "HTTP1"
            success_codes       = "200-299"
            interval_seconds    = 15
            timeout_seconds     = 5
            healthy_threshold   = 3
            unhealthy_threshold = 2
          }
        }

        servers = {
          type             = "INSTANCE"
          vpc_id           = module.vpc.id
          port             = 50051
          protocol_version = "GRPC"
          targets          = { first = { id = "i-0123456789abcdef0" }, second = { id = "i-0123456789abcdef1", port = 50052 } }
        }

        function = {
          type                 = "LAMBDA"
          lambda_event_version = "V2"
          targets              = { live = { id = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-prices:live" } }
        }

        old-site = {
          type    = "ALB"
          vpc_id  = module.vpc.id
          targets = { alb = { id = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-prod-site/0123456789abcdef" } }
        }
      }

      listeners = {
        https = {
          protocol = "HTTPS"
          port     = 443
          forward  = { containers = 90, function = 10 }

          rules = {
            grpc = {
              priority = 10
              headers  = { content-type = { prefix = "application/grpc" } }
              forward  = { servers = 100 }
            }

            old-paths = {
              priority            = 20
              path_prefix         = "/old"
              path_case_sensitive = false
              method              = "GET"
              forward             = { old-site = 100 }
            }

            blocked = {
              priority       = 30
              path_exact     = "/internal"
              headers        = { x-client = { exact = "test", case_sensitive = true }, user-agent = { contains = "bot" } }
              fixed_response = 404
            }
          }
        }

        admin = {
          port           = 8443
          fixed_response = 404
          rules          = { stock = { priority = 1, path_prefix = "/stock", forward = { function = 100 } } }
        }
      }

      join_service_network   = true
      other_service_networks = { partner = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" }
    }
  }

  resource_gateways = {
    databases = {
      vpc_id                 = module.vpc.id
      subnet_ids             = module.vpc.subnet_ids["database"]
      security_group_ids     = [module.gateway_security_group.id]
      ip_address_type        = "IPV4"
      ipv4_addresses_per_eni = 16
      dns_resolution         = "PUBLIC"

      resources = {
        orders = { rds = { arn = "arn:aws:rds:us-east-1:111122223333:cluster:shop-prod-orders" } }

        cache = {
          dns                  = { domain_name = "shop-prod-cache.example.cache.amazonaws.com", ip_address_type = "IPV4" }
          port_ranges          = ["6379"]
          custom_domain        = { name = "cache.example.com", verification = "company" }
          private_dns_enabled  = true
          join_service_network = true
        }

        legacy = {
          ip                               = { address = "10.20.64.20" }
          port_ranges                      = ["1521", "8000-8010"]
          custom_domain                    = { name = "legacy.example.org", verification_id = "dv-0123456789abcdef0" }
          allow_shareable_service_networks = true
          join_service_network             = false

          other_service_networks = {
            partner = { id = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0", private_dns_enabled = false }
          }
        }

        kafka = {
          port_ranges = ["9098"]

          members = {
            b1 = { dns = { domain_name = "b-1.shop.example.kafka.us-east-1.amazonaws.com" } }
            b2 = { ip = { address = "10.20.65.30" }, port_ranges = ["9096", "9098"] }
          }
        }
      }
    }
  }

  domain_verifications = {
    company = {
      domain_name = "example.com"
      route53     = { zone_id = "Z0123456789ABCDEFGHIJ" }
    }
  }

  access_logs = {
    parts      = ["service_network", "services", "resource_gateways"]
    types      = ["SERVICE", "RESOURCE"]
    cloudwatch = { enabled = true, retention_in_days = 14 }
    s3         = { bucket_arn = "arn:aws:s3:::shop-prod-logs/lattice" }
    firehose   = { stream_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/shop-prod-logs" }
  }

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["prices_servers_target_tls_errors", "legacy_resource_active_flows"]

    thresholds = {
      server_errors                  = 20
      rate_limited                   = 1
      request_timeouts               = 10
      latency                        = 2000
      denied_requests                = 50
      prices_request_count           = 5000000
      target_connection_errors       = 20
      target_connection_timeouts     = 20
      target_tls_errors              = 20
      gateway_port_allocation_errors = 1
      gateway_bytes_processed        = 100000000000
      resource_packets_dropped       = 100
      resource_active_flows          = 500
      vpc_packets_dropped            = 100
      vpc_active_flows               = 500
      vpc_bytes_processed            = 100000000000
    }
  }
}

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "service-network"

  shares = {
    service-network = {
      resource_arns = [module.lattice.service_network_arn]
      share_with    = ["444455556666"]
    }
  }
}

module "reports_lattice" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-lattice?ref=<version>"
  providers = { aws = aws.reports }

  application = "reports"
  environment = "prod"
  name        = "lattice"

  services = {
    sales = {
      access                 = { organization_ids = ["o-exampleorgid"] }
      target_groups          = { function = { type = "LAMBDA", targets = { live = { id = "arn:aws:lambda:us-east-1:444455556666:function:reports-prod-sales:live" } } } }
      listeners              = { https = { forward = { function = 100 } } }
      other_service_networks = { shop = module.lattice.service_network_arn }
    }
  }

  depends_on = [module.ram]
}

module "reports_endpoint" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"
  providers = { aws = aws.reports }

  application = "reports"
  environment = "prod"
  name        = "shop"
  vpc_id      = "vpc-0123456789abcdef1"
  subnet_ids  = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"]

  endpoints = {
    shop = {
      type               = "ServiceNetwork"
      service_network    = { arn = module.lattice.service_network_arn }
      security_group_ids = { clients = "sg-0123456789abcdef1" }
    }
  }

  depends_on = [module.ram]
}
