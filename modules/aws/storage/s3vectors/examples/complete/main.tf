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

# The key comes from security/kms and the roles from security/iam/role, all created at the root
# of the stack. Placeholder ARNs are shown here. The key policy needs the statements listed in
# the module README (KP1 to KP3).
module "embeddings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3vectors?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "embeddings"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  vector_bucket = {
    force_destroy = false
  }

  indexes = {
    product-docs = {
      dimension                    = 1024
      distance_metric              = "cosine"
      non_filterable_metadata_keys = ["source_text", "source_url"]
    }
    product-images = {
      dimension       = 512
      distance_metric = "euclidean"
    }
  }

  readers = {
    search = "arn:aws:iam::111122223333:role/shop-prod-search"
  }

  writers = {
    ingest = "arn:aws:iam::111122223333:role/shop-prod-ingest"
  }

  bucket_policy_statements = {
    AuditRead = {
      actions = ["s3vectors:GetVectorBucket", "s3vectors:ListIndexes"]
      principals = [
        {
          type        = "AWS"
          identifiers = ["arn:aws:iam::111122223333:role/shop-prod-audit"]
        },
      ]
    }
  }

  tags = {
    Team = "search"
  }
}

output "vector_bucket_arn" {
  value = module.embeddings.arn
}

output "index_arns" {
  value = module.embeddings.index_arns
}

# Attach these to the reader and writer roles in their own role modules.
output "reader_policy_json" {
  value = module.embeddings.reader_policy_json
}

output "writer_policy_json" {
  value = module.embeddings.writer_policy_json
}
