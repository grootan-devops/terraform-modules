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

module "graphql" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/graphql?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"

  schema = <<-EOT
    type Order {
      id: ID!
      status: String
    }

    type Query {
      getOrder(id: ID!): Order
    }
  EOT

  data_sources = {
    orders = { lambda = { function_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders" } }
  }

  resolvers = {
    "Query.getOrder" = { data_source = "orders" }
  }
}
