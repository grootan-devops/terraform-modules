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
  alias  = "us_east_1"
  region = "us-east-1"
}

data "aws_caller_identity" "current" {}

module "provider_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "provider"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "us-east-1a" = "10.0.10.0/24", "us-east-1b" = "10.0.11.0/24" }
    }
  }
}

module "consumer_vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "consumer"
  cidr_block  = "10.1.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "us-east-1a" = "10.1.10.0/24", "us-east-1b" = "10.1.11.0/24" }
    }
  }
}

module "nlb_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "api-nlb"
  vpc_id      = module.provider_vpc.id

  egress = {
    targets = { cidr_ipv4 = module.provider_vpc.cidr_block, from_port = 8443, to_port = 8443, description = "The app" }
  }
}

module "nlb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application        = "orders"
  environment        = "prod"
  name               = "api"
  type               = "network"
  subnet_ids         = module.provider_vpc.subnet_ids["private"]
  security_group_ids = [module.nlb_security_group.id]
  vpc_id             = module.provider_vpc.id
  network_options    = { check_private_link_traffic = false }

  target_groups = { app = { port = 8443 } }
  listeners     = { api = { port = 443, forward_to = "app" } }
}

module "topic_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "endpoint-events"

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

  application = "orders"
  environment = "prod"
  name        = "endpoint-events"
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

module "endpoint_service" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint-service?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "api"

  tags = {
    Team = "orders"
  }

  network_load_balancer_arns = { main = module.nlb.arn }

  allowed_principals = {
    own   = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
    spoke = "arn:aws:iam::444455556666:root"
  }

  allow_all_principals = false
  acceptance_required  = true
  accept_connections   = { shop = module.consumer_endpoints.ids["orders"] }

  private_dns = {
    name                  = "orders.example.com"
    verify                = false
    wait_for_verification = false
  }

  supported_regions          = ["eu-central-1"]
  supported_ip_address_types = ["ipv4"]

  notifications = {
    sns_topic_arn = module.topic.arn
    events        = ["Connect", "Accept", "Reject", "Delete"]
  }

  alarms = {
    create        = true
    sns_topic_arn = module.topic.arn
    disabled      = []
    thresholds = {
      rst_packets_sent = 100
      endpoints_count  = 1
    }
  }
}

module "dns" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = "shop"
  environment   = "prod"
  name          = "orders"
  type          = "public"
  domain_name   = "example.com"
  existing_zone = { id = "Z0123456789ABCDEFGHIJ" }

  records = {
    proof = {
      description = "Shows AWS that orders.example.com is ours"
      name        = "${module.endpoint_service.private_dns_name_configuration.name}.orders"
      type        = module.endpoint_service.private_dns_name_configuration.type
      ttl         = 1800
      values      = [module.endpoint_service.private_dns_name_configuration.value]
    }
  }
}

module "consumer_endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"

  vpc_id     = module.consumer_vpc.id
  subnet_ids = module.consumer_vpc.subnet_ids["private"]

  security_group = {
    allowed_cidr_blocks = { vpc = module.consumer_vpc.cidr_block }
  }

  endpoints = {
    orders = {
      service_name = module.endpoint_service.service_name
      private_dns  = { enabled = false }
    }
  }
}

output "service_name" {
  description = "Name that consumers give in their endpoint."
  value       = module.endpoint_service.service_name
}

output "consumer_dns_entries" {
  description = "DNS names of the endpoint of the consumer."
  value       = module.consumer_endpoints.dns_entries["orders"]
}

module "firewall_service" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint-service?ref=<version>"

  application = "network"
  environment = "prod"
  name        = "firewall"

  gateway_load_balancer_arns = { main = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/gwy/network-prod-firewall/0123456789abcdef" }
  allowed_principals         = { spoke = "arn:aws:iam::444455556666:root" }
}
