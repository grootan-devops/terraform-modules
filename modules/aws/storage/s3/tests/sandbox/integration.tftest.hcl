# Sandbox integration test. It creates real resources: run it only in a sandbox account with
#   terraform test -test-directory=tests/sandbox \
#     -var kms_key_arn=<key arn in this Region> \
#     -var replica_bucket_arn=<versioned bucket arn in another Region> \
#     -var replica_kms_key_arn=<key arn in that Region>
# The keys (security/kms) and the replica bucket must already exist; the replica key's policy
# must let this account's role use it (README, KP3 and KP4). A plain `terraform test` never reads
# this directory.
#
# Not covered here, to be checked by hand in the sandbox (README, Open items): a PutObject with no
# encryption header (allowed, default key), with AES256 (denied), with another key ARN (denied),
# with this key's ID instead of its ARN (denied), an object actually replicated, replication into
# a bucket that carries the same denies, notification delivery to a queue and the request-metric
# alarms receiving data.

variable "replica_bucket_arn" {
  description = "Existing versioned bucket in another Region that receives replicas."
  type        = string
}

variable "replica_kms_key_arn" {
  description = "Customer managed key in the replica bucket's Region."
  type        = string
}

variables {
  application = "sbx"
  environment = "dev"
  name        = "s3-it"
}

run "bucket_with_replication" {
  command = apply

  variables {
    bucket = {
      force_destroy = true
    }
    replication = {
      create = true
      rules = {
        dr = {
          destination_bucket_arn = var.replica_bucket_arn
          replica_kms_key_arn    = var.replica_kms_key_arn
          priority               = 1
        }
      }
    }
    alarms = {
      create = true
    }
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].kms_master_key_id == data.aws_kms_key.this.arn
    error_message = "The bucket must be encrypted with the caller's key."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).blocked_encryption_types == tolist(["SSE-C"])
    error_message = "AWS must accept and keep the SSE-C block."
  }

  assert {
    condition     = length(jsondecode(aws_s3_bucket_policy.this.policy).Statement) == 4
    error_message = "The stored bucket policy must keep the four generated denies."
  }

  assert {
    condition     = aws_s3_bucket_replication_configuration.this["this"].role == output.role_arn
    error_message = "The stored replication configuration must use the module's role."
  }

  assert {
    condition     = contains(keys(output.alarm_arns), "replication_failed_dr")
    error_message = "The replication alarm must exist."
  }
}

# Notifications through EventBridge need no destination policy, so this run proves that S3 accepts
# the notification configuration after the bucket policy and the lifecycle rules (the serialised
# PutBucket* chain) on a real bucket.
run "eventbridge_notifications" {
  command = apply

  variables {
    bucket = {
      force_destroy = true
    }
    notifications = {
      create      = true
      eventbridge = true
    }
  }

  assert {
    condition     = aws_s3_bucket_notification.this["this"].eventbridge
    error_message = "AWS must keep EventBridge delivery on."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this["this"].rule) == 1
    error_message = "The default abort-incomplete-multipart-uploads rule must be stored."
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "Versioning must be enabled."
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.this.block_public_acls && aws_s3_bucket_public_access_block.this.block_public_policy && aws_s3_bucket_public_access_block.this.ignore_public_acls && aws_s3_bucket_public_access_block.this.restrict_public_buckets
    error_message = "All four public access block flags must be on."
  }
}
