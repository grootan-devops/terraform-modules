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

data "aws_caller_identity" "current" {}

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
      cidr_blocks = { "us-east-1a" = "10.0.10.0/24", "us-east-1b" = "10.0.11.0/24" }
    }
    inspection = {
      type        = "isolated"
      cidr_blocks = { "us-east-1a" = "10.0.20.0/28" }
    }
    admin = {
      type        = "private"
      cidr_blocks = { "us-east-1a" = "10.0.30.0/28" }
    }
  }

  gateway_endpoints = {
    s3 = { enabled = true }
  }
}

module "app_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "app"
  vpc_id      = module.vpc.id

  egress = {
    vpc = { cidr_ipv4 = "10.0.0.0/16", from_port = 443 }
  }
}

module "database_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders-db-endpoint"
  vpc_id      = module.vpc.id

  ingress = {
    app = { security_group_id = module.app_security_group.id, from_port = 5432 }
  }
}

module "topic_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "network-events"

  service_principals = {
    vpce = {
      service         = "vpce.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
  }
}

module "topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "network-events"
  kms_key_arn = module.topic_key.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:us-east-1:${data.aws_caller_identity.current.account_id}:alarm:*"
  }

  policy_statements = {
    AllowPrivateLink = {
      actions            = ["SNS:Publish"]
      service_principals = ["vpce.amazonaws.com"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [data.aws_caller_identity.current.account_id] },
      ]
    }
  }
}

data "aws_iam_policy_document" "secrets" {
  statement {
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
    resources = ["arn:aws:secretsmanager:us-east-1:${data.aws_caller_identity.current.account_id}:secret:shop/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalOrgID"
      values   = ["o-exampleorgid"]
    }
  }
}

module "endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "network"

  tags = {
    Team = "platform"
  }

  vpc_id           = module.vpc.id
  subnet_ids       = module.vpc.subnet_ids["private"]
  organization_ids = ["o-exampleorgid"]

  security_group = {
    allowed_cidr_blocks        = { vpc = module.vpc.cidr_block }
    allowed_ipv6_cidr_blocks   = { lab = "2001:db8:1234:1a00::/56" }
    allowed_security_group_ids = { app = module.app_security_group.id }
    allowed_prefix_list_ids    = { offices = "pl-0123456789abcdef0" }
  }

  opensearch_endpoints = {
    company-search = { arn = "arn:aws:es:us-east-1:444455556666:domain/company-prod-search" }
  }

  redshift_endpoints = {
    company-reports = {
      account_id         = "444455556666"
      cluster_name       = "company-prod-reports"
      security_group_ids = { reports = module.app_security_group.id }
    }
  }

  endpoints = {
    ssm         = { service = "ssm" }
    ssmmessages = { service = "ssmmessages" }
    ecr_api     = { service = "ecr.api" }
    ecr_dkr     = { service = "ecr.dkr" }
    logs        = { service = "logs" }
    sts         = { service = "sts" }

    secrets = {
      service            = "secretsmanager"
      policy             = data.aws_iam_policy_document.secrets.json
      ip_address_type    = "ipv4"
      dns_record_ip_type = "ipv4"
      fixed_ips = {
        a = { subnet_id = module.vpc.subnet_ids_by_zone["private"]["us-east-1a"], ipv4 = "10.0.10.10" }
        b = { subnet_id = module.vpc.subnet_ids_by_zone["private"]["us-east-1b"], ipv4 = "10.0.11.10" }
      }
    }

    s3 = {
      service     = "s3"
      private_dns = { inbound_only = true }
    }

    iam = {
      service_name   = "com.amazonaws.iam"
      service_region = "us-east-1"
    }

    kms_frankfurt = {
      service        = "kms"
      service_region = "eu-central-1"
    }

    partner = {
      service_name   = "com.amazonaws.vpce.us-east-1.vpce-svc-0123456789abcdef0"
      default_policy = false
      private_dns    = { enabled = false }
      auto_accept    = false
    }

    inspection = {
      type         = "GatewayLoadBalancer"
      service_name = "com.amazonaws.vpce.us-east-1.vpce-svc-0fedcba9876543210"
      subnet_ids   = module.vpc.subnet_ids["inspection"]
    }

    orders_db = {
      type                   = "Resource"
      resource_configuration = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:resourceconfiguration/rcfg-0123456789abcdef0" }
      security_group_ids     = { database = module.database_security_group.id }
    }

    shared = {
      type            = "ServiceNetwork"
      service_network = { arn = "arn:aws:vpc-lattice:us-east-1:444455556666:servicenetwork/sn-0123456789abcdef0" }
      private_dns = {
        enabled    = true
        preference = "VERIFIED_DOMAINS_AND_SPECIFIED_DOMAINS"
        domains    = ["*.internal.example.com"]
      }
    }
  }

  instance_connect = {
    subnet_id                 = module.vpc.subnet_ids["admin"][0]
    target_cidr_blocks        = { vpc = module.vpc.cidr_block }
    target_security_group_ids = { app = module.app_security_group.id }
    ports                     = [22, 3389]
    preserve_client_ip        = false
    ip_address_type           = "ipv4"
  }

  notifications = {
    sns_topic_arn = module.topic.arn
    events        = ["Accept", "Reject", "Delete"]
  }

  alarms = {
    create        = true
    sns_topic_arn = module.topic.arn
    disabled      = ["inspection_packets_dropped"]
    thresholds = {
      ssm_rst_packets_received = 100
      s3_packets_dropped       = 10
    }
  }
}

output "endpoint_ids" {
  description = "Endpoint ID by key."
  value       = module.endpoints.ids
}

output "dns_entries" {
  description = "DNS names of the endpoints by key."
  value       = module.endpoints.dns_entries
}

output "instance_connect_security_group_id" {
  description = "Group to allow in the security group of the instances."
  value       = module.endpoints.instance_connect_security_group_id
}
