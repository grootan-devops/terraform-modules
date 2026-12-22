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

# The key comes from security/kms at the root of the stack, with the caller key policy statements
# from the module README. A placeholder ARN is shown here.
module "worker" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "worker"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  package = {
    s3_bucket = "shop-artifacts"
    s3_key    = "worker/1.0.0.zip"
    runtime   = "python3.13"
    handler   = "app.handler"
  }
}

output "function_arn" {
  value = module.worker.arn
}
