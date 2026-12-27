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

provider "aws" {
  alias  = "partner"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

provider "aws" {
  alias  = "partner_us_east_1"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "kms" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "dns"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/route53/shop-prod-*"] }]
    }
  }
}

module "signing_key" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "dnssec"
  key_spec    = "ECC_NIST_P256"
  key_usage   = "SIGN_VERIFY"

  service_principals = {
    dnssec = {
      service         = "dnssec-route53.amazonaws.com"
      actions         = ["kms:DescribeKey", "kms:GetPublicKey", "kms:Sign", "kms:CreateGrant"]
      source_accounts = ["111122223333"]
      source_arns     = ["arn:aws:route53:::hostedzone/*"]
    }
  }
}

module "alerts" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "dns-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "public_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application          = "shop"
  environment          = "prod"
  name                 = "public"
  domain_name          = "example.com"
  type                 = "public"
  comment              = "Public names of the shop"
  accelerated_recovery = true
  kms_key_arn          = module.kms.arn
  tags                 = { Team = "network" }

  delegation_set = { create = true }

  health_checks = {
    ireland = {
      endpoint = {
        domain_name       = "ireland.example.com"
        path              = "/health"
        search_string     = "ok"
        interval_seconds  = 30
        failure_threshold = 3
        regions           = ["eu-west-1", "us-east-1", "us-west-2"]
      }
    }
    database = { alarm = { name = "shop-prod-orders-aurora-cpu", region = "eu-west-1", when_no_data = "LastKnownStatus" } }
    shop     = { calculated = { health_checks = ["ireland", "database"], healthy_threshold = 2 } }
  }

  cidr_collections = {
    networks = { locations = { office = ["203.0.113.0/24", "2001:db8::/32"] } }
  }

  records = {
    website = {
      description = "Website on CloudFront"
      type        = "A"
      alias       = { name = "d111111abcdef8.cloudfront.net", zone_id = "Z2FDTNDATAQYW2" }
    }
    www = {
      description = "Old address of the website, still in printed flyers"
      name        = "www"
      type        = "CNAME"
      ttl         = 3600
      values      = ["example.com"]
    }
    mail = {
      description = "Mail goes to our mail provider"
      protected   = true
      type        = "MX"
      ttl         = 3600
      values      = ["10 mx1.example.net", "20 mx2.example.net"]
    }
    shop_ireland = {
      description  = "Shop in Ireland, main Region"
      name         = "shop"
      type         = "A"
      ttl          = 60
      values       = ["203.0.113.10"]
      routing      = { failover = "PRIMARY" }
      health_check = "shop"
    }
    shop_virginia = {
      description = "Shop in Virginia, takes over when Ireland is down"
      name        = "shop"
      type        = "A"
      ttl         = 60
      values      = ["203.0.113.20"]
      routing     = { failover = "SECONDARY" }
    }
    api_old = {
      description = "Old version of the API, gets 90 percent"
      name        = "api"
      type        = "A"
      ttl         = 60
      values      = ["203.0.113.30"]
      routing     = { weight = 90 }
    }
    api_new = {
      description = "New version of the API, gets 10 percent"
      name        = "api"
      type        = "A"
      ttl         = 60
      values      = ["203.0.113.31"]
      routing     = { weight = 10 }
    }
    images_ireland = {
      description = "Images for visitors near Ireland"
      name        = "images"
      type        = "A"
      values      = ["203.0.113.40"]
      routing     = { latency_region = "eu-west-1" }
    }
    images_virginia = {
      description = "Images for visitors near Virginia"
      name        = "images"
      type        = "A"
      values      = ["203.0.113.41"]
      routing     = { latency_region = "us-east-1" }
    }
    legal_germany = {
      description = "Legal pages for visitors from Germany"
      name        = "legal"
      type        = "CNAME"
      values      = ["legal-de.example.net"]
      routing     = { geolocation = { country = "DE" } }
    }
    legal_others = {
      description = "Legal pages for everybody else"
      name        = "legal"
      type        = "CNAME"
      values      = ["legal-en.example.net"]
      routing     = { geolocation = { country = "*" } }
    }
    files_berlin = {
      description = "File server in our data centre in Berlin"
      name        = "files"
      type        = "A"
      values      = ["203.0.113.50"]
      routing     = { geoproximity = { coordinates = { latitude = "52.52", longitude = "13.40" }, bias = 10 } }
    }
    files_ireland = {
      description = "File server in Ireland"
      name        = "files"
      type        = "A"
      values      = ["203.0.113.51"]
      routing     = { geoproximity = { aws_region = "eu-west-1" } }
    }
    vpn_office = {
      description = "Fast VPN gateway for the office network"
      name        = "vpn"
      type        = "A"
      values      = ["203.0.113.60"]
      routing     = { ip_based = { collection = "networks", location = "office" } }
    }
    vpn_others = {
      description = "VPN gateway for everybody else"
      name        = "vpn"
      type        = "A"
      values      = ["203.0.113.61"]
      routing     = { ip_based = { collection = "networks", location = "*" } }
    }
  }

  dnssec = {
    create           = true
    key_signing_keys = { first = { kms_key_arn = module.signing_key.arn } }
  }

  query_logs = {
    create            = true
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["database_unhealthy"]
    thresholds    = { dns_queries = 100000 }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.0.0/24", "eu-west-1b" = "10.0.1.0/24", "eu-west-1c" = "10.0.2.0/24" }
    }
  }
}

module "health_check_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "dns-health-checks"
  vpc_id      = module.vpc.id
  egress      = { apps = { cidr_ipv4 = "10.0.0.0/16", from_port = 443, to_port = 443, description = "Health checks of Route 53" } }
}

module "tools_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "tools"
  cidr_block  = "10.1.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.1.0.0/24", "eu-west-1b" = "10.1.1.0/24" }
    }
  }
}

module "partner_vpc" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.partner }

  application = "shop"
  environment = "prod"
  name        = "partner"
  cidr_block  = "10.2.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.2.0.0/24", "eu-west-1b" = "10.2.1.0/24" }
    }
  }
}

module "private_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application     = "shop"
  environment     = "prod"
  name            = "private"
  domain_name     = "shop.internal"
  type            = "private"
  main_vpc        = { id = module.vpc.id }
  vpcs            = { tools = { id = module.tools_vpc.id } }
  authorized_vpcs = { partner = { id = module.partner_vpc.id, region = "eu-west-1" } }

  health_check_sources = {
    main = { subnet_ids = module.vpc.subnet_ids["private"], security_group_ids = [module.health_check_security_group.id] }
  }

  health_checks = {
    tools = { endpoint = { ip_address = "10.0.0.20", domain_name = "tools.shop.internal", path = "/health", private = { source = "main" } } }
  }

  alarms = {
    create                = true
    sns_topic_arn         = module.alerts.arn
    private_sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:shop-prod-operations"
  }

  records = {
    tools_main = {
      description  = "Internal tools, first server"
      name         = "tools"
      type         = "A"
      ttl          = 60
      values       = ["10.0.0.20"]
      routing      = { failover = "PRIMARY" }
      health_check = "tools"
    }
    tools_spare = {
      description = "Internal tools, spare server"
      name        = "tools"
      type        = "A"
      ttl         = 60
      values      = ["10.0.1.20"]
      routing     = { failover = "SECONDARY" }
    }
    database = {
      description = "Address of the orders database"
      name        = "orders-db"
      type        = "CNAME"
      ttl         = 60
      values      = ["shop-prod-orders.cluster-abcdefghijkl.eu-west-1.rds.amazonaws.com"]
    }
  }
}

module "partner_private_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws.partner, aws.us_east_1 = aws.partner_us_east_1 }

  application   = "shop"
  environment   = "prod"
  name          = "partner"
  domain_name   = "shop.internal"
  type          = "private"
  existing_zone = { id = module.private_zone.id }
  vpcs          = { partner = { id = module.partner_vpc.id } }

  depends_on = [module.private_zone]
}

module "campaign_zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application       = "shop"
  environment       = "prod"
  name              = "campaign"
  domain_name       = "summer.example.net"
  type              = "public"
  force_destroy     = true
  exclusive_records = true
  encryption        = "aws_key"
  query_logs        = { create = true }

  records = {
    page = {
      description = "Page of the summer campaign"
      type        = "A"
      values      = ["203.0.113.70"]
    }
  }
}
