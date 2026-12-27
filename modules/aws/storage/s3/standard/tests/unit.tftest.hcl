variables {
  application = "shop"
  environment = "dev"
  name        = "files"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws:s3:::mock-bucket", bucket_regional_domain_name = "mock-bucket.s3.eu-west-1.amazonaws.com" }
  }

  mock_resource "aws_s3control_access_grants_location" {
    defaults = { access_grants_location_id = "0a1b2c3d-1111-2222-3333-444455556666" }
  }

  mock_resource "aws_s3_access_point" {
    defaults = { arn = "arn:aws:s3:eu-west-1:111122223333:accesspoint/mocked" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_source" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:delivery-source:shop-dev-files-s3-access" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws-cn:s3:::mock-bucket", bucket_regional_domain_name = "mock-bucket.s3.cn-north-1.amazonaws.com.cn" }
  }

  mock_resource "aws_s3_access_point" {
    defaults = { arn = "arn:aws-cn:s3:cn-north-1:111122223333:accesspoint/mocked" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws-cn:logs:cn-north-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_source" {
    defaults = { arn = "arn:aws-cn:logs:cn-north-1:111122223333:delivery-source:shop-dev-files-s3-access" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws-cn:logs:cn-north-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws-cn:cloudwatch:cn-north-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "bahrain"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "me-south-1" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:me-south-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws:s3:::mock-bucket", bucket_regional_domain_name = "mock-bucket.s3.me-south-1.amazonaws.com" }
  }

  mock_resource "aws_s3_access_point" {
    defaults = { arn = "arn:aws:s3:me-south-1:111122223333:accesspoint/mocked" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:me-south-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_source" {
    defaults = { arn = "arn:aws:logs:me-south-1:111122223333:delivery-source:shop-dev-files-s3-access" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws:logs:me-south-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:me-south-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "main"

  assert {
    condition     = aws_s3_bucket.this.bucket == "shop-dev-files-111122223333-eu-west-1-an" && aws_s3_bucket.this.bucket_namespace == "account-regional" && !aws_s3_bucket.this.force_destroy
    error_message = "The name ends in the account and Region, and files are not deleted with the bucket."
  }

  assert {
    condition     = aws_s3_bucket.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-files", ManagedBy = "Terraform" })
    error_message = "The bucket has the four governance tags."
  }

  assert {
    condition     = aws_s3_bucket_ownership_controls.this.rule[0].object_ownership == "BucketOwnerEnforced"
    error_message = "ACLs are off."
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.this.block_public_acls && aws_s3_bucket_public_access_block.this.ignore_public_acls && aws_s3_bucket_public_access_block.this.block_public_policy && aws_s3_bucket_public_access_block.this.restrict_public_buckets
    error_message = "Public access is off."
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "Versioning is on."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms" && one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].kms_master_key_id == "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555" && one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled && join(",", one(aws_s3_bucket_server_side_encryption_configuration.this.rule).blocked_encryption_types) == "SSE-C"
    error_message = "Files are encrypted with your key and a bucket key, and SSE-C is blocked."
  }

  assert {
    condition     = join(",", jsondecode(aws_s3_bucket_policy.this.policy).Statement[*].Sid) == "HttpsOnly,MinimumTlsVersion" && alltrue([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s.Effect == "Deny" && s.Principal == "*" && s.Action == "s3:*" && join(",", s.Resource) == "arn:aws:s3:::mock-bucket,arn:aws:s3:::mock-bucket/*"])
    error_message = "The default policy has only the two TLS rules, for the bucket and all files."
  }

  assert {
    condition     = jsondecode(aws_s3_bucket_policy.this.policy).Statement[0].Condition.Bool["aws:SecureTransport"] == "false" && jsondecode(aws_s3_bucket_policy.this.policy).Statement[1].Condition.NumericLessThan["s3:TlsVersion"] == "1.2"
    error_message = "HTTP and TLS below 1.2 are refused."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this[0].rule) == 1 && aws_s3_bucket_lifecycle_configuration.this[0].rule[0].id == "retention" && aws_s3_bucket_lifecycle_configuration.this[0].rule[0].status == "Enabled" && aws_s3_bucket_lifecycle_configuration.this[0].rule[0].noncurrent_version_expiration[0].noncurrent_days == 30 && aws_s3_bucket_lifecycle_configuration.this[0].rule[0].abort_incomplete_multipart_upload[0].days_after_initiation == 7 && aws_s3_bucket_lifecycle_configuration.this[0].rule[0].expiration[0].expired_object_delete_marker && coalesce(aws_s3_bucket_lifecycle_configuration.this[0].rule[0].expiration[0].days, 0) == 0
    error_message = "Old versions go after 30 days, unfinished uploads after 7, and files stay."
  }

  assert {
    condition     = length(aws_s3_bucket_object_lock_configuration.this) + length(aws_s3_bucket_replication_configuration.this) + length(aws_s3_bucket_notification.this) + length(aws_s3_bucket_logging.this) + length(aws_s3_bucket_metric.this) + length(aws_s3_bucket_cors_configuration.this) + length(aws_s3_bucket_intelligent_tiering_configuration.this) + length(aws_s3_bucket_inventory.this) + length(aws_s3_bucket_accelerate_configuration.this) + length(aws_s3_bucket_abac.this) + length(aws_s3_access_point.this) + length(aws_s3control_access_point_policy.this) + length(aws_lambda_permission.this) + length(aws_backup_selection.this) + length(aws_cloudwatch_log_delivery_source.access_logs) + length(aws_cloudwatch_log_delivery_destination.access_logs) + length(aws_cloudwatch_log_delivery.access_logs) + length(module.access_log_group) + length(module.replication_role) + length(output.alarm_arns) + length(output.access_point_arns) == 0
    error_message = "Everything that is optional is off."
  }
}

run "outputs" {
  command   = apply
  state_key = "main"

  assert {
    condition     = output.id == aws_s3_bucket.this.id && output.arn == "arn:aws:s3:::mock-bucket" && output.name == "shop-dev-files-111122223333-eu-west-1-an"
    error_message = "id, arn and name describe the bucket."
  }

  assert {
    condition     = output.ready.name == output.name && output.ready.arn == output.arn
    error_message = "ready has the same name and ARN."
  }

  assert {
    condition     = output.bucket_regional_domain_name == "mock-bucket.s3.eu-west-1.amazonaws.com"
    error_message = "The domain name of the Region is an output."
  }

  assert {
    condition     = output.replication_role_arn == "arn:aws:iam::111122223333:role/shop-dev-files-s3-replication-eu-west-1"
    error_message = "The ARN of the replication role is known without replication."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json).Statement[*].Sid == ["ListFiles", "UseFiles", "UseKey"] && jsondecode(output.reader_policy_json).Statement[1].Action == ["s3:GetObject"] && jsondecode(output.reader_policy_json).Statement[2].Action == ["kms:Decrypt"]
    error_message = "The reader policy lists and reads files with the key, and nothing else."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json).Statement[1].Action == ["s3:GetObject", "s3:AbortMultipartUpload", "s3:DeleteObject", "s3:ListMultipartUploadParts", "s3:PutObject"] && jsondecode(output.writer_policy_json).Statement[1].Resource == ["arn:aws:s3:::mock-bucket/*"] && jsondecode(output.writer_policy_json).Statement[2].Condition == { StringEquals = { "kms:ViaService" = ["s3.eu-west-1.amazonaws.com"] } }
    error_message = "The writer policy also writes and deletes files of this bucket, and uses the key only through S3."
  }
}

run "every_feature" {
  command   = apply
  state_key = "main"

  variables {
    tags                  = { Team = "shop", Name = "ignored" }
    force_destroy         = true
    min_tls_version       = "1.3"
    abac                  = true
    transfer_acceleration = true

    retention = { delete_after_days = 365, delete_old_versions_after_days = 10, keep_old_versions = 5, abort_uploads_after_days = 2 }

    lifecycle_rules = {
      all     = { move_after_days = { INTELLIGENT_TIERING = 0 } }
      prefix  = { prefix = "a/", delete_after_days = 5 }
      tag     = { tags = { Keep = "no" }, delete_after_days = 5 }
      size    = { larger_than_bytes = 1000, move_after_days = { GLACIER = 1 } }
      small   = { smaller_than_bytes = 2000, delete_after_days = 5, enabled = false }
      several = { prefix = "b/", tags = { A = "1", B = "2" }, larger_than_bytes = 10, smaller_than_bytes = 20, move_after_days = { STANDARD_IA = 30, DEEP_ARCHIVE = 90 }, move_old_versions_after_days = { GLACIER_IR = 1 }, delete_after_days = 100, delete_old_versions_after_days = 8, keep_old_versions = 2 }
    }

    archive_tiers = {
      all      = { archive_after_days = 90 }
      pictures = { enabled = false, prefix = "p/", tags = { Kind = "raw" }, archive_after_days = 180, deep_archive_after_days = 730 }
    }

    object_lock = { mode = "COMPLIANCE", years = 1 }

    cors_rules = {
      site = { origins = ["https://www.example.com"], methods = ["GET", "PUT"], headers = ["*"], expose_headers = ["ETag"], max_age_seconds = 60 }
    }

    inventories = {
      weekly = { bucket = { arn = "arn:aws:s3:::lists" } }
      daily  = { enabled = false, prefix = "x/", frequency = "Daily", format = "CSV", old_versions = false, fields = ["ETag"], bucket = { arn = "arn:aws:s3:::other", account_id = "444455556666", prefix = "out", kms_key = { arn = "arn:aws:kms:eu-west-1:444455556666:key/33333333-2222-4333-8444-555555555555" } } }
    }

    access_logs = { create = true, retention_in_days = 7, bucket = { name = "log-bucket", prefix = "logs/" } }

    notifications = {
      eventbridge = true
      queues      = { q = { arn = "arn:aws:sqs:eu-west-1:111122223333:q", prefix = "in/", suffix = ".csv" } }
      topics      = { t = { arn = "arn:aws:sns:eu-west-1:111122223333:t", events = ["s3:ObjectRemoved:*"] } }
      functions = {
        plain = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:plain", events = ["s3:ObjectTagging:Put"] }
        live  = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:resize:live", events = ["s3:ObjectTagging:Delete"], prefix = "p/" }
      }
    }

    replication = {
      dr    = { bucket_arn = "arn:aws:s3:::dr-bucket", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", delete_markers = true, time_control = true, two_way = true }
      vault = { bucket_arn = "arn:aws:s3:::vault-bucket", kms_key_arn = "arn:aws:kms:eu-west-1:444455556666:key/33333333-2222-4333-8444-555555555555", account_id = "444455556666", prefix = "legal/", tags = { Class = "legal" }, storage_class = "GLACIER_IR", metrics = true, enabled = false }
    }

    replication_role = { managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }

    backup = { plan_id = "plan-1", role_arn = "arn:aws:iam::111122223333:role/backup" }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", thresholds = { first_byte_latency = 200, bucket_size = 50, dr_replication_failed = 3 } }
    alerts = {
      failed = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }
      late   = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["replication_late"] }
      paused = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", enabled = false }
    }
  }

  assert {
    condition     = aws_s3_bucket.this.force_destroy && aws_s3_bucket.this.tags["Team"] == "shop" && aws_s3_bucket.this.tags["Name"] == "shop-dev-files"
    error_message = "force_destroy and tags reach the bucket, and the governance tags win."
  }

  assert {
    condition     = jsondecode(aws_s3_bucket_policy.this.policy).Statement[1].Condition.NumericLessThan["s3:TlsVersion"] == "1.3"
    error_message = "min_tls_version reaches the policy."
  }

  assert {
    condition     = aws_s3_bucket_abac.this[0].abac_status[0].status == "Enabled" && aws_s3_bucket_accelerate_configuration.this[0].status == "Enabled"
    error_message = "ABAC and acceleration are on."
  }

  assert {
    condition     = one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "prefix"]).filter[0].prefix == "a/" && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "prefix"]).expiration[0].days == 5 && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "tag"]).filter[0].tag[0].key == "Keep" && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "tag"]).filter[0].tag[0].value == "no" && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "size"]).filter[0].object_size_greater_than == 1000 && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "small"]).filter[0].object_size_less_than == 2000 && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "small"]).status == "Disabled"
    error_message = "A rule with one filter uses it directly, and enabled turns the rule off."
  }

  assert {
    condition     = length(one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "several"]).filter[0].and) == 1 && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "several"]).filter[0].and[0].prefix == "b/" && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "several"]).filter[0].and[0].tags["B"] == "2" && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "several"]).filter[0].and[0].object_size_greater_than == 10 && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "several"]).filter[0].and[0].object_size_less_than == 20
    error_message = "Several filters are combined."
  }

  assert {
    condition     = length(one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "several"]).transition) == 2 && one([for t in one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "several"]).transition : t.days if t.storage_class == "DEEP_ARCHIVE"]) == 90 && one(one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "several"]).noncurrent_version_transition).storage_class == "GLACIER_IR" && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "several"]).noncurrent_version_expiration[0].noncurrent_days == 8 && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "several"]).noncurrent_version_expiration[0].newer_noncurrent_versions == 2 && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "several"]).expiration[0].days == 100
    error_message = "Moves and deletions reach the rule."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this[0].rule) == 7 && length(one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "all"]).filter[0].and) == 0 && length(one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "all"]).expiration) == 0 && one(one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "all"]).transition).days == 0
    error_message = "A rule without a filter is for all files."
  }

  assert {
    condition     = aws_s3_bucket_intelligent_tiering_configuration.this["all"].status == "Enabled" && length(aws_s3_bucket_intelligent_tiering_configuration.this["all"].filter) == 0 && one(aws_s3_bucket_intelligent_tiering_configuration.this["all"].tiering).access_tier == "ARCHIVE_ACCESS" && one(aws_s3_bucket_intelligent_tiering_configuration.this["all"].tiering).days == 90
    error_message = "An archive tier is for all files by default."
  }

  assert {
    condition     = aws_s3_bucket_intelligent_tiering_configuration.this["pictures"].status == "Disabled" && aws_s3_bucket_intelligent_tiering_configuration.this["pictures"].filter[0].prefix == "p/" && aws_s3_bucket_intelligent_tiering_configuration.this["pictures"].filter[0].tags["Kind"] == "raw" && length(aws_s3_bucket_intelligent_tiering_configuration.this["pictures"].tiering) == 2
    error_message = "An archive tier takes a prefix, tags and both tiers."
  }

  assert {
    condition     = aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].mode == "COMPLIANCE" && aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].years == 1
    error_message = "Object Lock has its mode and time."
  }

  assert {
    condition     = one(aws_s3_bucket_cors_configuration.this[0].cors_rule).id == "site" && length(one(aws_s3_bucket_cors_configuration.this[0].cors_rule).allowed_methods) == 2 && one(one(aws_s3_bucket_cors_configuration.this[0].cors_rule).allowed_origins) == "https://www.example.com" && one(one(aws_s3_bucket_cors_configuration.this[0].cors_rule).allowed_headers) == "*" && one(one(aws_s3_bucket_cors_configuration.this[0].cors_rule).expose_headers) == "ETag" && one(aws_s3_bucket_cors_configuration.this[0].cors_rule).max_age_seconds == 60
    error_message = "The CORS rule has every field."
  }

  assert {
    condition     = aws_s3_bucket_inventory.this["weekly"].enabled && aws_s3_bucket_inventory.this["weekly"].included_object_versions == "All" && aws_s3_bucket_inventory.this["weekly"].schedule[0].frequency == "Weekly" && aws_s3_bucket_inventory.this["weekly"].destination[0].bucket[0].format == "Parquet" && aws_s3_bucket_inventory.this["weekly"].destination[0].bucket[0].account_id == "111122223333" && length(aws_s3_bucket_inventory.this["weekly"].destination[0].bucket[0].encryption[0].sse_s3) == 1 && length(aws_s3_bucket_inventory.this["weekly"].destination[0].bucket[0].encryption[0].sse_kms) == 0 && length(aws_s3_bucket_inventory.this["weekly"].filter) == 0 && length(aws_s3_bucket_inventory.this["weekly"].optional_fields) == 5
    error_message = "An inventory needs only a bucket."
  }

  assert {
    condition     = !aws_s3_bucket_inventory.this["daily"].enabled && aws_s3_bucket_inventory.this["daily"].included_object_versions == "Current" && aws_s3_bucket_inventory.this["daily"].schedule[0].frequency == "Daily" && aws_s3_bucket_inventory.this["daily"].filter[0].prefix == "x/" && aws_s3_bucket_inventory.this["daily"].destination[0].bucket[0].format == "CSV" && aws_s3_bucket_inventory.this["daily"].destination[0].bucket[0].prefix == "out" && aws_s3_bucket_inventory.this["daily"].destination[0].bucket[0].account_id == "444455556666" && aws_s3_bucket_inventory.this["daily"].destination[0].bucket[0].bucket_arn == "arn:aws:s3:::other" && aws_s3_bucket_inventory.this["daily"].destination[0].bucket[0].encryption[0].sse_kms[0].key_id == "arn:aws:kms:eu-west-1:444455556666:key/33333333-2222-4333-8444-555555555555" && one(aws_s3_bucket_inventory.this["daily"].optional_fields) == "ETag"
    error_message = "An inventory takes every field."
  }

  assert {
    condition     = aws_cloudwatch_log_delivery_source.access_logs[0].log_type == "S3_SERVER_ACCESS_LOGS" && aws_cloudwatch_log_delivery_source.access_logs[0].resource_arn == "arn:aws:s3:::mock-bucket" && aws_cloudwatch_log_delivery_source.access_logs[0].name == "shop-dev-files-s3-access" && aws_cloudwatch_log_delivery_destination.access_logs[0].delivery_destination_configuration[0].destination_resource_arn == "arn:aws:logs:eu-west-1:111122223333:log-group:mocked" && aws_cloudwatch_log_delivery.access_logs[0].delivery_source_name == "shop-dev-files-s3-access" && aws_cloudwatch_log_delivery.access_logs[0].delivery_destination_arn == "arn:aws:logs:eu-west-1:111122223333:delivery-destination:mocked"
    error_message = "Access logs go from the bucket to the log group."
  }

  assert {
    condition     = module.access_log_group[0].name == "/aws/vendedlogs/s3/shop-dev-files/access-logs" && module.access_log_group[0].kms_key_arn == "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
    error_message = "The log group is named after the bucket and uses its key."
  }

  assert {
    condition     = aws_s3_bucket_logging.this[0].target_bucket == "log-bucket" && aws_s3_bucket_logging.this[0].target_prefix == "logs/" && aws_s3_bucket_logging.this[0].target_object_key_format[0].partitioned_prefix[0].partition_date_source == "EventTime"
    error_message = "Access logs also go to the log bucket, in folders by date."
  }

  assert {
    condition     = aws_s3_bucket_notification.this[0].eventbridge && length(aws_s3_bucket_notification.this[0].queue) == 1 && aws_s3_bucket_notification.this[0].queue[0].id == "q" && aws_s3_bucket_notification.this[0].queue[0].filter_prefix == "in/" && aws_s3_bucket_notification.this[0].queue[0].filter_suffix == ".csv" && one(aws_s3_bucket_notification.this[0].queue[0].events) == "s3:ObjectCreated:*" && aws_s3_bucket_notification.this[0].queue[0].queue_arn == "arn:aws:sqs:eu-west-1:111122223333:q"
    error_message = "EventBridge is on and the queue has its filter and event."
  }

  assert {
    condition     = join(",", aws_s3_bucket_notification.this[0].topic[*].id) == "alert-failed,alert-late,t" && one(aws_s3_bucket_notification.this[0].topic[0].events) == "s3:Replication:OperationFailedReplication" && one(aws_s3_bucket_notification.this[0].topic[1].events) == "s3:Replication:OperationMissedThreshold" && aws_s3_bucket_notification.this[0].topic[0].topic_arn == "arn:aws:sns:eu-west-1:111122223333:alerts" && one(aws_s3_bucket_notification.this[0].topic[2].events) == "s3:ObjectRemoved:*" && aws_s3_bucket_notification.this[0].topic[2].topic_arn == "arn:aws:sns:eu-west-1:111122223333:t"
    error_message = "Topics get their own events and the alerts that are on."
  }

  assert {
    condition     = length(aws_s3_bucket_notification.this[0].lambda_function) == 2 && aws_s3_bucket_notification.this[0].lambda_function[0].lambda_function_arn == "arn:aws:lambda:eu-west-1:111122223333:function:resize:live" && aws_s3_bucket_notification.this[0].lambda_function[0].filter_prefix == "p/"
    error_message = "Functions get their events."
  }

  assert {
    condition     = aws_lambda_permission.this["live"].function_name == "arn:aws:lambda:eu-west-1:111122223333:function:resize" && aws_lambda_permission.this["live"].qualifier == "live" && aws_lambda_permission.this["plain"].qualifier == null && aws_lambda_permission.this["live"].principal == "s3.amazonaws.com" && aws_lambda_permission.this["live"].source_arn == "arn:aws:s3:::mock-bucket" && aws_lambda_permission.this["live"].source_account == "111122223333" && aws_lambda_permission.this["live"].action == "lambda:InvokeFunction" && aws_lambda_permission.this["live"].statement_id == "shop-dev-files-s3-live"
    error_message = "Only this bucket of this account may call the functions."
  }

  assert {
    condition     = length(aws_s3_bucket_replication_configuration.this[0].rule) == 2 && aws_s3_bucket_replication_configuration.this[0].rule[0].id == "dr" && aws_s3_bucket_replication_configuration.this[0].rule[0].status == "Enabled" && aws_s3_bucket_replication_configuration.this[0].rule[0].priority == 1 && aws_s3_bucket_replication_configuration.this[0].rule[0].delete_marker_replication[0].status == "Enabled" && aws_s3_bucket_replication_configuration.this[0].rule[0].source_selection_criteria[0].replica_modifications[0].status == "Enabled" && aws_s3_bucket_replication_configuration.this[0].rule[0].source_selection_criteria[0].sse_kms_encrypted_objects[0].status == "Enabled" && aws_s3_bucket_replication_configuration.this[0].rule[0].destination[0].bucket == "arn:aws:s3:::dr-bucket" && aws_s3_bucket_replication_configuration.this[0].rule[0].destination[0].encryption_configuration[0].replica_kms_key_id == "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555" && aws_s3_bucket_replication_configuration.this[0].rule[0].destination[0].account == null && length(aws_s3_bucket_replication_configuration.this[0].rule[0].destination[0].access_control_translation) == 0
    error_message = "A copy in the same account is encrypted with the key of the target and keeps its owner."
  }

  assert {
    condition     = aws_s3_bucket_replication_configuration.this[0].rule[0].destination[0].metrics[0].status == "Enabled" && aws_s3_bucket_replication_configuration.this[0].rule[0].destination[0].metrics[0].event_threshold[0].minutes == 15 && aws_s3_bucket_replication_configuration.this[0].rule[0].destination[0].replication_time[0].status == "Enabled" && aws_s3_bucket_replication_configuration.this[0].rule[0].destination[0].replication_time[0].time[0].minutes == 15
    error_message = "time_control turns on the metrics that it needs."
  }

  assert {
    condition     = aws_s3_bucket_replication_configuration.this[0].rule[1].id == "vault" && aws_s3_bucket_replication_configuration.this[0].rule[1].status == "Disabled" && aws_s3_bucket_replication_configuration.this[0].rule[1].priority == 2 && aws_s3_bucket_replication_configuration.this[0].rule[1].filter[0].and[0].prefix == "legal/" && aws_s3_bucket_replication_configuration.this[0].rule[1].filter[0].and[0].tags["Class"] == "legal" && aws_s3_bucket_replication_configuration.this[0].rule[1].delete_marker_replication[0].status == "Disabled" && length(aws_s3_bucket_replication_configuration.this[0].rule[1].source_selection_criteria[0].replica_modifications) == 0 && aws_s3_bucket_replication_configuration.this[0].rule[1].destination[0].account == "444455556666" && aws_s3_bucket_replication_configuration.this[0].rule[1].destination[0].access_control_translation[0].owner == "Destination" && aws_s3_bucket_replication_configuration.this[0].rule[1].destination[0].storage_class == "GLACIER_IR" && aws_s3_bucket_replication_configuration.this[0].rule[1].destination[0].metrics[0].status == "Enabled" && length(aws_s3_bucket_replication_configuration.this[0].rule[1].destination[0].metrics[0].event_threshold) == 0 && length(aws_s3_bucket_replication_configuration.this[0].rule[1].destination[0].replication_time) == 0
    error_message = "A copy in another account belongs to that account."
  }

  assert {
    condition     = aws_s3_bucket_replication_configuration.this[0].role == "arn:aws:iam::111122223333:role/mocked" && "arn:aws:iam::111122223333:role/${module.replication_role[0].name}" == output.replication_role_arn
    error_message = "The output has the ARN of the role that the module makes."
  }

  assert {
    condition     = aws_backup_selection.this[0].plan_id == "plan-1" && aws_backup_selection.this[0].iam_role_arn == "arn:aws:iam::111122223333:role/backup" && one(aws_backup_selection.this[0].resources) == "arn:aws:s3:::mock-bucket" && aws_backup_selection.this[0].name == "shop-dev-files-s3"
    error_message = "The backup plan gets only this bucket."
  }

  assert {
    condition     = aws_s3_bucket_metric.this[0].name == "EntireBucket" && join(",", keys(output.alarm_arns)) == "bucket_size,client_errors,dr_replication_failed,first_byte_latency,server_errors,vault_replication_failed"
    error_message = "Every alarm exists, and request metrics with them."
  }

  assert {
    condition     = local.alarms["server_errors"].threshold == 0.05 && local.alarms["client_errors"].threshold == 0.25 && local.alarms["first_byte_latency"].threshold == 200 && local.alarms["bucket_size"].threshold == 50 && local.alarms["dr_replication_failed"].threshold == 3 && local.alarms["vault_replication_failed"].threshold == 1
    error_message = "Alarms have their default or own thresholds, and percent becomes a share."
  }

  assert {
    condition     = local.alarms["server_errors"].dimensions == { BucketName = "shop-dev-files-111122223333-eu-west-1-an", FilterId = "EntireBucket" } && local.alarms["dr_replication_failed"].dimensions == { SourceBucket = "shop-dev-files-111122223333-eu-west-1-an", DestinationBucket = "dr-bucket", RuleId = "dr" } && local.alarms["bucket_size"].metric_queries["standard"].dimensions["StorageType"] == "StandardStorage" && length(local.alarms["bucket_size"].metric_queries) == 10
    error_message = "Alarms watch only this bucket and its copies."
  }
}

run "replication_role_permissions" {
  command   = plan
  state_key = "main"

  variables {
    tags                  = { Team = "shop", Name = "ignored" }
    force_destroy         = true
    min_tls_version       = "1.3"
    abac                  = true
    transfer_acceleration = true

    retention = { delete_after_days = 365, delete_old_versions_after_days = 10, keep_old_versions = 5, abort_uploads_after_days = 2 }

    lifecycle_rules = {
      all     = { move_after_days = { INTELLIGENT_TIERING = 0 } }
      prefix  = { prefix = "a/", delete_after_days = 5 }
      tag     = { tags = { Keep = "no" }, delete_after_days = 5 }
      size    = { larger_than_bytes = 1000, move_after_days = { GLACIER = 1 } }
      small   = { smaller_than_bytes = 2000, delete_after_days = 5, enabled = false }
      several = { prefix = "b/", tags = { A = "1", B = "2" }, larger_than_bytes = 10, smaller_than_bytes = 20, move_after_days = { STANDARD_IA = 30, DEEP_ARCHIVE = 90 }, move_old_versions_after_days = { GLACIER_IR = 1 }, delete_after_days = 100, delete_old_versions_after_days = 8, keep_old_versions = 2 }
    }

    archive_tiers = {
      all      = { archive_after_days = 90 }
      pictures = { enabled = false, prefix = "p/", tags = { Kind = "raw" }, archive_after_days = 180, deep_archive_after_days = 730 }
    }

    object_lock = { mode = "COMPLIANCE", years = 1 }

    cors_rules = {
      site = { origins = ["https://www.example.com"], methods = ["GET", "PUT"], headers = ["*"], expose_headers = ["ETag"], max_age_seconds = 60 }
    }

    inventories = {
      weekly = { bucket = { arn = "arn:aws:s3:::lists" } }
      daily  = { enabled = false, prefix = "x/", frequency = "Daily", format = "CSV", old_versions = false, fields = ["ETag"], bucket = { arn = "arn:aws:s3:::other", account_id = "444455556666", prefix = "out", kms_key = { arn = "arn:aws:kms:eu-west-1:444455556666:key/33333333-2222-4333-8444-555555555555" } } }
    }

    access_logs = { create = true, retention_in_days = 7, bucket = { name = "log-bucket", prefix = "logs/" } }

    notifications = {
      eventbridge = true
      queues      = { q = { arn = "arn:aws:sqs:eu-west-1:111122223333:q", prefix = "in/", suffix = ".csv" } }
      topics      = { t = { arn = "arn:aws:sns:eu-west-1:111122223333:t", events = ["s3:ObjectRemoved:*"] } }
      functions = {
        plain = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:plain", events = ["s3:ObjectTagging:Put"] }
        live  = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:resize:live", events = ["s3:ObjectTagging:Delete"], prefix = "p/" }
      }
    }

    replication = {
      dr    = { bucket_arn = "arn:aws:s3:::dr-bucket", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", delete_markers = true, time_control = true, two_way = true }
      vault = { bucket_arn = "arn:aws:s3:::vault-bucket", kms_key_arn = "arn:aws:kms:eu-west-1:444455556666:key/33333333-2222-4333-8444-555555555555", account_id = "444455556666", prefix = "legal/", tags = { Class = "legal" }, storage_class = "GLACIER_IR", metrics = true, enabled = false }
    }

    replication_role = { managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }

    backup = { plan_id = "plan-1", role_arn = "arn:aws:iam::111122223333:role/backup" }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", thresholds = { first_byte_latency = 200, bucket_size = 50, dr_replication_failed = 3 } }
    alerts = {
      failed = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }
      late   = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["replication_late"] }
      paused = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", enabled = false }
    }
  }

  assert {
    condition     = join(",", keys(local.replication_statements)) == "ChangeOwner,DecryptSource,EncryptTargetDr,EncryptTargetVault,ReadBucket,ReadFiles,WriteFiles"
    error_message = "The role has only the statements that it needs."
  }

  assert {
    condition     = local.replication_statements["ReadBucket"].actions == ["s3:GetReplicationConfiguration", "s3:ListBucket"] && local.replication_statements["ReadBucket"].resources == ["arn:aws:s3:::mock-bucket"] && contains(local.replication_statements["ReadFiles"].actions, "s3:GetObjectRetention") && local.replication_statements["ReadFiles"].resources == ["arn:aws:s3:::mock-bucket/*"]
    error_message = "The role reads this bucket, and locks with object_lock."
  }

  assert {
    condition     = join(",", local.replication_statements["WriteFiles"].resources) == "arn:aws:s3:::dr-bucket/*,arn:aws:s3:::vault-bucket/legal/*" && join(",", local.replication_statements["ChangeOwner"].resources) == "arn:aws:s3:::vault-bucket/*"
    error_message = "The role writes only to the targets and their prefix."
  }

  assert {
    condition     = local.replication_statements["DecryptSource"].resources == ["arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"] && local.replication_statements["DecryptSource"].conditions[0].values == ["s3.eu-west-1.amazonaws.com"] && local.replication_statements["DecryptSource"].conditions[1].values == ["arn:aws:s3:::mock-bucket", "arn:aws:s3:::mock-bucket/*"]
    error_message = "The role uses the key of the bucket only through S3 in its Region."
  }

  assert {
    condition     = local.replication_statements["EncryptTargetDr"].resources == ["arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555"] && local.replication_statements["EncryptTargetDr"].conditions[0].values == ["s3.eu-central-1.amazonaws.com"] && local.replication_statements["EncryptTargetDr"].conditions[1].values == ["arn:aws:s3:::dr-bucket", "arn:aws:s3:::dr-bucket/*"]
    error_message = "The role uses the key of the target only through S3 in the Region of the target."
  }
}

run "everything_off_again" {
  command   = apply
  state_key = "main"

  assert {
    condition     = length(aws_s3_bucket_object_lock_configuration.this) + length(aws_s3_bucket_replication_configuration.this) + length(aws_s3_bucket_notification.this) + length(aws_s3_bucket_logging.this) + length(aws_s3_bucket_metric.this) + length(aws_s3_bucket_cors_configuration.this) + length(aws_s3_bucket_intelligent_tiering_configuration.this) + length(aws_s3_bucket_inventory.this) + length(aws_s3_bucket_accelerate_configuration.this) + length(aws_s3_bucket_abac.this) + length(aws_s3_access_point.this) + length(aws_s3control_access_point_policy.this) + length(aws_lambda_permission.this) + length(aws_backup_selection.this) + length(aws_cloudwatch_log_delivery_source.access_logs) + length(aws_cloudwatch_log_delivery_destination.access_logs) + length(aws_cloudwatch_log_delivery.access_logs) + length(module.access_log_group) + length(module.replication_role) + length(output.alarm_arns) + length(output.access_point_arns) == 0
    error_message = "Everything that is optional is off."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this[0].rule) == 1 && aws_s3_bucket.this.bucket == "shop-dev-files-111122223333-eu-west-1-an"
    error_message = "The bucket stays and only the default rule is left."
  }
}

run "null_is_the_same_as_not_set" {
  command   = apply
  state_key = "null"

  variables {
    tags                  = null
    bucket_name           = null
    bucket_namespace      = null
    force_destroy         = null
    encryption            = null
    min_tls_version       = null
    versioning            = null
    retention             = { delete_after_days = null, delete_old_versions_after_days = null, keep_old_versions = null, abort_uploads_after_days = null }
    lifecycle_rules       = null
    archive_tiers         = null
    object_lock           = null
    public_read           = null
    log_delivery          = null
    log_source_accounts   = null
    policy_statements     = null
    access_points         = null
    access_point_accounts = null
    cors_rules            = null
    replication           = null
    replication_role      = { role = null, managed_policy_arns = null, permissions_boundary_arn = null }
    replication_sources   = null
    notifications         = { eventbridge = null, queues = null, topics = null, functions = null }
    access_logs           = { create = null, retention_in_days = null, bucket = null }
    inventories           = null
    transfer_acceleration = null
    abac                  = null
    backup                = null
    alarms                = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts                = null
  }

  assert {
    condition     = aws_s3_bucket.this.bucket == "shop-dev-files-111122223333-eu-west-1-an" && aws_s3_bucket.this.bucket_namespace == "account-regional" && !aws_s3_bucket.this.force_destroy
    error_message = "The name ends in the account and Region, and files are not deleted with the bucket."
  }

  assert {
    condition     = aws_s3_bucket.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-files", ManagedBy = "Terraform" })
    error_message = "The bucket has the four governance tags."
  }

  assert {
    condition     = aws_s3_bucket_ownership_controls.this.rule[0].object_ownership == "BucketOwnerEnforced"
    error_message = "ACLs are off."
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.this.block_public_acls && aws_s3_bucket_public_access_block.this.ignore_public_acls && aws_s3_bucket_public_access_block.this.block_public_policy && aws_s3_bucket_public_access_block.this.restrict_public_buckets
    error_message = "Public access is off."
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "Versioning is on."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "aws:kms" && one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].kms_master_key_id == "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555" && one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled && join(",", one(aws_s3_bucket_server_side_encryption_configuration.this.rule).blocked_encryption_types) == "SSE-C"
    error_message = "Files are encrypted with your key and a bucket key, and SSE-C is blocked."
  }

  assert {
    condition     = join(",", jsondecode(aws_s3_bucket_policy.this.policy).Statement[*].Sid) == "HttpsOnly,MinimumTlsVersion" && alltrue([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s.Effect == "Deny" && s.Principal == "*" && s.Action == "s3:*" && join(",", s.Resource) == "arn:aws:s3:::mock-bucket,arn:aws:s3:::mock-bucket/*"])
    error_message = "The default policy has only the two TLS rules, for the bucket and all files."
  }

  assert {
    condition     = jsondecode(aws_s3_bucket_policy.this.policy).Statement[0].Condition.Bool["aws:SecureTransport"] == "false" && jsondecode(aws_s3_bucket_policy.this.policy).Statement[1].Condition.NumericLessThan["s3:TlsVersion"] == "1.2"
    error_message = "HTTP and TLS below 1.2 are refused."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this[0].rule) == 1 && aws_s3_bucket_lifecycle_configuration.this[0].rule[0].id == "retention" && aws_s3_bucket_lifecycle_configuration.this[0].rule[0].status == "Enabled" && aws_s3_bucket_lifecycle_configuration.this[0].rule[0].noncurrent_version_expiration[0].noncurrent_days == 30 && aws_s3_bucket_lifecycle_configuration.this[0].rule[0].abort_incomplete_multipart_upload[0].days_after_initiation == 7 && aws_s3_bucket_lifecycle_configuration.this[0].rule[0].expiration[0].expired_object_delete_marker && coalesce(aws_s3_bucket_lifecycle_configuration.this[0].rule[0].expiration[0].days, 0) == 0
    error_message = "Old versions go after 30 days, unfinished uploads after 7, and files stay."
  }

  assert {
    condition     = length(aws_s3_bucket_object_lock_configuration.this) + length(aws_s3_bucket_replication_configuration.this) + length(aws_s3_bucket_notification.this) + length(aws_s3_bucket_logging.this) + length(aws_s3_bucket_metric.this) + length(aws_s3_bucket_cors_configuration.this) + length(aws_s3_bucket_intelligent_tiering_configuration.this) + length(aws_s3_bucket_inventory.this) + length(aws_s3_bucket_accelerate_configuration.this) + length(aws_s3_bucket_abac.this) + length(aws_s3_access_point.this) + length(aws_s3control_access_point_policy.this) + length(aws_lambda_permission.this) + length(aws_backup_selection.this) + length(aws_cloudwatch_log_delivery_source.access_logs) + length(aws_cloudwatch_log_delivery_destination.access_logs) + length(aws_cloudwatch_log_delivery.access_logs) + length(module.access_log_group) + length(module.replication_role) + length(output.alarm_arns) + length(output.access_point_arns) == 0
    error_message = "Everything that is optional is off."
  }
}

run "every_retention_field" {
  command   = apply
  state_key = "retention"

  variables {
    retention = { delete_after_days = 365, delete_old_versions_after_days = 10, keep_old_versions = 5, abort_uploads_after_days = 2 }
  }

  assert {
    condition     = one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "retention"]).expiration[0].days == 365 && !coalesce(one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "retention"]).expiration[0].expired_object_delete_marker, false) && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "retention"]).noncurrent_version_expiration[0].noncurrent_days == 10 && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "retention"]).noncurrent_version_expiration[0].newer_noncurrent_versions == 5 && one([for r in aws_s3_bucket_lifecycle_configuration.this[0].rule : r if r.id == "retention"]).abort_incomplete_multipart_upload[0].days_after_initiation == 2
    error_message = "Every field of retention reaches its rule."
  }
}

run "retention_off_and_versions_paused" {
  command   = apply
  state_key = "other"

  variables {
    versioning  = false
    encryption  = "aws_key"
    kms_key_arn = null
    retention   = { delete_old_versions_after_days = 0, abort_uploads_after_days = 0 }
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this) == 0
    error_message = "Without a rule there is no lifecycle configuration."
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Suspended"
    error_message = "versioning = false pauses versions."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256" && !one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled && length(data.aws_kms_key.this) == 0
    error_message = "aws_key is SSE-S3 and needs no key."
  }
}

run "global_name" {
  command = plan

  variables {
    bucket_namespace = "global"
    bucket_name      = "aws-waf-logs-shop"
  }

  assert {
    condition     = aws_s3_bucket.this.bucket == "aws-waf-logs-shop" && aws_s3_bucket.this.bucket_namespace == "global" && aws_s3_bucket.this.tags["Name"] == "shop-dev-files"
    error_message = "With global, bucket_name is the whole name."
  }
}

run "own_name_in_account_namespace" {
  command = plan

  variables {
    bucket_name = "aws-waf-logs-shop"
  }

  assert {
    condition     = aws_s3_bucket.this.bucket == "aws-waf-logs-shop-111122223333-eu-west-1-an"
    error_message = "The account and Region follow an own name."
  }
}

run "longest_name" {
  command = plan

  variables {
    application = "a"
    bucket_name = "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn"
  }

  assert {
    condition     = length(aws_s3_bucket.this.bucket) == 63
    error_message = "63 characters are allowed."
  }
}

run "name_too_long" {
  command = plan

  variables {
    bucket_name = "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn"
  }

  expect_failures = [aws_s3_bucket.this]
}

run "name_too_short" {
  command = plan

  variables {
    bucket_namespace = "global"
    bucket_name      = "ab"
  }

  expect_failures = [aws_s3_bucket.this]
}

run "no_account_namespace_in_bahrain" {
  command = plan

  providers = { aws = aws.bahrain }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  expect_failures = [aws_s3_bucket.this]
}

run "global_name_in_bahrain" {
  command = plan

  providers = { aws = aws.bahrain }

  variables {
    encryption       = "aws_key"
    kms_key_arn      = null
    bucket_namespace = "global"
  }

  assert {
    condition     = aws_s3_bucket.this.bucket == "shop-dev-files"
    error_message = "global works there."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  providers = { aws = aws.china }

  variables {
    kms_key_arn   = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-2222-4333-8444-555555555555"
    log_delivery  = ["nlb"]
    access_points = { app = {} }
    replication   = { dr = { bucket_arn = "arn:aws-cn:s3:::dr-bucket", kms_key_arn = "arn:aws-cn:kms:cn-northwest-1:111122223333:key/22222222-2222-4333-8444-555555555555" } }
  }

  assert {
    condition     = output.replication_role_arn == "arn:aws-cn:iam::111122223333:role/shop-dev-files-s3-replication-cn-north-1"
    error_message = "ARNs use the partition."
  }

  assert {
    condition     = local.replication_statements["DecryptSource"].conditions[0].values == ["s3.cn-north-1.amazonaws.com.cn"] && local.replication_statements["EncryptTargetDr"].conditions[0].values == ["s3.cn-northwest-1.amazonaws.com.cn"]
    error_message = "The service name uses the suffix of the partition."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "LogDeliveryWrite"]).Condition.ArnLike["aws:SourceArn"] == ["arn:aws-cn:logs:*:111122223333:*"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AccessPoints"]).Condition.StringEquals["s3:DataAccessPointArn"] == ["arn:aws-cn:s3:cn-north-1:111122223333:accesspoint/shop-dev-files-app"]
    error_message = "The policy uses the partition."
  }
}

run "public_read" {
  command   = apply
  state_key = "other"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    public_read = { paths = ["public/*", "logo.png"] }
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.this.block_public_acls && aws_s3_bucket_public_access_block.this.ignore_public_acls && !aws_s3_bucket_public_access_block.this.block_public_policy && !aws_s3_bucket_public_access_block.this.restrict_public_buckets
    error_message = "Only the two policy settings go off."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "PublicRead"]).Effect == "Allow" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "PublicRead"]).Principal == "*" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "PublicRead"]).Action == "s3:GetObject" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "PublicRead"]).Resource == ["arn:aws:s3:::mock-bucket/public/*", "arn:aws:s3:::mock-bucket/logo.png"]
    error_message = "Everybody may read the paths, and nothing else."
  }
}

run "public_read_everything" {
  command   = apply
  state_key = "other"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    public_read = {}
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "PublicRead"]).Resource == ["arn:aws:s3:::mock-bucket/*"]
    error_message = "All files are public without paths."
  }
}

run "private_again" {
  command   = apply
  state_key = "other"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.this.block_public_policy && aws_s3_bucket_public_access_block.this.restrict_public_buckets
    error_message = "All four settings are on again."
  }

  assert {
    condition     = length(jsondecode(aws_s3_bucket_policy.this.policy).Statement) == 2
    error_message = "The public statement is gone."
  }
}

run "log_delivery" {
  command   = apply
  state_key = "other"

  variables {
    encryption          = "aws_key"
    kms_key_arn         = null
    log_delivery        = ["alb", "cloudfront", "cloudtrail", "cloudwatch_delivery", "config", "global_accelerator", "network_firewall", "nlb", "route53_resolver", "s3_access_logs", "s3_inventory", "vpc_flow_logs", "waf"]
    log_source_accounts = ["444455556666"]
  }

  assert {
    condition     = join(",", sort(jsondecode(aws_s3_bucket_policy.this.policy).Statement[*].Sid)) == "AlbLogs,CloudTrailCheck,CloudTrailWrite,ConfigCheck,ConfigWrite,HttpsOnly,LogDeliveryCheck,LogDeliveryWrite,MinimumTlsVersion,S3AccessLogs,S3Inventory"
    error_message = "Services with the same sender share their statements."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AlbLogs"]).Principal.Service == "logdelivery.elasticloadbalancing.amazonaws.com" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AlbLogs"]).Action == "s3:PutObject" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AlbLogs"]).Resource == ["arn:aws:s3:::mock-bucket/*AWSLogs/111122223333/*", "arn:aws:s3:::mock-bucket/*AWSLogs/444455556666/*"] && toset(one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AlbLogs"]).Condition.ArnLike["aws:SourceArn"]) == toset(["arn:aws:elasticloadbalancing:*:111122223333:loadbalancer/*", "arn:aws:elasticloadbalancing:*:444455556666:loadbalancer/*"])
    error_message = "ALB logs must come from load balancers of the named accounts."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "S3AccessLogs"]).Principal.Service == "logging.s3.amazonaws.com" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "S3AccessLogs"]).Condition == { StringEquals = { "aws:SourceAccount" = ["111122223333"] }, ArnLike = { "aws:SourceArn" = ["arn:aws:s3:::*"] } }
    error_message = "S3 access logs come only from this account."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "LogDeliveryCheck"]).Principal.Service == "delivery.logs.amazonaws.com" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "LogDeliveryCheck"]).Action == "s3:GetBucketAcl" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "LogDeliveryCheck"]).Resource == ["arn:aws:s3:::mock-bucket"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "LogDeliveryCheck"]).Condition.StringEquals["aws:SourceAccount"] == ["111122223333", "444455556666"]
    error_message = "Log delivery may check the bucket."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "LogDeliveryWrite"]).Action == "s3:PutObject" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "LogDeliveryWrite"]).Resource == ["arn:aws:s3:::mock-bucket/*"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "LogDeliveryWrite"]).Condition.StringEquals["s3:x-amz-acl"] == "bucket-owner-full-control" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "LogDeliveryWrite"]).Condition.StringEquals["aws:SourceAccount"] == ["111122223333", "444455556666"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "LogDeliveryWrite"]).Condition.ArnLike["aws:SourceArn"] == ["arn:aws:logs:*:111122223333:*", "arn:aws:logs:*:444455556666:*"]
    error_message = "Log delivery writes only for the named accounts."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "CloudTrailCheck"]).Principal.Service == "cloudtrail.amazonaws.com" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "CloudTrailCheck"]).Action == "s3:GetBucketAcl" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "CloudTrailWrite"]).Resource == ["arn:aws:s3:::mock-bucket/*AWSLogs/111122223333/*", "arn:aws:s3:::mock-bucket/*AWSLogs/444455556666/*"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "CloudTrailWrite"]).Condition.StringEquals["s3:x-amz-acl"] == "bucket-owner-full-control" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "CloudTrailWrite"]).Condition.ArnLike["aws:SourceArn"] == ["arn:aws:cloudtrail:*:111122223333:trail/*", "arn:aws:cloudtrail:*:444455556666:trail/*"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "CloudTrailCheck"]).Condition.ArnLike == one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "CloudTrailWrite"]).Condition.ArnLike
    error_message = "CloudTrail writes only for trails of the named accounts."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ConfigCheck"]).Action == ["s3:GetBucketAcl", "s3:ListBucket"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ConfigCheck"]).Principal.Service == "config.amazonaws.com" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ConfigCheck"]).Condition.StringEquals["aws:SourceAccount"] == ["111122223333", "444455556666"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ConfigWrite"]).Resource[0] == "arn:aws:s3:::mock-bucket/*AWSLogs/111122223333/Config/*" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ConfigWrite"]).Condition.StringEquals["s3:x-amz-acl"] == "bucket-owner-full-control" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ConfigWrite"]).Condition.StringEquals["aws:SourceAccount"] == ["111122223333", "444455556666"]
    error_message = "Config writes only for the named accounts."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "S3Inventory"]).Principal.Service == "s3.amazonaws.com" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "S3Inventory"]).Action == "s3:PutObject" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "S3Inventory"]).Condition.StringEquals["s3:x-amz-acl"] == "bucket-owner-full-control" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "S3Inventory"]).Condition.StringEquals["aws:SourceAccount"] == ["111122223333", "444455556666"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "S3Inventory"]).Condition.ArnLike["aws:SourceArn"] == ["arn:aws:s3:::*"]
    error_message = "Inventories come only from the named accounts."
  }
}

run "log_delivery_with_own_key" {
  command   = apply
  state_key = "other"

  variables {
    log_delivery = ["cloudtrail"]
  }

  assert {
    condition     = join(",", jsondecode(aws_s3_bucket_policy.this.policy).Statement[*].Sid) == "HttpsOnly,MinimumTlsVersion,CloudTrailCheck,CloudTrailWrite" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "CloudTrailCheck"]).Condition.ArnLike["aws:SourceArn"] == ["arn:aws:cloudtrail:*:111122223333:trail/*"]
    error_message = "Only the chosen service gets in, from this account."
  }
}

run "policy_statements" {
  command   = apply
  state_key = "other"

  variables {
    policy_statements = {
      Org = {
        actions    = ["s3:GetObject", "s3:ListBucket"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
        conditions = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }]
      }
      CloudFront = {
        actions           = ["s3:GetObject"]
        resource_suffixes = ["/web/*"]
        principals        = [{ type = "Service", identifiers = ["cloudfront.amazonaws.com"] }]
        conditions = [
          { test = "StringEquals", variable = "aws:SourceArn", values = ["arn:aws:cloudfront::111122223333:distribution/E1"] },
          { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
        ]
      }
      NoDelete = {
        effect            = "Deny"
        actions           = ["s3:DeleteBucket"]
        resource_suffixes = [""]
        principals        = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/a"] }, { type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/b"] }]
      }
    }
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "Org"]).Effect == "Allow" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "Org"]).Principal.AWS == ["*"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "Org"]).Resource == ["arn:aws:s3:::mock-bucket", "arn:aws:s3:::mock-bucket/*"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "Org"]).Condition == { StringEquals = { "aws:PrincipalOrgID" = ["o-a1b2c3d4e5"] } }
    error_message = "Everybody in the organization can be let in, for the bucket and all files."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "CloudFront"]).Principal == { Service = ["cloudfront.amazonaws.com"] } && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "CloudFront"]).Resource == ["arn:aws:s3:::mock-bucket/web/*"] && length(one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "CloudFront"]).Condition.StringEquals) == 2
    error_message = "Conditions with the same test are combined."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "NoDelete"]).Effect == "Deny" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "NoDelete"]).Resource == ["arn:aws:s3:::mock-bucket"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "NoDelete"]).Principal.AWS == ["arn:aws:iam::111122223333:role/a", "arn:aws:iam::111122223333:role/b"] && !contains(keys(one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "NoDelete"])), "Condition")
    error_message = "A Deny and several principals work."
  }

  assert {
    condition     = aws_s3_bucket_public_access_block.this.block_public_policy
    error_message = "Statements never open the public access block."
  }
}

run "access_points" {
  command   = apply
  state_key = "other"

  variables {
    access_points = {
      empty = {}
      reports = {
        vpc = { id = "vpc-0123456789abcdef0" }
        allow = {
          analysts  = { principal_arns = ["arn:aws:iam::111122223333:role/analyst"], prefix = "reports/" }
          night-job = { principal_arns = ["arn:aws:iam::111122223333:role/job"], access = "write" }
          admins    = { principal_arns = ["arn:aws:iam::444455556666:root"], access = "read_write" }
        }
        policy_statements = {
          Tags = {
            actions    = ["s3:GetObjectTagging"]
            principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/tagger"] }]
            conditions = [{ test = "Bool", variable = "aws:MultiFactorAuthPresent", values = ["true"] }]
          }
        }
      }
    }
    access_point_accounts = {
      science = { account_id = "444455556666", access = "read_write", prefix = "science/" }
      drop-in = { account_id = "777788889999", access = "write" }
      all     = { account_id = "777788889999" }
    }
  }

  assert {
    condition     = aws_s3_access_point.this["reports"].name == "shop-dev-files-reports" && aws_s3_access_point.this["reports"].vpc_configuration[0].vpc_id == "vpc-0123456789abcdef0" && length(aws_s3_access_point.this["empty"].vpc_configuration) == 0 && aws_s3_access_point.this["reports"].tags["Name"] == "shop-dev-files-reports"
    error_message = "Access points are named after the bucket, and vpc limits them to a network."
  }

  assert {
    condition     = alltrue([for p in aws_s3_access_point.this : p.public_access_block_configuration[0].block_public_acls && p.public_access_block_configuration[0].block_public_policy && p.public_access_block_configuration[0].ignore_public_acls && p.public_access_block_configuration[0].restrict_public_buckets])
    error_message = "Public access is always off."
  }

  assert {
    condition     = join(",", keys(aws_s3control_access_point_policy.this)) == "reports" && join(",", keys(output.access_point_arns)) == "empty,reports"
    error_message = "An access point without rules has no policy."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AccessPoints"]).Principal.AWS == "*" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AccessPoints"]).Action == "s3:*" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AccessPoints"]).Condition == { StringEquals = { "s3:DataAccessPointArn" = ["arn:aws:s3:eu-west-1:111122223333:accesspoint/shop-dev-files-empty", "arn:aws:s3:eu-west-1:111122223333:accesspoint/shop-dev-files-reports"] } }
    error_message = "The bucket trusts exactly the access points of this call."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "FilesAnalysts"]).Resource == ["arn:aws:s3:eu-west-1:111122223333:accesspoint/shop-dev-files-reports/object/reports/*"] && one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "FilesAnalysts"]).Action == ["s3:GetObject", "s3:GetObjectVersion"] && one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "FilesAnalysts"]).Principal.AWS == ["arn:aws:iam::111122223333:role/analyst"] && one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "ListAnalysts"]).Resource == ["arn:aws:s3:eu-west-1:111122223333:accesspoint/shop-dev-files-reports"] && one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "ListAnalysts"]).Condition.StringLike["s3:prefix"] == "reports/*"
    error_message = "read gives files and the list below the prefix."
  }

  assert {
    condition     = !contains(jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement[*].Sid, "ListNightJob") && !contains(one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "FilesNightJob"]).Action, "s3:GetObject") && contains(one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "FilesNightJob"]).Action, "s3:PutObject") && contains(one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "FilesAdmins"]).Action, "s3:GetObject") && contains(one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "FilesAdmins"]).Action, "s3:DeleteObject") && !contains(keys(one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "ListAdmins"])), "Condition")
    error_message = "write gives no reading, and read_write gives both."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "Tags"]).Resource == ["arn:aws:s3:eu-west-1:111122223333:accesspoint/shop-dev-files-reports", "arn:aws:s3:eu-west-1:111122223333:accesspoint/shop-dev-files-reports/object/*"] && one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "Tags"]).Condition.Bool["aws:MultiFactorAuthPresent"] == ["true"] && one([for s in jsondecode(aws_s3control_access_point_policy.this["reports"].policy).Statement : s if s.Sid == "Tags"]).Principal.AWS == ["arn:aws:iam::111122223333:role/tagger"]
    error_message = "Own statements get the ARNs of the access point."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AccessPointFilesScience"]).Condition.StringEquals["s3:DataAccessPointAccount"] == "444455556666" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AccessPointFilesScience"]).Resource == ["arn:aws:s3:::mock-bucket/science/*"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AccessPointListScience"]).Condition.StringLike["s3:prefix"] == "science/*" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AccessPointFilesScience"]).Principal.AWS == "*"
    error_message = "Another account gets in only through its access points and below its prefix."
  }

  assert {
    condition     = !contains(jsondecode(aws_s3_bucket_policy.this.policy).Statement[*].Sid, "AccessPointListDropIn") && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AccessPointFilesDropIn"]).Resource == ["arn:aws:s3:::mock-bucket/*"] && !contains(one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AccessPointFilesDropIn"]).Action, "s3:GetObject") && !contains(keys(one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AccessPointListAll"]).Condition), "StringLike") && !contains(one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "AccessPointFilesAll"]).Action, "s3:PutObject")
    error_message = "access decides what the other account may do."
  }
}

run "replication_sources" {
  command   = apply
  state_key = "other"

  variables {
    replication_sources = { shop-app = { role_arn = "arn:aws:iam::444455556666:role/shop-replication" } }
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ReplicaFilesShopApp"]).Principal.AWS == "arn:aws:iam::444455556666:root" && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ReplicaFilesShopApp"]).Condition == { ArnEquals = { "aws:PrincipalArn" = "arn:aws:iam::444455556666:role/shop-replication" } } && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ReplicaFilesShopApp"]).Action == ["s3:ReplicateObject", "s3:ReplicateDelete", "s3:ReplicateTags", "s3:ReplicateObjectAnnotation", "s3:ObjectOwnerOverrideToBucketOwner"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ReplicaFilesShopApp"]).Resource == ["arn:aws:s3:::mock-bucket/*"]
    error_message = "Only the role of the source may write copies."
  }

  assert {
    condition     = one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ReplicaBucketShopApp"]).Action == ["s3:GetBucketVersioning", "s3:ListBucket"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ReplicaBucketShopApp"]).Resource == ["arn:aws:s3:::mock-bucket"] && one([for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement : s if s.Sid == "ReplicaBucketShopApp"]).Condition.ArnEquals["aws:PrincipalArn"] == "arn:aws:iam::444455556666:role/shop-replication"
    error_message = "The role may look at the bucket."
  }
}

run "simple_replication" {
  command   = apply
  state_key = "other"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null

    replication = {
      a = { bucket_arn = "arn:aws:s3:::a-bucket", tags = { K = "v" }, priority = 20 }
      b = { bucket_arn = "arn:aws:s3:::b-bucket", prefix = "b/", priority = 10, two_way = true }
      c = { bucket_arn = "arn:aws:s3:::c-bucket", tags = { K = "v", L = "w" }, priority = 30 }
    }
    replication_role = { role = { arn = "arn:aws:iam::111122223333:role/own" } }
    alarms           = { create = true }
  }

  assert {
    condition     = aws_s3_bucket_replication_configuration.this[0].rule[0].filter[0].tag[0].key == "K" && aws_s3_bucket_replication_configuration.this[0].rule[0].filter[0].tag[0].value == "v" && aws_s3_bucket_replication_configuration.this[0].rule[1].filter[0].prefix == "b/" && length(aws_s3_bucket_replication_configuration.this[0].rule[2].filter[0].and[0].tags) == 2 && aws_s3_bucket_replication_configuration.this[0].rule[2].filter[0].and[0].prefix == null
    error_message = "One tag, one prefix and several tags are filters."
  }

  assert {
    condition     = aws_s3_bucket_replication_configuration.this[0].rule[0].priority == 20 && aws_s3_bucket_replication_configuration.this[0].rule[1].priority == 10 && aws_s3_bucket_replication_configuration.this[0].rule[2].priority == 30
    error_message = "Own priorities are used."
  }

  assert {
    condition     = length(aws_s3_bucket_replication_configuration.this[0].rule[0].source_selection_criteria) == 0 && length(aws_s3_bucket_replication_configuration.this[0].rule[0].destination[0].encryption_configuration) == 0 && length(aws_s3_bucket_replication_configuration.this[0].rule[1].source_selection_criteria[0].sse_kms_encrypted_objects) == 0 && length(aws_s3_bucket_replication_configuration.this[0].rule[1].source_selection_criteria[0].replica_modifications) == 1
    error_message = "Without a key there are no key settings."
  }

  assert {
    condition     = length(aws_s3_bucket_replication_configuration.this[0].rule[0].destination[0].metrics) + length(aws_s3_bucket_replication_configuration.this[0].rule[0].destination[0].replication_time) == 0 && aws_s3_bucket_replication_configuration.this[0].rule[0].destination[0].storage_class == null
    error_message = "Paid settings are off."
  }

  assert {
    condition     = aws_s3_bucket_replication_configuration.this[0].role == "arn:aws:iam::111122223333:role/own" && length(module.replication_role) == 0 && output.replication_role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "Your own role is used, and the module makes none."
  }

  assert {
    condition     = join(",", keys(local.replication_statements)) == "ReadBucket,ReadFiles,WriteFiles" && !contains(local.replication_statements["ReadFiles"].actions, "s3:GetObjectRetention")
    error_message = "Without keys, locks and other accounts the role needs less."
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "client_errors,server_errors"
    error_message = "There is no replication alarm without metrics."
  }
}

run "long_names" {
  command   = apply
  state_key = "long"

  variables {
    name        = "warehouse-exports-and-imports-of-partners"
    bucket_name = "short"
    backup      = { plan_id = "p", role_arn = "arn:aws:iam::111122223333:role/backup" }
    access_logs = { create = true }
    replication = { dr = { bucket_arn = "arn:aws:s3:::dr-bucket", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555" } }
  }

  assert {
    condition     = length(aws_backup_selection.this[0].name) == 50 && length(aws_cloudwatch_log_delivery_source.access_logs[0].name) <= 60 && aws_cloudwatch_log_delivery_destination.access_logs[0].name == aws_cloudwatch_log_delivery_source.access_logs[0].name
    error_message = "Long names are shortened with a hash."
  }

  assert {
    condition     = length(split("/", output.replication_role_arn)[1]) == 64 && output.replication_role_arn == "arn:aws:iam::111122223333:role/${module.replication_role[0].name}"
    error_message = "The output has the shortened name of the role."
  }

  assert {
    condition     = aws_s3_bucket_notification.this[0].eventbridge && length(aws_s3_bucket_notification.this[0].queue) == 0
    error_message = "A backup turns on EventBridge."
  }
}

run "log_delivery_waits_for_its_source" {
  command   = apply
  state_key = "log_delivery"

  variables {
    access_logs = { create = true }
  }

  override_resource {
    target = aws_cloudwatch_log_delivery_source.access_logs[0]
    values = { arn = "arn:aws:logs:eu-west-1:111122223333:delivery-source:name-of-aws" }
  }

  assert {
    condition     = aws_cloudwatch_log_delivery.access_logs[0].delivery_source_name == "name-of-aws"
    error_message = "The name must come from the ARN, which is unknown while the source is replaced. Otherwise the delivery stays and AWS refuses to delete the source."
  }
}

run "every_inventory_field" {
  command = plan

  variables {
    inventories = {
      all = {
        fields = [
          "Size", "LastModifiedDate", "StorageClass", "ETag", "IsMultipartUploaded", "ReplicationStatus", "EncryptionStatus", "ObjectLockRetainUntilDate", "ObjectLockMode",
          "ObjectLockLegalHoldStatus", "ObjectLockEventHoldStatus", "ObjectLockEventHoldDuration", "IntelligentTieringAccessTier", "IntelligentTieringReferenceDate", "BucketKeyStatus",
          "ChecksumAlgorithm", "ObjectAccessControlList", "ObjectOwner", "LifecycleExpirationDate",
        ]
        bucket = { arn = "arn:aws:s3:::lists" }
      }
    }
  }

  assert {
    condition     = length(aws_s3_bucket_inventory.this["all"].optional_fields) == 19
    error_message = "An inventory takes each column that AWS has."
  }
}

run "object_lock_without_default" {
  command = plan

  variables {
    object_lock = {}
  }

  assert {
    condition     = length(aws_s3_bucket_object_lock_configuration.this) == 1 && length(aws_s3_bucket_object_lock_configuration.this[0].rule) == 0
    error_message = "{} turns Object Lock on without a time."
  }
}

run "object_lock_event_hold" {
  command = plan

  variables {
    object_lock = { mode = "GOVERNANCE", event_hold = { years = 7 } }
  }

  assert {
    condition     = aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].default_event_hold[0].years == 7 && aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].default_event_hold[0].days == null && aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].days == null && aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].years == null && aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].mode == "GOVERNANCE"
    error_message = "A file must stay locked until it is released."
  }
}

run "object_lock_event_hold_with_days" {
  command = plan

  variables {
    object_lock = { mode = "COMPLIANCE", years = 1, event_hold = { days = 365 } }
  }

  assert {
    condition     = aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].default_event_hold[0].days == 365 && aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].years == 1
    error_message = "Both times must reach the bucket."
  }
}

run "object_lock_without_event_hold" {
  command = plan

  variables {
    object_lock = { mode = "GOVERNANCE", days = 1 }
  }

  assert {
    condition     = length(aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].default_event_hold) == 0
    error_message = "Without event_hold files have a fixed time."
  }
}

run "refuses_event_hold_without_mode" {
  command = plan

  variables {
    object_lock = { event_hold = { days = 1 } }
  }

  expect_failures = [var.object_lock]
}

run "refuses_event_hold_without_time" {
  command = plan

  variables {
    object_lock = { mode = "GOVERNANCE", event_hold = {} }
  }

  expect_failures = [var.object_lock]
}

run "refuses_event_hold_with_both" {
  command = plan

  variables {
    object_lock = { mode = "GOVERNANCE", event_hold = { days = 1, years = 1 } }
  }

  expect_failures = [var.object_lock]
}

run "refuses_event_hold_too_long" {
  command = plan

  variables {
    object_lock = { mode = "GOVERNANCE", event_hold = { years = 101 } }
  }

  expect_failures = [var.object_lock]
}

run "refuses_event_hold_above_days" {
  command = plan

  variables {
    object_lock = { mode = "GOVERNANCE", days = 6, event_hold = { days = 7 } }
  }

  expect_failures = [var.object_lock]
}

run "object_lock_days" {
  command = plan

  variables {
    object_lock = { mode = "GOVERNANCE", days = 1 }
  }

  assert {
    condition     = aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].days == 1 && aws_s3_bucket_object_lock_configuration.this[0].rule[0].default_retention[0].mode == "GOVERNANCE"
    error_message = "days work too."
  }
}

run "single_alarms_off" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["server_errors", "first_byte_latency"], thresholds = { client_errors = 50, first_byte_latency = 1 } }
  }

  assert {
    condition     = join(",", keys(local.alarms)) == "client_errors" && local.alarms["client_errors"].threshold == 0.5 && length(aws_s3_bucket_metric.this) == 1
    error_message = "disabled wins over thresholds."
  }
}

run "free_alarm_needs_no_request_metrics" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["server_errors", "client_errors"], thresholds = { bucket_size = 10 } }
  }

  assert {
    condition     = join(",", keys(local.alarms)) == "bucket_size" && length(aws_s3_bucket_metric.this) == 0
    error_message = "Request metrics cost money and exist only for the alarms that need them."
  }
}

run "limits" {
  command = plan

  variables {
    tags          = { "a b" = "c" }
    retention     = { delete_after_days = 1, delete_old_versions_after_days = 1, keep_old_versions = 100, abort_uploads_after_days = 1 }
    archive_tiers = { max = { archive_after_days = 729, deep_archive_after_days = 730 } }
    object_lock   = { mode = "COMPLIANCE", days = 36500 }
    access_logs   = { retention_in_days = 0 }
    alarms        = { thresholds = { server_errors = 100 } }
  }

  assert {
    condition     = length(aws_s3_bucket_intelligent_tiering_configuration.this) == 1
    error_message = "The highest and lowest values are accepted."
  }
}

run "bad_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "bad_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "bad_name" {
  command = plan

  variables {
    name = "files-"
  }

  expect_failures = [var.name]
}

run "too_many_tags" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "bad_tag" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "bucket_name_with_period" {
  command = plan

  variables {
    bucket_name = "www.example.com"
  }

  expect_failures = [var.bucket_name]
}

run "reserved_bucket_name" {
  command = plan

  variables {
    bucket_name = "files-an"
  }

  expect_failures = [var.bucket_name]
}

run "bad_namespace" {
  command = plan

  variables {
    bucket_namespace = "account"
  }

  expect_failures = [var.bucket_namespace]
}

run "bad_encryption" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "kms_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/files"
  }

  expect_failures = [var.kms_key_arn]
}

run "missing_key" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "old_tls" {
  command = plan

  variables {
    min_tls_version = "1.1"
  }

  expect_failures = [var.min_tls_version]
}

run "bad_retention" {
  command = plan

  variables {
    retention = { delete_after_days = 0 }
  }

  expect_failures = [var.retention]
}

run "negative_retention" {
  command = plan

  variables {
    retention = { delete_old_versions_after_days = -1 }
  }

  expect_failures = [var.retention]
}

run "keep_old_versions_alone" {
  command = plan

  variables {
    retention = { delete_old_versions_after_days = 0, keep_old_versions = 3 }
  }

  expect_failures = [var.retention]
}

run "lifecycle_label" {
  command = plan

  variables {
    lifecycle_rules = { retention = { delete_after_days = 1 } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "lifecycle_without_action" {
  command = plan

  variables {
    lifecycle_rules = { a = { prefix = "a/" } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "lifecycle_storage_class" {
  command = plan

  variables {
    lifecycle_rules = { a = { move_after_days = { STANDARD = 30 } } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "lifecycle_ia_too_early" {
  command = plan

  variables {
    lifecycle_rules = { a = { move_after_days = { STANDARD_IA = 29 } } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "lifecycle_delete_before_move" {
  command = plan

  variables {
    lifecycle_rules = { a = { move_after_days = { GLACIER = 30 }, delete_after_days = 30 } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "lifecycle_keep_alone" {
  command = plan

  variables {
    lifecycle_rules = { a = { delete_after_days = 1, keep_old_versions = 3 } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "lifecycle_sizes" {
  command = plan

  variables {
    lifecycle_rules = { a = { delete_after_days = 1, larger_than_bytes = 5, smaller_than_bytes = 5 } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "archive_label" {
  command = plan

  variables {
    archive_tiers = { A = { archive_after_days = 90 } }
  }

  expect_failures = [var.archive_tiers]
}

run "archive_too_early" {
  command = plan

  variables {
    archive_tiers = { a = { archive_after_days = 89 } }
  }

  expect_failures = [var.archive_tiers]
}

run "lock_without_versions" {
  command = plan

  variables {
    versioning  = false
    object_lock = {}
  }

  expect_failures = [var.object_lock]
}

run "lock_mode" {
  command = plan

  variables {
    object_lock = { mode = "LEGAL", days = 1 }
  }

  expect_failures = [var.object_lock]
}

run "lock_time_without_mode" {
  command = plan

  variables {
    object_lock = { days = 1 }
  }

  expect_failures = [var.object_lock]
}

run "lock_days" {
  command = plan

  variables {
    object_lock = { mode = "GOVERNANCE", days = 0 }
  }

  expect_failures = [var.object_lock]
}

run "lock_years" {
  command = plan

  variables {
    object_lock = { mode = "GOVERNANCE", years = 101 }
  }

  expect_failures = [var.object_lock]
}

run "public_with_key" {
  command = plan

  variables {
    public_read = {}
  }

  expect_failures = [var.public_read]
}

run "public_path" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    public_read = { paths = ["/public/*"] }
  }

  expect_failures = [var.public_read]
}

run "unknown_log_service" {
  command = plan

  variables {
    log_delivery = ["guardduty"]
  }

  expect_failures = [var.log_delivery]
}

run "alb_logs_with_key" {
  command = plan

  variables {
    log_delivery = ["alb"]
  }

  expect_failures = [var.log_delivery]
}

run "access_logs_with_key" {
  command = plan

  variables {
    log_delivery = ["s3_access_logs"]
  }

  expect_failures = [var.log_delivery]
}

run "access_logs_with_lock" {
  command = plan

  variables {
    encryption   = "aws_key"
    kms_key_arn  = null
    log_delivery = ["s3_access_logs"]
    object_lock  = {}
  }

  expect_failures = [var.log_delivery]
}

run "log_account" {
  command = plan

  variables {
    log_delivery        = ["nlb"]
    log_source_accounts = ["123"]
  }

  expect_failures = [var.log_source_accounts]
}

run "log_account_without_logs" {
  command = plan

  variables {
    log_source_accounts = ["444455556666"]
  }

  expect_failures = [var.log_source_accounts]
}

run "policy_label" {
  command = plan

  variables {
    policy_statements = { "a-b" = { actions = ["s3:GetObject"], principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:root"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_action" {
  command = plan

  variables {
    policy_statements = { A = { actions = ["*"], principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:root"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_principal" {
  command = plan

  variables {
    policy_statements = { A = { actions = ["s3:GetObject"], principals = [{ type = "User", identifiers = ["a"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_suffix" {
  command = plan

  variables {
    policy_statements = { A = { actions = ["s3:GetObject"], resource_suffixes = ["a/*"], principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:root"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_condition_twice" {
  command = plan

  variables {
    policy_statements = { A = { actions = ["s3:GetObject"], principals = [{ type = "AWS", identifiers = ["*"] }], conditions = [{ test = "StringLike", variable = "s3:prefix", values = ["a"] }, { test = "StringLike", variable = "s3:Prefix", values = ["b"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "policy_label_of_the_module" {
  command   = plan
  state_key = "main"

  variables {
    policy_statements = { HttpsOnly = { actions = ["s3:GetObject"], principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:root"] }] } }
  }

  expect_failures = [aws_s3_bucket_policy.this]
}

run "policy_too_long" {
  command   = plan
  state_key = "main"

  variables {
    policy_statements = { for i in range(100) : "Statement${i}" => { actions = ["s3:GetObject"], resource_suffixes = ["/${join("", [for j in range(20) : "0123456789"])}"], principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:root"] }] } }
  }

  expect_failures = [aws_s3_bucket_policy.this]
}

run "access_point_name" {
  command = plan

  variables {
    access_points = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = {} }
  }

  expect_failures = [var.access_points]
}

run "access_point_vpc" {
  command = plan

  variables {
    access_points = { a = { vpc = { id = "main" } } }
  }

  expect_failures = [var.access_points]
}

run "access_point_access" {
  command = plan

  variables {
    access_points = { a = { allow = { b = { principal_arns = ["arn:aws:iam::111122223333:role/a"], access = "admin" } } } }
  }

  expect_failures = [var.access_points]
}

run "access_point_principal" {
  command = plan

  variables {
    access_points = { a = { allow = { b = { principal_arns = ["*"] } } } }
  }

  expect_failures = [var.access_points]
}

run "access_point_statement" {
  command = plan

  variables {
    access_points = { a = { policy_statements = { b = { actions = ["ec2:RunInstances"], principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:root"] }] } } } }
  }

  expect_failures = [var.access_points]
}

run "access_point_account" {
  command = plan

  variables {
    access_point_accounts = { a = { account_id = "1" } }
  }

  expect_failures = [var.access_point_accounts]
}

run "cors_method" {
  command = plan

  variables {
    cors_rules = { a = { origins = ["*"], methods = ["PATCH"] } }
  }

  expect_failures = [var.cors_rules]
}

run "replication_label" {
  command = plan

  variables {
    replication = { "A" = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555" } }
  }

  expect_failures = [var.replication]
}

run "replication_without_versions" {
  command = plan

  variables {
    versioning  = false
    replication = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555" } }
  }

  expect_failures = [var.replication]
}

run "replication_bucket_name" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555" } }
  }

  expect_failures = [var.replication]
}

run "replication_without_key" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "arn:aws:s3:::target" } }
  }

  expect_failures = [var.replication]
}

run "replication_with_key_alias" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "alias/x" } }
  }

  expect_failures = [var.replication]
}

run "replication_account" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", account_id = "1" } }
  }

  expect_failures = [var.replication]
}

run "replication_storage_class" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", storage_class = "COLD" } }
  }

  expect_failures = [var.replication]
}

run "replication_delete_markers_with_tags" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", delete_markers = true, tags = { a = "b" } } }
  }

  expect_failures = [var.replication]
}

run "replication_same_priority" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", priority = 1 }, b = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", priority = 1 } }
  }

  expect_failures = [var.replication]
}

run "replication_some_priorities" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", priority = 1 }, b = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555" } }
  }

  expect_failures = [var.replication]
}

run "own_role_arn" {
  command = plan

  variables {
    replication_role = { role = { arn = "role" } }
  }

  expect_failures = [var.replication_role]
}

run "own_role_with_policies" {
  command = plan

  variables {
    replication_role = { role = { arn = "arn:aws:iam::111122223333:role/a" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/a"] }
  }

  expect_failures = [var.replication_role]
}

run "replication_source_arn" {
  command = plan

  variables {
    replication_sources = { a = { role_arn = "arn:aws:iam::111122223333:user/a" } }
  }

  expect_failures = [var.replication_sources]
}

run "replication_source_without_versions" {
  command = plan

  variables {
    versioning          = false
    replication_sources = { a = { role_arn = "arn:aws:iam::111122223333:role/a" } }
  }

  expect_failures = [var.replication_sources]
}

run "notification_label" {
  command = plan

  variables {
    notifications = { queues = { alert-a = { arn = "arn:aws:sqs:eu-west-1:111122223333:q" } } }
  }

  expect_failures = [var.notifications]
}

run "notification_label_twice" {
  command = plan

  variables {
    notifications = { queues = { a = { arn = "arn:aws:sqs:eu-west-1:111122223333:q" } }, topics = { a = { arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["s3:ObjectRemoved:*"] } } }
  }

  expect_failures = [var.notifications]
}

run "notification_fifo" {
  command = plan

  variables {
    notifications = { queues = { a = { arn = "arn:aws:sqs:eu-west-1:111122223333:q.fifo" } } }
  }

  expect_failures = [var.notifications]
}

run "notification_event" {
  command = plan

  variables {
    notifications = { queues = { a = { arn = "arn:aws:sqs:eu-west-1:111122223333:q", events = ["ObjectCreated"] } } }
  }

  expect_failures = [var.notifications]
}

run "access_logs_retention" {
  command = plan

  variables {
    access_logs = { create = true, retention_in_days = 4 }
  }

  expect_failures = [var.access_logs]
}

run "inventory_frequency" {
  command = plan

  variables {
    inventories = { a = { frequency = "Monthly", bucket = { arn = "arn:aws:s3:::lists" } } }
  }

  expect_failures = [var.inventories]
}

run "inventory_bucket" {
  command = plan

  variables {
    inventories = { a = { bucket = { arn = "lists" } } }
  }

  expect_failures = [var.inventories]
}

run "inventory_field" {
  command = plan

  variables {
    inventories = { a = { fields = ["Owner"], bucket = { arn = "arn:aws:s3:::lists" } } }
  }

  expect_failures = [var.inventories]
}

run "backup_without_versions" {
  command = plan

  variables {
    versioning = false
    backup     = { plan_id = "p", role_arn = "arn:aws:iam::111122223333:role/a" }
  }

  expect_failures = [var.backup]
}

run "backup_role" {
  command = plan

  variables {
    backup = { plan_id = "p", role_arn = "a" }
  }

  expect_failures = [var.backup]
}

run "alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "topic" }
  }

  expect_failures = [var.alarms]
}

run "unknown_alarm" {
  command = plan

  variables {
    alarms = { disabled = ["dr_replication_failed"] }
  }

  expect_failures = [var.alarms]
}

run "alarm_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { server_errors = 101 } }
  }

  expect_failures = [var.alarms]
}

run "alert_topic" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", metrics = true } }
    alerts      = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "alert_event" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", metrics = true } }
    alerts      = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["deleted"] } }
  }

  expect_failures = [var.alerts]
}

run "same_alert_twice" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", metrics = true } }
    alerts      = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }, b = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alert_and_own_target" {
  command = plan

  variables {
    replication   = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", metrics = true } }
    alerts        = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
    notifications = { queues = { q = { arn = "arn:aws:sqs:eu-west-1:111122223333:q", events = ["s3:Replication:*"] } } }
  }

  expect_failures = [var.alerts]
}

run "alert_without_metrics" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555" } }
    alerts      = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "late_alert_without_time_control" {
  command = plan

  variables {
    replication = { a = { bucket_arn = "arn:aws:s3:::target", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4333-8444-555555555555", metrics = true } }
    alerts      = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", events = ["replication_late"] } }
  }

  expect_failures = [var.alerts]
}

run "disabled_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "aws_managed_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "asymmetric_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "signing_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "key_of_another_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "444455556666"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "key_of_another_region" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-2222-4333-8444-555555555555"
      aws_account_id = "111122223333"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  expect_failures = [data.aws_kms_key.this[0]]
}

run "rule_after_retention" {
  command = plan

  variables {
    lifecycle_rules = { legal = { prefix = "legal/", delete_old_versions_after_days = 365 } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "move_after_retention" {
  command = plan

  variables {
    lifecycle_rules = { old = { move_old_versions_after_days = { GLACIER = 90 } } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "rule_after_delete" {
  command = plan

  variables {
    retention       = { delete_after_days = 10 }
    lifecycle_rules = { late = { prefix = "a/", delete_after_days = 20 } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "moves_too_close" {
  command = plan

  variables {
    lifecycle_rules = { cold = { move_after_days = { GLACIER_IR = 4, DEEP_ARCHIVE = 20 } } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "moves_wrong_order" {
  command = plan

  variables {
    lifecycle_rules = { back = { move_after_days = { GLACIER = 30, STANDARD_IA = 90 } } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "everybody_without_condition" {
  command = plan

  variables {
    policy_statements = { Open = { actions = ["s3:PutObject"], principals = [{ type = "AWS", identifiers = ["*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "service_without_source" {
  command = plan

  variables {
    policy_statements = { Service = { actions = ["s3:PutObject"], principals = [{ type = "Service", identifiers = ["example.amazonaws.com"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "labels_differ_only_in_hyphen" {
  command = plan

  variables {
    replication_sources = { a-1b = { role_arn = "arn:aws:iam::444455556666:role/a" }, a1b = { role_arn = "arn:aws:iam::444455556666:role/b" } }
  }

  expect_failures = [var.replication_sources]
}

run "long_rule_without_default" {
  command = plan

  variables {
    retention       = { delete_old_versions_after_days = 0 }
    lifecycle_rules = { legal = { prefix = "legal/", delete_old_versions_after_days = 365, move_old_versions_after_days = { STANDARD_IA = 30, GLACIER = 90 } } }
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this) == 1
    error_message = "A long rule must work when the default clean-up of old versions is off."
  }
}

run "name_before" {
  command = apply

  state_key = "rename"

  variables {
    name = "before"
  }

  assert {
    condition     = strcontains(aws_s3_bucket.this.bucket, "-before-")
    error_message = "A new bucket must get the name of the inputs."
  }
}

run "name_after" {
  command = apply

  state_key = "rename"

  variables {
    name = "after"
  }

  assert {
    condition     = strcontains(aws_s3_bucket.this.bucket, "-before-") && aws_s3_bucket.this.arn == run.name_before.arn
    error_message = "A new name must never replace a bucket with files."
  }
}

run "access_grants_off" {
  command   = apply
  state_key = "access_grants"

  assert {
    condition     = length(aws_s3control_access_grants_location.this) + length(aws_s3control_access_grant.this) + length(module.access_grants_role) == 0
    error_message = "S3 Access Grants is off by default."
  }
}

run "access_grants_on" {
  command   = apply
  state_key = "access_grants"

  variables {
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"
      grants = {
        job      = { principal_arn = "arn:aws:iam::111122223333:role/job", path = "reports/", access = "read_write" }
        person   = { directory_user = "ana@example.com", path = "reports/2026.csv", one_file = true }
        analysts = { directory_group = "Finance (EU)", access = "write" }
        nulls    = { principal_arn = "arn:aws:iam::111122223333:user/x", path = null, one_file = null, access = null }
      }
      managed_policy_arns      = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    }
  }

  assert {
    condition     = aws_s3control_access_grants_location.this[0].location_scope == "s3://${aws_s3_bucket.this.bucket}/" && aws_s3control_access_grants_location.this[0].iam_role_arn == "arn:aws:iam::111122223333:role/mocked" && aws_s3control_access_grants_location.this[0].tags["ManagedBy"] == "Terraform"
    error_message = "The whole bucket is the location, with the role of the module."
  }

  assert {
    condition     = jsonencode({ for label, grant in aws_s3control_access_grant.this : label => [grant.permission, grant.grantee[0].grantee_type, grant.grantee[0].grantee_identifier, grant.access_grants_location_configuration[0].s3_sub_prefix] }) == jsonencode({ analysts = ["WRITE", "DIRECTORY_GROUP", "Finance (EU)", "*"], job = ["READWRITE", "IAM", "arn:aws:iam::111122223333:role/job", "reports/*"], nulls = ["READ", "IAM", "arn:aws:iam::111122223333:user/x", "*"], person = ["READ", "DIRECTORY_USER", "ana@example.com", "reports/2026.csv"] })
    error_message = "Each grant must have its person, path and right."
  }

  assert {
    condition     = aws_s3control_access_grant.this["person"].s3_prefix_type == "Object" && aws_s3control_access_grant.this["job"].s3_prefix_type == null && aws_s3control_access_grant.this["job"].access_grants_location_id == "0a1b2c3d-1111-2222-3333-444455556666" && endswith(aws_s3control_access_grant.this["job"].tags["Name"], "-job")
    error_message = "Only one file is an object."
  }

  assert {
    condition     = jsonencode(sort(keys(local.access_grants_statements))) == jsonencode(["ListFiles", "ReadFiles", "UseKey", "WriteFiles"]) && jsonencode(local.access_grants_statements.ReadFiles.resources) == jsonencode(["arn:aws:s3:::mock-bucket/*"]) && jsonencode(local.access_grants_statements.WriteFiles.conditions) == jsonencode([{ test = "StringEquals", values = ["111122223333"], variable = "aws:ResourceAccount" }, { test = "ArnEquals", values = ["arn:aws:s3:eu-west-1:111122223333:access-grants/default"], variable = "s3:AccessGrantsInstanceArn" }]) && jsonencode(local.access_grants_statements.UseKey.resources) == jsonencode([var.kms_key_arn]) && local.access_grants_statements.UseKey.conditions[0].values[0] == "s3.eu-west-1.amazonaws.com"
    error_message = "The role may use only this bucket and key, and only through S3 Access Grants."
  }
}

run "access_grants_read_only_with_own_role" {
  command   = apply
  state_key = "access_grants"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"
      grants       = { job = { principal_arn = "arn:aws:iam::444455556666:role/job" } }
      role         = { arn = "arn:aws:iam::111122223333:role/own" }
    }
  }

  assert {
    condition     = aws_s3control_access_grants_location.this[0].iam_role_arn == "arn:aws:iam::111122223333:role/own" && length(module.access_grants_role) == 0 && jsonencode(keys(aws_s3control_access_grant.this)) == jsonencode(["job"]) && jsonencode(sort(keys(local.access_grants_statements))) == jsonencode(["ListFiles", "ReadFiles"])
    error_message = "With an own role the module makes none, and only reading needs only reading."
  }
}

run "access_grants_off_again" {
  command   = apply
  state_key = "access_grants"

  assert {
    condition     = length(aws_s3control_access_grants_location.this) + length(aws_s3control_access_grant.this) == 0 && aws_s3_bucket.this.arn == run.access_grants_off.arn
    error_message = "The grants must go, and the bucket must stay."
  }
}

run "access_grants_other_region" {
  command = plan

  variables {
    access_grants = { instance_arn = "arn:aws:s3:eu-central-1:111122223333:access-grants/default" }
  }

  expect_failures = [aws_s3control_access_grants_location.this]
}

run "access_grants_wrong_instance" {
  command = plan

  variables {
    access_grants = { instance_arn = "default" }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_nobody" {
  command = plan

  variables {
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"

      grants = { a = {} }
    }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_two_people" {
  command = plan

  variables {
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"

      grants = { a = { principal_arn = "arn:aws:iam::111122223333:role/job", directory_user = "x" } }
    }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_wrong_label" {
  command = plan

  variables {
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"

      grants = { A = { principal_arn = "arn:aws:iam::111122223333:role/job" } }
    }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_wrong_principal" {
  command = plan

  variables {
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"

      grants = { a = { principal_arn = "job" } }
    }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_long_user" {
  command = plan

  variables {
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"

      grants = { a = { directory_user = join("", [for index in range(129) : "a"]) } }
    }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_path_start" {
  command = plan

  variables {
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"

      grants = { a = { principal_arn = "arn:aws:iam::111122223333:role/job", path = "/x/" } }
    }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_path_star" {
  command = plan

  variables {
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"

      grants = { a = { principal_arn = "arn:aws:iam::111122223333:role/job", path = "x/*" } }
    }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_one_file_is_folder" {
  command = plan

  variables {
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"

      grants = { a = { principal_arn = "arn:aws:iam::111122223333:role/job", path = "x/", one_file = true } }
    }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_one_file_without_path" {
  command = plan

  variables {
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"

      grants = { a = { principal_arn = "arn:aws:iam::111122223333:role/job", one_file = true } }
    }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_wrong_access" {
  command = plan

  variables {
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"

      grants = { a = { principal_arn = "arn:aws:iam::111122223333:role/job", access = "all" } }
    }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_wrong_role" {
  command = plan

  variables {
    access_grants = {
      instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"
      role         = { arn = "x" }
      grants       = {}
    }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_role_and_boundary" {
  command = plan

  variables {
    access_grants = {
      instance_arn             = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"
      role                     = { arn = "arn:aws:iam::111122223333:role/own" }
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/b"
      grants                   = {}
    }
  }

  expect_failures = [var.access_grants]
}

run "access_grants_wrong_policy" {
  command = plan

  variables {
    access_grants = {
      instance_arn        = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"
      managed_policy_arns = ["x"]
      grants              = {}
    }
  }

  expect_failures = [var.access_grants]
}

run "files" {
  command = apply

  variables {
    files = {
      "settings/prices.json" = { content = "{}", cache_control = "no-cache", metadata = { owner = "shop" } }
      "notes/README.MD"      = { source = "versions.tf" }
      "made/later.zip"       = { source = "not-there-yet.zip", source_hash = "abc" }
      "own/type"             = { content = "a", content_type = "text/x-own" }
      "own/other"            = { content = "a" }
    }
  }

  assert {
    condition     = { for path, file in aws_s3_object.this : path => file.content_type } == { "settings/prices.json" = "application/json", "notes/README.MD" = "text/markdown", "made/later.zip" = "application/zip", "own/type" = "text/x-own", "own/other" = "application/octet-stream" }
    error_message = "The type must follow the end of the path."
  }

  assert {
    condition     = aws_s3_object.this["notes/README.MD"].source_hash == filemd5("versions.tf") && aws_s3_object.this["made/later.zip"].source_hash == "abc" && aws_s3_object.this["settings/prices.json"].content == "{}" && aws_s3_object.this["settings/prices.json"].cache_control == "no-cache" && aws_s3_object.this["settings/prices.json"].metadata == tomap({ owner = "shop" })
    error_message = "Content, checksum and settings must reach the file."
  }

  assert {
    condition     = length(output.file_versions) == 5
    error_message = "Each file must have its version in the output."
  }
}

run "file_from_base64" {
  command = plan

  variables {
    files = {
      "a.json" = { content_base64 = "YQ==", content_encoding = "gzip", content_disposition = "attachment", content_language = "de" }
      "b.json" = { content = "b" }
    }
  }

  assert {
    condition     = aws_s3_object.this["a.json"].content_base64 == "YQ==" && aws_s3_object.this["a.json"].content == null && aws_s3_object.this["a.json"].content_encoding == "gzip" && aws_s3_object.this["a.json"].content_disposition == "attachment" && aws_s3_object.this["a.json"].content_language == "de"
    error_message = "Packed files need their headers."
  }

  assert {
    condition     = aws_s3_object.this["b.json"].content_base64 == null && aws_s3_object.this["b.json"].content_encoding == null && aws_s3_object.this["b.json"].content_disposition == null && aws_s3_object.this["b.json"].content_language == null
    error_message = "A plain file has none of them."
  }
}

run "refuses_file_with_text_and_base64" {
  command = plan

  variables {
    files = { a = { content = "a", content_base64 = "YQ==" } }
  }

  expect_failures = [var.files]
}

run "files_off_again" {
  command = apply

  variables {
    files = null
  }

  assert {
    condition     = length(aws_s3_object.this) == 0
    error_message = "Without files there must be none."
  }
}

run "refuses_file_path" {
  command = plan

  variables {
    files = { "/a" = { content = "a" } }
  }

  expect_failures = [var.files]
}

run "refuses_file_without_content" {
  command = plan

  variables {
    files = { a = {} }
  }

  expect_failures = [var.files]
}

run "refuses_file_with_both" {
  command = plan

  variables {
    files = { a = { content = "a", source = "versions.tf" } }
  }

  expect_failures = [var.files]
}

run "refuses_file_metadata" {
  command = plan

  variables {
    files = { a = { content = "a", metadata = { Owner = "a" } } }
  }

  expect_failures = [var.files]
}

run "refuses_files_with_object_lock" {
  command = plan

  variables {
    files       = { a = { content = "a" } }
    object_lock = {}
  }

  expect_failures = [var.files]
}

run "refuses_files_that_retention_deletes" {
  command = plan

  variables {
    files     = { a = { content = "a" } }
    retention = { delete_after_days = 3 }
  }

  expect_failures = [var.files]
}
