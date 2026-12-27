variable "sandbox_principal_arn" {
  type = string
}

provider "aws" {}

variables {
  application   = "s3-sbx"
  environment   = "dev"
  name          = "main"
  force_destroy = true
}

run "log_bucket_for_every_service" {
  state_key = "logs"

  variables {
    name       = "logs"
    encryption = "aws_key"
    versioning = false
    retention  = { delete_after_days = 1 }

    log_delivery = [
      "alb", "cloudfront", "cloudtrail", "cloudwatch_delivery", "config", "global_accelerator", "network_firewall", "nlb",
      "route53_resolver", "s3_access_logs", "s3_inventory", "vpc_flow_logs", "waf",
    ]
  }

  assert {
    condition     = startswith(output.arn, "arn:") && endswith(output.name, "-an")
    error_message = "S3 must accept the name and the policy with every sender."
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.${split(".", run.log_bucket_for_every_service.bucket_regional_domain_name)[2]}.amazonaws.com"] }
        actions = [
          "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
          "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
        ]
        conditions = [
          {
            test     = "ArnLike"
            variable = "kms:EncryptionContext:aws:logs:arn"
            values   = ["arn:aws:logs:${split(".", run.log_bucket_for_every_service.bucket_regional_domain_name)[2]}:${split(":", run.log_bucket_for_every_service.replication_role_arn)[4]}:*"]
          },
        ]
      }
    }

    service_principals = {
      s3 = {
        service         = "s3.amazonaws.com"
        actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
        source_accounts = [split(":", run.log_bucket_for_every_service.replication_role_arn)[4]]
      }
    }
  }
}

run "setup_role" {
  state_key = "role"

  module {
    source = "../../../security/iam/role"
  }

  variables {
    trusted_principals = {
      own-account = { account_ids = [split(":", run.log_bucket_for_every_service.replication_role_arn)[4]] }
    }
  }
}

run "target_with_replication_source" {
  state_key = "copy"

  variables {
    name                = "copy"
    kms_key_arn         = run.setup_kms.arn
    replication_sources = { sender = { role_arn = run.setup_role.arn } }
  }

  assert {
    condition     = output.ready.name == output.id
    error_message = "S3 must accept a policy that names the role in a condition."
  }
}

run "bucket_with_defaults" {
  state_key = "main"

  variables {
    kms_key_arn = run.setup_kms.arn
  }

  assert {
    condition     = output.arn == "arn:aws:s3:::${output.name}"
    error_message = "S3 must accept the defaults."
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../../integration/sns"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
    publishers  = { bucket = run.bucket_with_defaults.arn }
  }
}

run "every_feature" {
  state_key = "main"

  variables {
    kms_key_arn           = run.setup_kms.arn
    min_tls_version       = "1.3"
    abac                  = true
    transfer_acceleration = true
    retention             = { delete_after_days = 730 }

    lifecycle_rules = {
      reports = { prefix = "reports/", tags = { Keep = "no" }, move_after_days = { STANDARD_IA = 30, GLACIER = 90 }, delete_after_days = 365 }
    }

    archive_tiers = {
      all = { archive_after_days = 90, deep_archive_after_days = 180 }
    }

    policy_statements = {
      Role = {
        actions    = ["s3:GetObject", "s3:ListBucket"]
        principals = [{ type = "AWS", identifiers = [run.setup_role.arn] }]
      }
    }

    access_points = {
      app = {
        allow = {
          app = { principal_arns = [run.setup_role.arn], prefix = "app/", access = "read_write" }
        }
      }
    }

    access_point_accounts = {
      own = { account_id = split(":", run.log_bucket_for_every_service.replication_role_arn)[4] }
    }

    cors_rules = {
      site = { origins = ["https://www.example.com"], methods = ["GET"] }
    }

    replication = {
      copy = {
        bucket_arn     = run.target_with_replication_source.ready.arn
        kms_key_arn    = run.setup_kms.arn
        delete_markers = true
        time_control   = true
        two_way        = true
      }
    }

    notifications = { eventbridge = true }
    access_logs   = { create = true, bucket = { name = run.log_bucket_for_every_service.ready.name } }

    inventories = {
      files = { bucket = { arn = run.log_bucket_for_every_service.ready.arn } }
    }

    alarms = { create = true, sns_topic_arn = run.setup_topic.arn, thresholds = { first_byte_latency = 1000, bucket_size = 1 } }
    alerts = { copies = { sns_topic_arn = run.setup_topic.ready_arn, events = ["replication_failed", "replication_late"] } }
  }

  assert {
    condition     = length(output.alarm_arns) == 5 && startswith(output.access_point_arns["app"], "arn:")
    error_message = "AWS must accept the replication, the access logs in CloudWatch Logs, the access point, the alarms and the alert."
  }
}

run "setup_access_grants" {
  state_key = "access_grants_instance"

  module {
    source = "../../../account-settings/s3"
  }

  variables {
    block_public_access = null
    access_grants       = { create = true }
  }
}

run "bucket_with_access_grants" {
  state_key = "access_grants_bucket"

  variables {
    name          = "grants"
    encryption    = "customer_key"
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true

    access_grants = {
      instance_arn = run.setup_access_grants.access_grants_instance_arn
      grants       = { all = { principal_arn = var.sandbox_principal_arn, path = "reports/", access = "read_write" } }
    }
  }

  assert {
    condition     = endswith(aws_s3control_access_grant.this["all"].grant_scope, "/reports/*")
    error_message = "AWS must join the bucket and the path to s3://<bucket>/reports/*."
  }
}

run "files" {
  state_key = "files"

  variables {
    name        = "files"
    kms_key_arn = run.setup_kms.arn

    files = {
      "settings/prices.json" = { content = "{}" }
      "notes/versions.tf"    = { source = "versions.tf", source_hash = filemd5("versions.tf") }

      "settings/rules.gz" = {
        content_base64      = base64gzip("{\"rules\":[]}")
        content_encoding    = "gzip"
        content_type        = "application/json"
        content_disposition = "attachment; filename=\"rules.json\""
        content_language    = "en"
        cache_control       = "max-age=60"
        metadata            = { owner = "sandbox" }
      }
    }
  }

  assert {
    condition     = length(distinct(values(output.file_versions))) == 3 && aws_s3_object.this["notes/versions.tf"].server_side_encryption == "aws:kms"
    error_message = "S3 must take the files, give each a version, and encrypt them with your key."
  }
}

run "only_the_changed_file_gets_a_new_version" {
  state_key = "files"

  variables {
    name        = "files"
    kms_key_arn = run.setup_kms.arn

    files = {
      "settings/prices.json" = { content = "{\"tea\":3}" }
      "notes/versions.tf"    = { source = "versions.tf", source_hash = filemd5("versions.tf") }
    }
  }

  assert {
    condition     = output.file_versions["settings/prices.json"] != run.files.file_versions["settings/prices.json"] && output.file_versions["notes/versions.tf"] == run.files.file_versions["notes/versions.tf"]
    error_message = "A new text must make a new version, and the other file must keep its own."
  }
}

run "empty_bucket_with_object_lock" {
  state_key = "locked"

  variables {
    name        = "locked"
    kms_key_arn = run.setup_kms.arn
    object_lock = { mode = "GOVERNANCE", days = 1, event_hold = { days = 1 } }
  }

  assert {
    condition     = output.ready.name == output.id && aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].default_event_hold[0].days == 1
    error_message = "S3 must accept a hold until an event for every new file."
  }
}
