terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

module "kms" {
  source = "../../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "search"
  environment = "dev"
  name        = "catalog"
}

module "vpc" {
  source = "../../../../../../network/vpc"

  application = "search"
  environment = "dev"
  name        = "network"
  kms_key_arn = module.kms.arn
  cidr_block  = "10.20.0.0/16"

  ha = {
    availability_zone_names = ["us-east-1a", "us-east-1b", "us-east-1c"]
  }

  subnets = {
    private = {
      cidrs = ["10.20.0.0/20", "10.20.16.0/20", "10.20.32.0/20"]
    }
  }

  endpoints = {
    interface = {
      services = {
        "aoss-data" = {}
      }
    }
  }
}

module "ingest_role" {
  source = "../../../../../../security/iam/role"

  application      = "search"
  environment      = "dev"
  name             = "catalog-ingest"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    aoss-data-plane = module.search.data_plane_policy_json
  }
}

module "search" {
  source = "../../.."

  application = "search"
  environment = "dev"
  name        = "catalog"
  kms_key_arn = module.kms.arn

  collection = {
    type = "SEARCH"
  }

  network = {
    vpc_endpoint_ids = [module.vpc.vpc_endpoint_ids["interface:aoss-data"]]
  }

  reader_arns = {
    app = "arn:aws:iam::111122223333:role/search-dev-app"
  }

  writer_arns = {
    ingest = module.ingest_role.arn
  }
}

output "collection_name" {
  value = module.search.name
}

output "network_policy_name" {
  value = module.search.network_policy_name
}

output "access_policy_name" {
  value = module.search.access_policy_name
}
