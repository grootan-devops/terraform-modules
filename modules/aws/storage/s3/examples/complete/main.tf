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

# In a real stack these come from security/kms (arn, one key per Region), integration/sqs (arn),
# integration/sns (arn), compute/lambda (arn) and the replica bucket's own storage/s3 instance.
# Placeholders are shown.
locals {
  kms_key_arn          = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  replica_kms_key_arn  = "arn:aws:kms:us-west-2:111122223333:key/5678abcd-12ab-34cd-86ef-1234567890ab"
  replica_bucket_arn   = "arn:aws:s3:::shop-prod-assets-replica-0a1b2c3d"
  uploads_queue_arn    = "arn:aws:sqs:us-east-1:111122223333:shop-prod-uploads"
  deletes_topic_arn    = "arn:aws:sns:us-east-1:111122223333:shop-prod-asset-deletes"
  thumbnail_lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-thumbnails"
  alerts_topic_arn     = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
}

module "assets_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3?ref=<version>"

  application              = "shop"
  environment              = "prod"
  name                     = "assets"
  kms_key_arn              = local.kms_key_arn
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-prod-boundary"

  bucket = {
    force_destroy = false
  }

  encryption = {
    sse_algorithm      = "aws:kms"
    bucket_key_enabled = true
  }

  versioning = {
    status = "Enabled"
  }

  policy_statements = {
    AllowCdnRead = {
      actions = ["s3:GetObject"]
      principals = [
        {
          type        = "Service"
          identifiers = ["cloudfront.amazonaws.com"]
        },
      ]
      conditions = [
        {
          test     = "StringEquals"
          variable = "AWS:SourceArn"
          values   = ["arn:aws:cloudfront::111122223333:distribution/EDFDVBD6EXAMPLE"]
        },
      ]
    }
  }

  lifecycle_configuration = {
    abort_incomplete_multipart_upload_days = 7
    rules = {
      noncurrent-versions = {
        noncurrent_version_transitions = [
          {
            noncurrent_days = 30
            storage_class   = "GLACIER_IR"
          },
        ]
        noncurrent_version_expiration = {
          noncurrent_days           = 365
          newer_noncurrent_versions = 5
        }
      }
      expired-delete-markers = {
        expiration = {
          expired_object_delete_marker = true
        }
      }
    }
  }

  logging = {
    create = true
    s3 = {
      target_bucket = "shop-prod-access-logs-0a1b2c3d"
      key_format    = "partitioned"
    }
  }

  replication = {
    create = true
    rules = {
      dr = {
        destination_bucket_arn    = local.replica_bucket_arn
        replica_kms_key_arn       = local.replica_kms_key_arn
        priority                  = 1
        delete_marker_replication = true
        storage_class             = "STANDARD_IA"
        replication_time_enabled  = true
      }
    }
  }

  notifications = {
    create      = true
    eventbridge = true
    queues = {
      uploads = {
        arn           = local.uploads_queue_arn
        events        = ["s3:ObjectCreated:*"]
        filter_prefix = "uploads/"
      }
    }
    topics = {
      deletes = {
        arn    = local.deletes_topic_arn
        events = ["s3:ObjectRemoved:*"]
      }
    }
    lambda_functions = {
      thumbnails = {
        arn           = local.thumbnail_lambda_arn
        events        = ["s3:ObjectCreated:Put"]
        filter_prefix = "images/"
        filter_suffix = ".jpg"
      }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = local.alerts_topic_arn
    thresholds = {
      bucket_5xx_error_rate = 0.02
    }
  }

  tags = {
    Team = "media"
  }
}

output "bucket_arn" {
  value = module.assets_bucket.arn
}

output "replication_role_arn" {
  value = module.assets_bucket.role_arn
}
