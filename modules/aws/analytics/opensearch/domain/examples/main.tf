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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/opensearch/shop-prod-search/*"] },
      ]
    }

    messages = {
      principals = { Service = ["cloudwatch.amazonaws.com", "events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:sns:topicArn", values = ["arn:aws:sns:eu-west-1:111122223333:shop-prod-search"] },
      ]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24", "eu-west-1c" = "10.0.12.0/24" }
    }
  }
}

module "security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"
  vpc_id      = module.vpc.id

  ingress = {
    https = { cidr_ipv4 = "10.0.0.0/16", from_port = 443, to_port = 443, description = "HTTPS from the VPC" }
  }
}

module "admin_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search-admin"

  trusted_principals = {
    platform = { arns = ["arn:aws:iam::111122223333:role/platform-engineer"] }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "catalog"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    search = { json = module.search.writer_policy_json }
  }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search-files"
  encryption  = "aws_key"
}

module "topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions = [
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:eu-west-1:111122223333:rule/shop-prod-search-opensearch-*"] },
      ]
    }
  }
}

module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/domain?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "search"
  tags           = { Team = "catalog" }
  domain_name    = "shop-prod-search"
  engine_version = "3.9"

  data_nodes        = { type = "or2.large.search", count = 3, disk_gib = 200, iops = 3000, mib_per_second = 250 }
  master_nodes      = { type = "m7g.large.search", count = 3 }
  coordinator_nodes = { type = "r7g.large.search", count = 3 }
  warm_nodes        = { type = "ultrawarm1.medium.search", count = 3, cold = true }
  standby           = true

  subnets            = module.vpc.subnet_ids_by_zone["private"]
  security_group_ids = [module.security_group.id]
  ip_type            = "ipv4"
  tls_policy         = "Policy-Min-TLS-1-2-PFS-2023-10"
  encryption         = "customer_key"
  kms_key_arn        = module.kms.arn

  custom_domain = {
    name            = "search.example.com"
    certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  admin_role_arn = module.admin_role.arn

  clients = {
    catalog = { principal_arns = [module.app_role.arn], access = "write" }
    partner = { principal_arns = ["arn:aws:iam::444455556666:role/search"], access = "read" }
  }

  saml = {
    entity_id       = "https://login.example.com/saml"
    metadata_xml    = "<EntityDescriptor entityID=\"https://login.example.com/saml\"></EntityDescriptor>"
    admin_group     = "search-admins"
    group_attribute = "groups"
    user_attribute  = "email"
    session_minutes = 480
  }

  jwt = {
    jwks_url    = "https://login.example.com/.well-known/jwks.json"
    user_claim  = "sub"
    roles_claim = "roles"
  }

  identity_center = {
    instance_arn    = "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    user_name_from  = "UserName"
    group_name_from = "GroupName"
  }

  ai = { natural_language = false, s3_vectors = true, gpu_vectors = false }

  maintenance = {
    start_hour       = 22
    start_minute     = 0
    software_updates = true
    auto_tune        = true
    save_capacity    = false
  }

  advanced_options = { "indices.query.bool.max_clause_count" = "2048" }

  packages = {
    synonyms = { bucket = module.files.name, key = "synonyms-1.txt", type = "dictionary" }
  }

  vpc_endpoints = {
    office = { subnet_ids = ["subnet-0fedcba9876543210"], security_group_ids = ["sg-0fedcba9876543210"] }
  }

  vpc_endpoint_accounts = ["444455556666"]

  connections = {
    logs = { domain_arn = "arn:aws:es:eu-west-1:444455556666:domain/shop-prod-logs", skip_when_down = true }
  }

  accept_connections = { reports = "a1b2c3d4-5678-90ab-cdef-111122223333" }

  logs = {
    create            = true
    types             = ["errors", "slow_searches", "slow_writes", "audit"]
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.topic.arn
    disabled      = ["cluster_yellow"]
    thresholds    = { cpu = 70 }
  }

  alerts = {
    team = { sns_topic_arn = module.topic.arn, events = ["cluster", "domain", "software", "warnings"], enabled = true }
  }
}

module "support_login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "support-login"
  sign_in       = { mfa = "required" }
  domain        = { prefix = "shop-prod-support" }
  clients       = { placeholder = {} }
  identity_pool = { clients = ["placeholder"] }
}

module "support_search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/domain?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "support"
  engine_version = "3.9"
  kms_key_arn    = module.kms.arn
  admin_role_arn = module.admin_role.arn
  public_access  = { zones = 2 }
  data_nodes     = { type = "m7g.medium.search" }

  cognito = {
    user_pool_id     = module.support_login.id
    identity_pool_id = module.support_login.identity_pool_id
  }

  clients = {
    support = { principal_arns = [module.support_login.role_arns["signed-in"]], access = "read" }
  }
}
