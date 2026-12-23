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

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

provider "aws" {
  alias  = "orders"
  region = "eu-central-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "network"

  service_principals = {
    logs = {
      service            = "logs.eu-central-1.amazonaws.com"
      actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      encryption_context = { "aws:logs:arn" = "arn:aws:logs:eu-central-1:111122223333:log-group:/aws/transit-gateway/platform-prod-hub/flow-logs" }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "network-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-central-1:111122223333:alarm:*" }
}

module "hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/hub?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "hub"
  tags        = { Team = "network" }

  description                    = "Connects all networks in Frankfurt"
  amazon_side_asn                = 64520
  auto_accept_shared_attachments = false
  dns_support                    = true
  vpn_ecmp_support               = true
  security_group_referencing     = true
  encryption_support             = false
  cidr_blocks                    = ["10.255.0.0/24"]

  route_tables = ["prod", "shared", "offices"]

  attachments = {
    shared = {
      id           = module.shared_attachment.id
      route_table  = "shared"
      propagate_to = ["prod", "offices"]
    }

    orders = {
      id           = module.orders_attachment.id
      accept       = true
      route_table  = "prod"
      propagate_to = ["shared", "offices"]
    }

    berlin = {
      id           = "tgw-attach-0123456789abcdef0"
      type         = "vpn"
      route_table  = "offices"
      propagate_to = ["prod", "shared"]
    }

    staff = {
      id           = "tgw-attach-0123456789abcdef1"
      type         = "client-vpn"
      route_table  = "offices"
      propagate_to = ["shared"]
    }

    ireland = {
      id          = module.hub_ireland.accepted_attachment_ids["frankfurt"]
      type        = "peering"
      route_table = "shared"
    }
  }

  peerings = {
    ireland = {
      transit_gateway_id = module.hub_ireland.id
      region             = "eu-west-1"
      account_id         = "111122223333"
    }
  }

  routes = {
    shared-to-ireland = { route_table = "shared", cidr_block = "10.64.0.0/12", attachment = "ireland" }
    prod-to-ireland   = { route_table = "prod", cidr_block = "10.64.0.0/12", attachment = "ireland" }
    old-datacenter    = { route_table = "prod", cidr_block = "192.168.50.0/24", blackhole = true }
  }

  prefix_list_routes = {
    prod-to-partners = { route_table = "prod", prefix_list_id = "pl-0123456789abcdef0", attachment = "berlin" }
  }

  metering = {
    create                = true
    middlebox_attachments = ["shared"]

    rules = {
      from-offices = { number = 100, charge = "destination-attachment-owner", source_type = "vpn" }
      backups = {
        number                 = 200
        charge                 = "transit-gateway-owner"
        source_attachment      = "orders"
        source_cidr_block      = "10.1.0.0/16"
        source_ports           = "1024-65535"
        destination_attachment = "shared"
        destination_cidr_block = "10.0.0.0/16"
        destination_ports      = "443"
        protocol               = 6
      }
    }
  }

  flow_logs = {
    create                   = true
    retention_in_days        = 3
    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["packets_dropped_ttl_expired"]
    thresholds = {
      packets_dropped_no_route    = 1000
      packets_dropped_blackhole   = 1000
      packets_dropped_ttl_expired = 100
      bytes_in                    = 500000000000
    }
  }
}

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "network"

  shares = {
    hub = {
      resource_arns = [module.hub.arn]
      share_with    = ["444455556666"]
    }
  }
}

module "shared_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "shared"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.0.0.0/20", eu-central-1b = "10.0.16.0/20" }
    }
    hub = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.0.255.0/28", eu-central-1b = "10.0.255.16/28" }
    }
  }
}

module "shared_attachment" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"

  application                = "platform"
  environment                = "prod"
  name                       = "shared"
  transit_gateway_id         = module.hub.id
  vpc_id                     = module.shared_vpc.id
  subnet_ids                 = module.shared_vpc.subnet_ids_by_zone["hub"]
  security_group_referencing = true

  routes = {
    route_table_ids         = { for key, id in module.shared_vpc.route_table_ids : key => id if startswith(key, "app") }
    destination_cidr_blocks = ["10.0.0.0/8", "192.168.0.0/16"]
  }
}

module "orders_vpc" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.orders }

  application = "orders"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.1.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.1.0.0/20", eu-central-1b = "10.1.16.0/20" }
    }
    hub = {
      type        = "isolated"
      cidr_blocks = { eu-central-1a = "10.1.255.0/28", eu-central-1b = "10.1.255.16/28" }
    }
  }
}

module "orders_attachment" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/vpc-attachment?ref=<version>"
  providers = { aws = aws.orders }

  application                = "orders"
  environment                = "prod"
  name                       = "main"
  transit_gateway_id         = module.hub.id
  vpc_id                     = module.orders_vpc.id
  subnet_ids                 = module.orders_vpc.subnet_ids_by_zone["hub"]
  security_group_referencing = true

  routes = {
    route_table_ids         = { for key, id in module.orders_vpc.route_table_ids : key => id if startswith(key, "app") }
    destination_cidr_blocks = ["10.0.0.0/8", "192.168.0.0/16"]
  }

  depends_on = [module.ram]
}

module "hub_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/hub?ref=<version>"
  providers = { aws = aws.ireland }

  application     = "platform"
  environment     = "prod"
  name            = "hub"
  amazon_side_asn = 64521
  route_tables    = ["shared"]

  attachments = {
    frankfurt = {
      id          = module.hub.peering_attachment_ids["ireland"]
      type        = "peering"
      accept      = true
      route_table = "shared"
    }
  }

  routes = {
    frankfurt = { route_table = "shared", cidr_block = "10.0.0.0/12", attachment = "frankfurt" }
  }
}

output "id" {
  description = "ID of the transit gateway."
  value       = module.hub.id
}

output "route_table_ids" {
  description = "ID of each route table."
  value       = module.hub.route_table_ids
}

output "alarm_arns" {
  description = "ARN of each alarm."
  value       = module.hub.alarm_arns
}
