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

# Internal NLB with a TLS listener, one IP target group, the module security group
# (no rules yet: add ingress from your clients and egress to the targets) and access
# logs to a bucket you own. Attach the bucket policy from
# access_logs_bucket_policy_statement_json before the first apply.
module "nlb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/nlb?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "edge"

  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  }

  target_groups = {
    app = {
      protocol    = "TCP"
      port        = 8443
      target_type = "ip"
    }
  }

  listeners = {
    tls = {
      port            = 443
      protocol        = "TLS"
      certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b"
      default_action = {
        target_groups = { app = {} }
      }
    }
  }

  access_logs = {
    bucket = "shop-dev-lb-logs"
  }
}

output "dns_name" {
  value = module.nlb.dns_name
}

output "access_logs_bucket_policy" {
  value = module.nlb.access_logs_bucket_policy_statement_json
}
