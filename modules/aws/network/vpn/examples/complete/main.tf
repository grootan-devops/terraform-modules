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
  account_id = "111122223333"
  region     = "eu-west-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:platform-prod-vpn-alerts"

  vpn_keys = {
    berlin = {
      arn        = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:platform-prod-vpn-keys-berlin-AbCdEf"
      version_id = "11111111-1111-4111-8111-000000000001"
    }
    chennai = {
      arn        = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:platform-prod-vpn-keys-chennai-AbCdEf"
      version_id = "11111111-1111-4111-8111-000000000002"
    }
    datacenter = {
      arn        = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:platform-prod-vpn-keys-datacenter-AbCdEf"
      version_id = "11111111-1111-4111-8111-000000000003"
    }
    lisbon = {
      arn        = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:platform-prod-vpn-keys-lisbon-AbCdEf"
      version_id = "11111111-1111-4111-8111-000000000004"
    }
    madrid = {
      arn        = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:platform-prod-vpn-keys-madrid-AbCdEf"
      version_id = "11111111-1111-4111-8111-000000000005"
    }
    paris = {
      arn        = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:platform-prod-vpn-keys-paris-AbCdEf"
      version_id = "11111111-1111-4111-8111-000000000006"
    }
    rome = {
      arn        = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:platform-prod-vpn-keys-rome-AbCdEf"
      version_id = "11111111-1111-4111-8111-000000000007"
    }
    warehouse = {
      arn        = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:platform-prod-vpn-keys-warehouse-AbCdEf"
      version_id = "11111111-1111-4111-8111-000000000008"
    }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "vpn"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/vpn/platform-prod-*"] },
      ]
    }
  }

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "vpn-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/hub?ref=<version>"

  application     = "platform"
  environment     = "prod"
  name            = "hub"
  amazon_side_asn = 64520
  cidr_blocks     = ["10.255.0.0/24"]
  route_tables    = ["offices"]

  attachments = {
    berlin      = { id = module.vpn_offices.attachment_ids["berlin"], type = "vpn", route_table = "offices", propagate_to = ["offices"] }
    berlin-ipv6 = { id = module.vpn_offices.attachment_ids["berlin-ipv6"], type = "vpn", route_table = "offices", propagate_to = ["offices"] }
    chennai     = { id = module.vpn_offices.attachment_ids["chennai"], type = "vpn", route_table = "offices", propagate_to = ["offices"] }
    datacenter  = { id = module.vpn_offices.attachment_ids["datacenter"], type = "vpn", route_table = "offices", propagate_to = ["offices"] }
    munich      = { id = module.vpn_offices.attachment_ids["munich"], type = "vpn", route_table = "offices", propagate_to = ["offices"] }
    warehouse   = { id = module.vpn_offices.attachment_ids["warehouse"], type = "vpn", route_table = "offices" }
    branches    = { id = module.vpn_branches.concentrator_attachment_id, type = "vpn-concentrator", route_table = "offices", propagate_to = ["offices"] }
  }

  routes = {
    warehouse = { route_table = "offices", cidr_block = "192.168.40.0/24", attachment = "warehouse" }
  }
}

module "vpn_offices" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpn?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "offices"
  tags        = { Team = "network" }

  target = {
    type               = "transit_gateway"
    transit_gateway_id = module.hub.id
  }

  connections = {
    berlin = {
      preshared_key_secret      = local.vpn_keys["berlin"]
      ip_address                = "198.51.100.10"
      bgp_asn                   = 4200000010
      bandwidth                 = "large"
      tunnel_inside_cidr_blocks = ["169.254.10.0/30", "169.254.10.4/30"]
      tags                      = { Office = "berlin" }

      tunnel_options = {
        encryption_algorithms = ["AES256-GCM-16"]
        integrity_algorithms  = ["SHA2-384", "SHA2-512"]
        dh_groups             = [20, 21]
        startup_action        = "start"
        dpd_timeout_action    = "restart"
        dpd_timeout_seconds   = 40
        replay_window_size    = 2048
        maintenance_control   = true
      }
    }

    berlin-ipv6 = {
      preshared_key_secret           = local.vpn_keys["berlin"]
      ip_address                     = "198.51.100.10"
      bgp_asn                        = 4200000010
      ip_version                     = "ipv6"
      office_cidr_block              = "2001:db8:10::/48"
      aws_cidr_block                 = "2001:db8:20::/48"
      tunnel_inside_ipv6_cidr_blocks = ["fd12:3456:789a::/126", "fd12:3456:789a::4/126"]
    }

    chennai = {
      preshared_key_secret = local.vpn_keys["chennai"]
      ip_address           = "203.0.113.20"
      bgp_asn              = 65020
      acceleration         = true
    }

    munich = {
      bgp_asn         = 65025
      certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    }

    datacenter = {
      preshared_key_secret = local.vpn_keys["datacenter"]
      ip_address           = "10.250.0.10"
      bgp_asn              = 65030
      direct_connect       = { attachment_id = "tgw-attach-0123456789abcdef0" }
    }

    warehouse = {
      preshared_key_secret = local.vpn_keys["warehouse"]
      ip_address           = "203.0.113.40"
      routing              = "static"
      office_cidr_block    = "192.168.40.0/24"
      aws_cidr_block       = "10.0.0.0/8"

      tunnel_options = {
        ike_versions            = ["ikev1"]
        encryption_algorithms   = ["AES128"]
        integrity_algorithms    = ["SHA1"]
        dh_groups               = [2]
        phase1_lifetime_seconds = 14400
        phase2_lifetime_seconds = 1800
        rekey_margin_seconds    = 300
      }
    }
  }

  tunnel_logs = { create = true, types = ["tunnel", "bgp"], retention_in_days = 7 }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["warehouse_tunnel_down"]
    thresholds    = { berlin_bytes_in = 50000000000, berlin_bytes_out = 50000000000 }
  }

  alerts = {
    replaced = { sns_topic_arn = module.alerts.arn, events = ["tunnel_replaced"] }
    updates  = { sns_topic_arn = module.alerts.arn, events = ["update_available"], enabled = true }
  }
}

module "vpn_branches" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpn?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "branches"

  target = {
    type               = "vpn_concentrator"
    transit_gateway_id = module.hub.id
  }

  connections = {
    paris = {
      ip_address           = "203.0.113.51"
      bgp_asn              = 65051
      preshared_key_secret = local.vpn_keys["paris"]
    }

    rome = {
      ip_address           = "203.0.113.52"
      bgp_asn              = 65052
      preshared_key_secret = local.vpn_keys["rome"]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    thresholds    = { paris_bandwidth = 80000000, rome_bandwidth = 80000000 }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.20.0.0/16"
  encryption  = "aws_key"

  subnets = {
    app  = { type = "private", cidr_blocks = { eu-west-1a = "10.20.0.0/24", eu-west-1b = "10.20.1.0/24" } }
    data = { type = "isolated", cidr_blocks = { eu-west-1a = "10.20.2.0/24", eu-west-1b = "10.20.3.0/24" } }
  }
}

module "vpn_shop" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpn?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "offices"

  target = {
    type            = "virtual_private_gateway"
    vpc_id          = module.vpc.id
    amazon_side_asn = 64521
  }

  connections = {
    berlin = {
      ip_address           = "198.51.100.10"
      bgp_asn              = 65010
      preshared_key_secret = local.vpn_keys["berlin"]
    }

    madrid = {
      ip_address           = "198.51.100.60"
      routing              = "static"
      static_routes        = ["192.168.60.0/24"]
      preshared_key_secret = local.vpn_keys["madrid"]
    }
  }

  routes      = { route_table_ids = module.vpc.route_table_ids }
  tunnel_logs = { create = true }
  encryption  = "aws_key"
}

module "vpn_shop_fixed_routes" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpn?ref=<version>"

  application = "shop"
  environment = "staging"
  name        = "offices"
  target      = { type = "virtual_private_gateway", vpc_id = "vpc-0123456789abcdef0" }

  connections = {
    berlin = {
      ip_address = "198.51.100.10"
      bgp_asn    = 65010

      preshared_key_secret = {
        arn         = "arn:aws:secretsmanager:eu-west-1:444455556666:secret:offices-AbCdEf"
        tunnel1_key = "berlin_1"
        tunnel2_key = "berlin_2"
      }
    }
  }

  routes = {
    route_table_ids         = { app = "rtb-0123456789abcdef0" }
    destination_cidr_blocks = ["192.168.0.0/16"]
  }
}

module "vpn_cloud_wan" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpn?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "wan"
  target      = { type = "cloud_wan", core_network_id = "core-network-0123456789abcdef0" }

  connections = {
    lisbon = {
      ip_address           = "203.0.113.70"
      bgp_asn              = 65070
      tags                 = { segment = "offices" }
      preshared_key_secret = local.vpn_keys["lisbon"]
    }
  }
}
