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

# The key comes from security/kms at the root of the stack. Placeholder IDs are shown here.
module "ecs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecs?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "platform"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  services = {
    api = {
      task = {
        containers = {
          app = {
            image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/api:1.4.0"
            ports = [8080]
          }
        }
      }
      network = {
        vpc_id     = "vpc-0123456789abcdef0"
        subnet_ids = ["subnet-0123456789abcdef0", "subnet-0fedcba9876543210"]
        egress = [{
          port                         = 443
          referenced_security_group_id = "sg-0fedcba9876543210"
        }]
      }
    }
  }
}

output "service_names" {
  value = module.ecs.service_names
}
