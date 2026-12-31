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

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web"
  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.0.0.0/16"
  ipv6        = { enabled = true }
  encryption  = "aws_key"

  subnets = {
    public = {
      type                = "public"
      cidr_blocks         = { "eu-west-1a" = "10.0.0.0/24", "eu-west-1b" = "10.0.1.0/24" }
      ipv6_subnet_numbers = { "eu-west-1a" = 0, "eu-west-1b" = 1 }
    }
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24" }
    }
  }
}

#trivy:ignore:AWS-0104
module "web_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web"
  vpc_id      = module.vpc.id

  ingress = {
    https = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "Visitors" }
    http  = { cidr_ipv4 = "0.0.0.0/0", from_port = 80, to_port = 80, description = "Visitors, sent to HTTPS" }

    https-ipv6 = { cidr_ipv6 = "::/0", from_port = 443, to_port = 443, description = "Visitors with IPv6" }
    http-ipv6  = { cidr_ipv6 = "::/0", from_port = 80, to_port = 80, description = "Visitors with IPv6, sent to HTTPS" }
  }

  egress = {
    app   = { cidr_ipv4 = "10.0.10.0/23", from_port = 8080, to_port = 8080, description = "The app" }
    login = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "Cognito, for login" }
  }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "database"
  vpc_id      = module.vpc.id
  ingress     = { database = { cidr_ipv4 = "10.0.0.0/8", from_port = 5432, to_port = 5432 } }
  egress      = { database = { cidr_ipv4 = "10.0.10.0/23", from_port = 5432, to_port = 5432 } }
}

module "zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "public"
  domain_name = "example.com"
  type        = "public"

  records = {
    shop = {
      description = "Shop, behind the load balancer"
      name        = "shop"
      type        = "A"
      alias       = { name = module.load_balancer.dns_name, zone_id = module.load_balancer.zone_id }
    }
    shop_ipv6 = {
      description = "The same for visitors with IPv6"
      name        = "shop"
      type        = "AAAA"
      alias       = { name = module.load_balancer.dns_name, zone_id = module.load_balancer.zone_id }
    }
  }
}

module "certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "shop"
  domain_name = "shop.example.com"
  zone_id     = module.zone.id
}

module "staff" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "staff"
  encryption  = "aws_key"
  domain      = { prefix = "shop-prod-staff" }

  clients = {
    admin = {
      secret        = true
      callback_urls = ["https://shop.example.com/oauth2/idpresponse"]
    }
  }
}

module "load_balancer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "web"
  type                = "application"
  public              = true
  subnet_ids          = module.vpc.subnet_ids["public"]
  security_group_ids  = [module.web_security_group.id]
  vpc_id              = module.vpc.id
  certificate_arn     = module.certificate.arn
  deletion_protection = true
  zonal_shift         = true
  redirect_http       = true
  ip_type             = "dualstack"

  reserved_capacity_units        = 100
  global_accelerator_account_ids = ["444455556666"]

  tags = { Team = "web" }

  application_options = {
    idle_timeout_seconds = 120
    desync_mode          = "strictest"
  }

  logs = { access = { bucket = "shop-prod-load-balancer-logs", prefix = "web" } }

  trust_stores = {
    partners = {
      bucket      = "shop-prod-certificates"
      key         = "partners.pem"
      revocations = { current = { bucket = "shop-prod-certificates", key = "partners.crl" } }
    }
  }

  target_groups = {
    web = {
      port             = 8080
      health_path      = "/health"
      draining_seconds = 60
      sticky           = { seconds = 3600 }
      minimum_healthy  = { dns_percent = 50 }
    }
    new = {
      port               = 8080
      health_path        = "/health"
      algorithm          = "weighted_random"
      anomaly_mitigation = true
    }
    orders_a = { port = 8080, health_path = "/health" }
    orders_b = { port = 8080, health_path = "/health" }
    reports = {
      target_type = "lambda"
      targets     = { live = { id = "arn:aws:lambda:eu-west-1:111122223333:function:shop-prod-reports:live" } }
    }
  }

  listeners = {
    https = {
      port             = 443
      forward_weights  = { web = 90, new = 10 }
      sticky_seconds   = 300
      response_headers = { strict_transport_security = "max-age=31536000; includeSubDomains" }

      rules = {
        admin = {
          priority   = 10
          paths      = ["/admin*"]
          forward_to = "web"
          login = {
            user_pool_arn = module.staff.arn
            client_id     = module.staff.client_ids["admin"]
            domain        = module.staff.sign_in_domain
          }
        }
        api = {
          priority     = 20
          paths        = ["/api/*"]
          forward_to   = "web"
          rewrite_path = { pattern = "^/api/(.*)", replacement = "/$1" }
          jwt          = { issuer = "https://login.example.com", jwks_url = "https://login.example.com/keys", claims = { aud = { values = ["shop"] } } }
        }
        reports = { priority = 30, paths = ["/reports/*"], methods = ["GET"], forward_to = "reports" }
        old     = { priority = 40, hosts = ["old.example.com"], redirect = { host = "shop.example.com" } }
        closed  = { priority = 50, path_patterns = ["^/internal"], response = { status = 404, body = "Not found" } }
        orders = {
          priority        = 60
          hosts           = ["orders.example.com"]
          forward_weights = { orders_a = 100, orders_b = 0 }
          ecs_release     = true
        }
      }
    }
    partners = {
      port                = 8443
      forward_to          = "web"
      client_certificates = { trust_store = "partners" }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["rejected_connections"]
    thresholds    = { target_errors = 5, web_slow_responses = 2 }
  }
}

module "blog_target_groups" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application          = "blog"
  environment          = "prod"
  name                 = "web"
  type                 = "application"
  create_load_balancer = false
  vpc_id               = module.vpc.id
  target_groups        = { web = { port = 8080, health_path = "/health" } }
}

module "database_load_balancer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "database"
  type               = "network"
  subnet_ids         = module.vpc.subnet_ids["private"]
  security_group_ids = [module.database_security_group.id]
  vpc_id             = module.vpc.id
  cross_zone         = true
  fixed_addresses    = [{ private_ip = "10.0.10.10" }, { private_ip = "10.0.11.10" }]
  network_options    = { check_private_link_traffic = true }

  target_groups = {
    database = { port = 5432, targets = { one = { id = "10.0.10.20" }, two = { id = "10.0.11.20" } } }
  }

  listeners = {
    database = { port = 5432, forward_to = "database", tcp_idle_seconds = 3600 }
  }
}

module "firewall_load_balancer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "firewall"
  type        = "gateway"
  subnet_ids  = module.vpc.subnet_ids["private"]
  vpc_id      = module.vpc.id

  target_groups = { appliances = { rebalance_flows = true } }
  listeners     = { all = { forward_to = "appliances" } }
}

module "firewall_service" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint-service?ref=<version>"

  application                = "shop"
  environment                = "prod"
  name                       = "firewall"
  gateway_load_balancer_arns = { firewall = module.firewall_load_balancer.arn }
  allowed_principals         = { own = "arn:aws:iam::111122223333:root" }
}
