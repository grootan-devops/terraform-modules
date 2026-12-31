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

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

provider "aws" {
  alias  = "vault"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"

  key_policy_statements = {
    access-logs = {
      principals = { Service = ["logs.us-east-1.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:111122223333:*"] },
      ]
    }

    partner = {
      principals = { AWS = ["777788889999"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
    }

    organization = {
      principals = { AWS = ["*"] }
      actions    = ["kms:Decrypt"]
      conditions = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }]
    }
  }

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }

    alerts = {
      service         = "s3.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }
  }
}

module "kms_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "files"
}

module "kms_vault" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.vault }

  application = "shop"
  environment = "prod"
  name        = "vault"

  key_policy_statements = {
    copies = {
      principals = { AWS = ["111122223333"] }
      actions    = ["kms:Encrypt", "kms:Decrypt"]
      conditions = [{ test = "ArnEquals", variable = "aws:PrincipalArn", values = [module.uploads.replication_role_arn] }]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "file-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
    bucket = module.uploads.arn
  }
}

module "analysts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "analysts"

  trusted_principals = {
    own-account = { account_ids = ["111122223333"] }
  }

  inline_policies = {
    read-files = {
      statements = {
        Files = {
          actions   = ["s3:GetObject", "s3:ListBucket"]
          resources = [module.uploads.access_point_arns["reports"], "${module.uploads.access_point_arns["reports"]}/object/*"]
        }
        Key = {
          actions   = ["kms:Decrypt"]
          resources = [module.kms.arn]
        }
      }
    }
  }
}

module "uploads" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "uploads"
  tags        = { Team = "shop" }

  bucket_namespace = "account-regional"
  force_destroy    = false
  encryption       = "customer_key"
  kms_key_arn      = module.kms.arn
  min_tls_version  = "1.2"
  versioning       = true

  retention = {
    delete_old_versions_after_days = 60
    keep_old_versions              = 3
    abort_uploads_after_days       = 3
  }

  lifecycle_rules = {
    exports = {
      prefix                         = "exports/"
      tags                           = { Keep = "no" }
      delete_after_days              = 14
      delete_old_versions_after_days = 1
    }

    invoices = {
      prefix                       = "invoices/"
      larger_than_bytes            = 131072
      move_after_days              = { STANDARD_IA = 30, GLACIER_IR = 90, DEEP_ARCHIVE = 365 }
      move_old_versions_after_days = { GLACIER_IR = 7 }
      delete_after_days            = 3650
    }

    pictures = {
      prefix          = "pictures/"
      move_after_days = { INTELLIGENT_TIERING = 0 }
    }
  }

  archive_tiers = {
    pictures = {
      prefix                  = "pictures/"
      archive_after_days      = 180
      deep_archive_after_days = 365
    }
  }

  object_lock = {
    mode = "GOVERNANCE"
    days = 7
  }

  policy_statements = {
    ReadFromOrganization = {
      actions           = ["s3:GetObject"]
      resource_suffixes = ["/shared/*"]
      principals        = [{ type = "AWS", identifiers = ["*"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }]
    }
  }

  access_points = {
    reports = {
      vpc = { id = "vpc-0123456789abcdef0" }

      allow = {
        analysts = { principal_arns = [module.analysts.arn], prefix = "reports/", access = "read" }
      }
    }

    partner = {
      policy_statements = {
        PartnerUpload = {
          actions           = ["s3:PutObject"]
          resource_suffixes = ["/partner/*"]
          principals        = [{ type = "AWS", identifiers = ["arn:aws:iam::777788889999:role/upload"] }]
          conditions        = [{ test = "IpAddress", variable = "aws:SourceIp", values = ["203.0.113.0/24"] }]
        }
      }
    }
  }

  access_grants = {
    instance_arn = "arn:aws:s3:us-east-1:111122223333:access-grants/default"

    grants = {
      finance    = { directory_group = "finance-analysts", path = "reports/", access = "read" }
      nightly    = { principal_arn = "arn:aws:iam::111122223333:role/nightly", path = "exports/", access = "read_write" }
      price-list = { directory_user = "ana@example.com", path = "shared/prices.csv", one_file = true }
    }

    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  access_point_accounts = {
    science = { account_id = "777788889999", access = "read", prefix = "science/" }
  }

  cors_rules = {
    website = {
      origins         = ["https://www.example.com"]
      methods         = ["GET", "PUT"]
      headers         = ["*"]
      expose_headers  = ["ETag"]
      max_age_seconds = 3600
    }
  }

  replication = {
    ireland = {
      bucket_arn     = module.uploads_ireland.ready.arn
      kms_key_arn    = module.kms_ireland.arn
      delete_markers = true
      two_way        = true
      time_control   = true
    }

    vault = {
      bucket_arn    = module.vault.ready.arn
      kms_key_arn   = module.kms_vault.arn
      account_id    = "444455556666"
      prefix        = "invoices/"
      tags          = { Class = "legal" }
      storage_class = "GLACIER_IR"
      metrics       = true
    }
  }

  replication_role = {
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/replication-extra"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  notifications = {
    eventbridge = true

    queues = {
      invoices = { arn = "arn:aws:sqs:us-east-1:111122223333:invoices", prefix = "invoices/", suffix = ".pdf" }
    }

    topics = {
      deleted = { arn = "arn:aws:sns:us-east-1:111122223333:deleted-files", events = ["s3:ObjectRemoved:*"] }
    }

    functions = {
      thumbnails = { arn = "arn:aws:lambda:us-east-1:111122223333:function:thumbnails:live", prefix = "pictures/" }
    }
  }

  access_logs = {
    create            = true
    retention_in_days = 3
    bucket            = { name = module.logs.ready.name, prefix = "s3/" }
  }

  inventories = {
    all-files = {
      frequency    = "Weekly"
      format       = "Parquet"
      old_versions = true
      fields       = ["Size", "StorageClass", "ReplicationStatus", "ObjectLockRetainUntilDate"]
      bucket       = { arn = module.logs.ready.arn, prefix = "inventory" }
    }
  }

  transfer_acceleration = true
  abac                  = true

  backup = {
    plan_id  = "11111111-2222-4333-8444-555555555555"
    role_arn = "arn:aws:iam::111122223333:role/aws-backup"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["client_errors"]
    thresholds    = { server_errors = 2, first_byte_latency = 500, bucket_size = 1024 }
  }

  alerts = {
    copies = {
      sns_topic_arn = module.alerts.arn
      events        = ["replication_failed", "replication_late"]
    }
  }
}

module "uploads_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"
  providers = { aws = aws.ireland }

  application = "shop"
  environment = "prod"
  name        = "uploads"
  kms_key_arn = module.kms_ireland.arn
  object_lock = { mode = "GOVERNANCE", days = 7 }

  replication = {
    virginia = {
      bucket_arn     = module.uploads.ready.arn
      kms_key_arn    = module.kms.arn
      delete_markers = true
      two_way        = true
    }
  }
}

module "vault" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"
  providers = { aws = aws.vault }

  application = "shop"
  environment = "prod"
  name        = "vault"
  kms_key_arn = module.kms_vault.arn
  object_lock = { mode = "GOVERNANCE", days = 7 }

  replication_sources = {
    shop = { role_arn = module.uploads.replication_role_arn }
  }
}

module "logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "logs"
  encryption  = "aws_key"
  versioning  = false
  retention   = { delete_after_days = 3 }

  log_delivery        = ["alb", "cloudtrail", "config", "nlb", "s3_access_logs", "s3_inventory", "vpc_flow_logs"]
  log_source_accounts = ["444455556666"]
}

module "contracts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "contracts"
  kms_key_arn = module.kms.arn
  object_lock = { mode = "GOVERNANCE", days = 30, event_hold = { days = 7 } }
}

module "waf_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "waf-logs"
  bucket_name = "aws-waf-logs-shop-prod"
  encryption  = "aws_key"
  versioning  = false
  retention   = { delete_after_days = 3 }

  log_delivery = ["waf"]
}

module "downloads" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "downloads"
  encryption  = "aws_key"
  public_read = { paths = ["public/*"] }

  files = {
    "public/prices.json" = { content = jsonencode({ currency = "EUR" }), cache_control = "max-age=300" }

    "public/countries.json" = {
      content_base64      = base64gzip(jsonencode(["AT", "DE"]))
      content_encoding    = "gzip"
      content_disposition = "attachment; filename=countries.json"
      content_language    = "en"
    }
  }
}

output "uploads_bucket" {
  description = "Name of the bucket for the settings of the app."
  type        = string
  value       = module.uploads.name
}
