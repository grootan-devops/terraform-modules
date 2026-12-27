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
  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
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
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24" }
    }
  }
}

module "endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"
  vpc_id      = module.vpc.id
  subnet_ids  = module.vpc.subnet_ids["private"]

  security_group = {
    allowed_cidr_blocks = { vpc = "10.0.0.0/16" }
  }

  endpoints = {
    search = { service = "aoss-data" }
  }
}

module "shop_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "shop"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    search = { json = module.products.user_policy_json }
  }
}

module "knowledge_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "knowledge"
  trusted_services = ["bedrock.amazonaws.com"]

  inline_policies = {
    vectors = { json = module.vectors.user_policy_json }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "search"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
}

module "products" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/serverless?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "products"
  tags        = { Team = "search" }
  type        = "search"
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  capacity = {
    min_indexing = 0
    max_indexing = 4
    min_search   = 2
    max_search   = 16
  }

  network = {
    vpc_endpoint_ids = [module.endpoints.ids["search"]]
    dashboards       = true
  }

  reader_arns = { support = "saml/111122223333/company/group/support" }
  writer_arns = { shop = module.shop_role.arn }
  admin_arns  = { platform = "arn:aws:iam::111122223333:role/platform" }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["write_errors"]
    thresholds    = { search_slow = 500 }
  }
}

module "reviews" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/serverless?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "reviews"
  type           = "search"
  kms_key_arn    = module.kms.arn
  existing_group = { name = module.products.group_name }
  network        = { vpc_endpoint_ids = [module.endpoints.ids["search"]] }
  writer_arns    = { shop = module.shop_role.arn }
}

module "vectors" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/serverless?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "vectors"
  collection_name     = "shop-prod-knowledge"
  type                = "vector"
  vector_acceleration = "ALLOWED"
  kms_key_arn         = module.kms.arn
  network             = { bedrock = true }
  writer_arns         = { knowledge = module.knowledge_role.arn }
  terraform_role_arns = { pipeline = "arn:aws:iam::111122223333:role/deploy" }

  indexes = {
    handbook = {
      vectors     = { embedding = { dimensions = 1024 } }
      fields      = { team = "keyword" }
      for_bedrock = true
    }

    product-photos = {
      vectors = { photo = { dimensions = 512, distance = "cosinesimil", binary = false, compression = "8x" } }
      fields  = { sku = "keyword", price = "float", added = "date" }
    }
  }
}
