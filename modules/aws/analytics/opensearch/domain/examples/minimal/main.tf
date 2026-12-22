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

# Single-AZ dev domain in one private subnet: two r7g.large.search data nodes, FGAC with an IAM master
# user, application and audit logs. Production stacks also set ha and cluster (see examples/complete).
module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/domain?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "search"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  network = {
    vpc_id     = "vpc-0a1b2c3d4e5f60718"
    subnet_ids = ["subnet-0a1b2c3d4e5f60711"]
  }

  fine_grained_access = {
    master_user_arn = "arn:aws:iam::111122223333:role/search-admin"
  }
}

output "endpoint" {
  value = module.search.endpoint
}
