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
  alias  = "management"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::123456789012:role/terraform"
  }
}

provider "aws" {
  alias  = "workload"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

provider "aws" {
  alias  = "partner"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::999988887777:role/terraform"
  }
}

locals {
  network_account   = "111122223333"
  workload_account  = "444455556666"
  operating_regions = ["us-east-1", "eu-west-1"]
}

module "ipam_admin" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/ipam?ref=<version>"
  providers = { aws = aws.management }

  application = "platform"
  environment = "prod"
  name        = "ipam"

  enabled                    = false
  delegated_admin_account_id = local.network_account
}

module "ram_organization" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.management }

  application = "platform"
  environment = "prod"
  name        = "shares"

  enable_organization_sharing = true
}

module "ipam_partner" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/ipam?ref=<version>"
  providers = { aws = aws.partner }

  application = "partner"
  environment = "prod"
  name        = "ipam"

  enabled           = false
  description       = "Seen by the IPAM of the platform team"
  operating_regions = local.operating_regions

  resource_discovery = {
    excluded_organizational_units = ["o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/*"]
  }
}

module "ram_partner" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.partner }

  application = "partner"
  environment = "prod"
  name        = "ipam"

  shares = {
    discovery = {
      resource_arns              = [module.ipam_partner.resource_discovery_arn]
      share_with                 = [local.network_account]
      allow_outside_organization = true
    }
  }
}

module "ram_accept" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ipam-accept"

  accept_shares = { partner = module.ram_partner.share_arns["discovery"] }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ipam-alerts"

  service_principals = {
    cloudwatch = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.network_account]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ipam-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "ipam" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/ipam?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ipam"
  tags        = { Team = "network" }

  enabled                = true
  tier                   = "advanced"
  description            = "Address plan of the organization"
  operating_regions      = local.operating_regions
  metered_account        = "ipam-owner"
  allow_private_ipv6_gua = false

  scopes = {
    lab = { description = "Test networks that are never connected" }
  }

  pools = {
    private = {
      cidrs       = ["10.0.0.0/8"]
      description = "All private addresses"
    }

    us-east-1 = {
      parent = "private"
      locale = "us-east-1"
      cidrs  = ["10.0.0.0/12"]
    }

    eu-west-1 = {
      parent = "private"
      locale = "eu-west-1"
      cidrs  = ["10.16.0.0/12"]
    }

    prod-eu-west-1 = {
      parent = "eu-west-1"
      cidrs  = ["10.16.0.0/14"]

      allocation_rules = {
        min_netmask_length     = 16
        default_netmask_length = 20
        max_netmask_length     = 24
        required_tags          = { Environment = "prod" }
        auto_import            = false
      }
    }

    dev-eu-west-1 = {
      parent           = "eu-west-1"
      cidrs            = ["10.20.0.0/14"]
      allocation_rules = { auto_import = true }
    }

    lab = {
      scope = "lab"
      cidrs = ["10.0.0.0/8"]
    }

    private-ipv6 = {
      address_family = "ipv6"
      locale         = "eu-west-1"
      cidrs          = ["fd80:1234::/48"]
    }

    aws-ipv6 = {
      scope                 = "public"
      address_family        = "ipv6"
      locale                = "eu-west-1"
      amazon_netmask_length = 52
    }

    own-ipv6 = {
      scope                 = "public"
      address_family        = "ipv6"
      publicly_advertisable = true
    }
  }

  reservations = {
    data-centre = {
      pool        = "private"
      cidr        = "10.200.0.0/16"
      description = "Data centre in Frankfurt"
    }

    offices = {
      pool = "private"
      cidr = "10.201.0.0/20"
    }
  }

  resource_discovery_ids = { partner = module.ipam_partner.resource_discovery_id }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["lab_overlaps", "lab_noncompliant"]

    thresholds = {
      private_overlaps         = 1
      prod-eu-west-1_space_low = 20
      unused_public_ips        = 5
    }
  }

  depends_on = [module.ipam_admin, module.ram_accept]
}

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ipam"

  shares = {
    pools = {
      resource_arns = [module.ipam.pool_arns["prod-eu-west-1"]]
      share_with    = [local.workload_account]
    }
  }

  depends_on = [module.ram_organization]
}

module "vpc" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "main"
  encryption  = "aws_key"

  cidr_block = "10.16.0.0/20"
  ipam       = { pool_id = module.ipam.pool_ids["prod-eu-west-1"] }

  subnets = {
    app = {
      type        = "isolated"
      cidr_blocks = { eu-west-1a = "10.16.0.0/22", eu-west-1b = "10.16.4.0/22" }
    }
  }

  depends_on = [module.ram]
}
