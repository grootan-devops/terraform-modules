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

locals {
  app_ranges = { us-east-1a = "10.20.16.0/20", us-east-1b = "10.20.32.0/20", us-east-1c = "10.20.48.0/20" }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "network"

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

module "network_alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "network-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  tags        = { Team = "network" }

  cidr_block            = "10.20.0.0/16"
  secondary_cidr_blocks = ["100.64.0.0/16"]
  ipam                  = { pool_id = "ipam-pool-0123456789abcdef0", secondary_pool_id = "ipam-pool-0123456789abcdef1" }
  ipv6                  = { enabled = true }

  subnets = {
    public = {
      type                = "public"
      cidr_blocks         = { us-east-1a = "10.20.0.0/24", us-east-1b = "10.20.1.0/24", us-east-1c = "10.20.2.0/24" }
      ipv6_subnet_numbers = { us-east-1a = 0, us-east-1b = 1, us-east-1c = 2 }
      tags                = { "kubernetes.io/role/elb" = "1" }
    }

    app = {
      type                 = "private"
      cidr_blocks          = local.app_ranges
      ipv6_subnet_numbers  = { us-east-1a = 16, us-east-1b = 17, us-east-1c = 18 }
      assign_ipv6          = true
      resource_name_dns    = true
      route_table_per_zone = true
      tags                 = { "kubernetes.io/role/internal-elb" = "1" }
    }

    pods = {
      type                = "private"
      cidr_blocks         = { us-east-1a = "100.64.0.0/18", us-east-1b = "100.64.64.0/18", us-east-1c = "100.64.128.0/18" }
      ipv6_subnet_numbers = { us-east-1a = 32, us-east-1b = 33, us-east-1c = 34 }

      cidr_reservations = {
        prefixes-a = { zone = "us-east-1a", cidr_block = "100.64.32.0/19", description = "Prefixes for pods" }
        prefixes-b = { zone = "us-east-1b", cidr_block = "100.64.96.0/19", description = "Prefixes for pods" }
        prefixes-c = { zone = "us-east-1c", cidr_block = "100.64.160.0/19", description = "Prefixes for pods" }
      }
    }

    database = {
      type                = "isolated"
      cidr_blocks         = { us-east-1a = "10.20.64.0/24", us-east-1b = "10.20.65.0/24", us-east-1c = "10.20.66.0/24" }
      ipv6_subnet_numbers = { us-east-1a = 48, us-east-1b = 49, us-east-1c = 50 }
    }
  }

  nat = {
    mode                 = "regional"
    elastic_ips_per_zone = 2
  }

  network_acls = {
    database = {
      ingress = {
        for index, zone in keys(local.app_ranges) : "postgres-from-app-${zone}" => { rule_number = 100 + index, from_port = 5432, cidr_block = local.app_ranges[zone] }
      }

      egress = {
        for index, zone in keys(local.app_ranges) : "answers-to-app-${zone}" => { rule_number = 100 + index, from_port = 1024, to_port = 65535, cidr_block = local.app_ranges[zone] }
      }
    }
  }

  gateway_endpoints = {
    s3 = {
      enabled         = true
      ip_address_type = "dualstack"

      policy = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Sid       = "OwnAccountOnly"
            Effect    = "Allow"
            Principal = "*"
            Action    = "s3:*"
            Resource  = "*"
            Condition = { ArnLike = { "aws:PrincipalArn" = "arn:aws:iam::111122223333:role/*" } }
          },
          {
            Sid       = "ContainerImageLayers"
            Effect    = "Allow"
            Principal = "*"
            Action    = "s3:GetObject"
            Resource  = "arn:aws:s3:::prod-us-east-1-starport-layer-bucket/*"
          },
        ]
      })
    }

    s3express = { enabled = true }
    dynamodb  = { enabled = true }
  }

  flow_logs = {
    traffic_type                 = "ALL"
    max_aggregation_interval     = 60
    include_regional_nat_gateway = true

    log_format = join(" ", [
      "$${version}", "$${account-id}", "$${interface-id}", "$${srcaddr}", "$${dstaddr}", "$${srcport}", "$${dstport}",
      "$${protocol}", "$${packets}", "$${bytes}", "$${start}", "$${end}", "$${action}", "$${log-status}",
      "$${flow-direction}", "$${traffic-path}", "$${encryption-status}",
    ])

    cloudwatch = {
      retention_in_days        = 3
      managed_policy_arns      = ["arn:aws:iam::111122223333:policy/audit"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    }

    s3 = {
      bucket_arn                 = "arn:aws:s3:::central-network-logs/shop/"
      file_format                = "parquet"
      hive_compatible_partitions = true
      per_hour_partition         = true
    }

    firehose = {
      stream_arn = "arn:aws:firehose:us-east-1:444455556666:deliverystream/network-logs"

      cross_account = {
        role_arn                 = "arn:aws:iam::444455556666:role/AWSLogDeliveryFirehoseCrossAccountRole"
        permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
      }
    }
  }

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  dhcp_options = {
    domain_name                       = "corp.example.com"
    domain_name_servers               = ["AmazonProvidedDNS"]
    ntp_servers                       = ["169.254.169.123"]
    ipv6_address_preferred_lease_time = 3600
  }

  encryption_control            = { mode = "monitor" }
  block_public_access_exclusion = { mode = "allow-bidirectional" }

  alarms = {
    create        = true
    sns_topic_arn = module.network_alerts.arn
    disabled      = ["peered_address_usage"]

    thresholds = {
      nat_packet_drops = 0.05
      nat_connections  = 80000
      nat_bytes_out    = 107374182400
      flow_log_bytes   = 5368709120
    }
  }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "database"
  vpc_id      = module.vpc.id

  ingress = {
    for zone, range in local.app_ranges : "postgres-from-app-${zone}" => { from_port = 5432, cidr_ipv4 = range }
  }
}

output "addresses_for_partners" {
  description = "Public addresses that partners must allow."
  value       = module.vpc.nat_public_ips
}
