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
module "batch" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/batch?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "batch"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  compute_environments = {
    default = {
      subnets            = ["subnet-0123456789abcdef0"]
      security_group_ids = ["sg-0123456789abcdef0"]
    }
  }

  job_queues = {
    default = {
      priority                 = 10
      compute_environment_keys = ["default"]
    }
  }

  job_definitions = {
    hello = {
      image   = "public.ecr.aws/docker/library/busybox:latest"
      command = ["echo", "hello"]
    }
  }
}

output "job_queue_arns" {
  value = module.batch.job_queue_arns
}
