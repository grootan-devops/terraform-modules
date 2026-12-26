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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "knowledge"

  key_policy_statements = {
    s3vectors-indexing = {
      principals = { Service = ["indexing.s3vectors.amazonaws.com"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3vectors:us-east-1:111122223333:bucket/*"] },
        { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        { test = "ForAnyValue:StringEquals", variable = "kms:EncryptionContextKeys", values = ["aws:s3vectors:arn", "aws:s3vectors:resource-id"] },
      ]
    }

    partner-search = {
      principals = { AWS = ["arn:aws:iam::444455556666:role/partner-search"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "kms:ViaService", values = ["s3vectors.us-east-1.amazonaws.com"] },
      ]
    }
  }
}

module "vectors" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/vector?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "knowledge"
  tags        = { Team = "search" }

  encryption    = "customer_key"
  kms_key_arn   = module.kms.arn
  force_destroy = false

  indexes = {
    documents = {
      dimension       = 1024
      distance_metric = "cosine"
      for_bedrock     = true
    }

    products = {
      dimension                    = 512
      distance_metric              = "euclidean"
      data_type                    = "float32"
      non_filterable_metadata_keys = ["description", "image_url"]
      encryption                   = "customer_key"
      kms_key_arn                  = module.kms.arn
    }
  }

  policy_statements = {
    PartnerSearch = {
      principals = ["arn:aws:iam::444455556666:role/partner-search"]
      actions    = ["s3vectors:GetIndex", "s3vectors:GetVectors", "s3vectors:QueryVectors"]
      indexes    = ["products"]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalAccount", values = ["444455556666"] },
      ]
    }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "search-api"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    read-vectors = {
      json = module.vectors.reader_policy_json
    }
  }
}
