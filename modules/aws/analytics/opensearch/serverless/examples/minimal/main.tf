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

# A private SEARCH collection reachable through one aoss-data VPC endpoint, readable by one role.
# The key, the endpoint and the role exist already.
module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/serverless?ref=<version>"

  application = "search"
  environment = "dev"
  name        = "docs"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/7f3a9c2e-4b1d-4e8a-9c6f-2d5b8a1e3f70"

  collection = {
    type = "SEARCH"
  }

  network = {
    vpc_endpoint_ids = ["vpce-0123456789abcdef0"]
  }

  reader_arns = {
    app = "arn:aws:iam::111122223333:role/search-dev-app"
  }
}

output "endpoint" {
  value = module.search.endpoint
}

output "data_plane_policy_json" {
  value = module.search.data_plane_policy_json
}
