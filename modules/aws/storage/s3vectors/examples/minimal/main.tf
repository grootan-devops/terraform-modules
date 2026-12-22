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

# The key comes from security/kms, created at the root of the stack with the key policy
# statements listed in the module README. A placeholder ARN is shown here.
module "embeddings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3vectors?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "embeddings"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
}

output "vector_bucket_arn" {
  value = module.embeddings.arn
}
