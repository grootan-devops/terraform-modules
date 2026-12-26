variables {
  application = "shop"
  environment = "dev"
  name        = "main"
  zone_id     = "euw1-az1"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
}

mock_provider "aws" {
  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_s3_directory_bucket" {
    defaults = { arn = "arn:aws:s3express:eu-west-1:111122223333:bucket/shop-dev-main--euw1-az1--x-s3" }
  }

  mock_resource "aws_s3_access_point" {
    defaults = { arn = "arn:aws:s3express:eu-west-1:111122223333:accesspoint/mocked--euw1-az1--xa-s3" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_s3_directory_bucket.this.bucket == "shop-dev-main--euw1-az1--x-s3" && aws_s3_directory_bucket.this.location[0].name == "euw1-az1" && aws_s3_directory_bucket.this.location[0].type == "AvailabilityZone" && aws_s3_directory_bucket.this.data_redundancy == "SingleAvailabilityZone" && !aws_s3_directory_bucket.this.force_destroy
    error_message = "The bucket is in the zone, and a destroy with files must fail."
  }

  assert {
    condition     = jsonencode(aws_s3_directory_bucket.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-main" })
    error_message = "The four tags must be there."
  }

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default).sse_algorithm == "aws:kms" && one(one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default).kms_master_key_id == var.kms_key_arn && one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled
    error_message = "Encrypted with your key."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3_bucket_policy.this.policy).Statement) == jsonencode([{ Action = ["s3express:CreateSession"], Condition = { NumericLessThan = { "s3express:TlsVersion" = ["1.2"] } }, Effect = "Deny", Principal = { AWS = ["*"] }, Resource = ["arn:aws:s3express:eu-west-1:111122223333:bucket/shop-dev-main--euw1-az1--x-s3"], Sid = "OnlyNewTls" }, { Action = ["s3express:CreateSession"], Condition = { StringEquals = { "s3express:SessionMode" = ["ReadWrite"] } }, Effect = "Allow", Principal = { Service = ["lifecycle.s3.amazonaws.com"] }, Resource = ["arn:aws:s3express:eu-west-1:111122223333:bucket/shop-dev-main--euw1-az1--x-s3"], Sid = "AllowCleanUp" }])
    error_message = "Only new TLS, only the clean-up of AWS, and nobody else."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this[0].rule) == 1 && aws_s3_bucket_lifecycle_configuration.this[0].rule[0].abort_incomplete_multipart_upload[0].days_after_initiation == 7 && length(aws_s3_bucket_lifecycle_configuration.this[0].rule[0].expiration) == 0
    error_message = "Only unfinished uploads go away."
  }

  assert {
    condition     = length(aws_s3_access_point.this) + length(aws_s3control_directory_bucket_access_point_scope.this) + length(aws_s3control_access_point_policy.this) + length(aws_s3_bucket_inventory.this) + length(aws_s3_bucket_metric.this) + length(output.alarm_arns) + length(output.access_point_names) + length(output.access_point_arns) == 0
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.id == "shop-dev-main--euw1-az1--x-s3" && output.arn == "arn:aws:s3express:eu-west-1:111122223333:bucket/shop-dev-main--euw1-az1--x-s3"
    error_message = "The outputs must be there."
  }
}

run "policies_for_roles" {
  command   = apply
  state_key = "all"

  assert {
    condition     = jsonencode(jsondecode(output.reader_policy_json).Statement) == jsonencode([{ Action = ["s3express:CreateSession"], Condition = { StringEquals = { "s3express:SessionMode" = ["ReadOnly"] } }, Effect = "Allow", Resource = ["arn:aws:s3express:eu-west-1:111122223333:bucket/shop-dev-main--euw1-az1--x-s3"], Sid = "UseBucket" }, { Action = ["kms:Decrypt", "kms:GenerateDataKey"], Effect = "Allow", Resource = [var.kms_key_arn], Sid = "UseKey" }])
    error_message = "A reader gets only sessions that read."
  }

  assert {
    condition     = !can(jsondecode(output.writer_policy_json).Statement[0].Condition) && length(jsondecode(output.writer_policy_json).Statement) == 2
    error_message = "A writer gets every session."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    tags            = { Team = "data", Name = "x" }
    force_destroy   = true
    min_tls_version = "1.3"
    allow = {
      partner  = { principal_arns = ["arn:aws:iam::444455556666:root"] }
      data-job = { principal_arns = ["arn:aws:iam::111122223333:role/b", "arn:aws:iam::111122223333:role/a"], access = "read_write" }
    }
    access_points = {
      open = {}
      app  = { vpc = { id = "vpc-0123456789abcdef0" }, prefixes = ["app/*"], permissions = ["GetObject"], allow = { app = { principal_arns = ["arn:aws:iam::111122223333:role/app"] }, job = { principal_arns = ["arn:aws:iam::111122223333:role/job"], access = "read_write" } } }
    }
    retention = { delete_after_days = 30, abort_uploads_after_days = 1 }
    lifecycle_rules = {
      folder = { prefix = "tmp/", delete_after_days = 1 }
      big    = { larger_than_bytes = 5, delete_after_days = 2 }
      small  = { smaller_than_bytes = 6, delete_after_days = 3, enabled = false }
      both   = { prefix = "x/", larger_than_bytes = 7, smaller_than_bytes = 8, delete_after_days = 30 }
      all    = { delete_after_days = 4 }
    }
    inventories = {
      own   = { bucket = { arn = "arn:aws:s3:::lists" } }
      other = { enabled = false, prefix = "a/", frequency = "Daily", format = "CSV", fields = ["Size"], bucket = { arn = "arn:aws:s3:::lists", account_id = "444455556666", prefix = "express", kms_key = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" } } }
    }
    alarms = { create = true, thresholds = { server_errors = 2, first_byte_latency = 20, bucket_size = 10 } }
  }

  assert {
    condition     = aws_s3_directory_bucket.this.force_destroy && aws_s3_directory_bucket.this.tags["Name"] == "shop-dev-main" && aws_s3_directory_bucket.this.tags["Team"] == "data"
    error_message = "The settings must reach AWS."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3_bucket_policy.this.policy).Statement[*].Sid) == jsonencode(["OnlyNewTls", "AllowCleanUp", "LetAccessPointsDecide", "AllowDataJob", "AllowPartner"]) && jsondecode(aws_s3_bucket_policy.this.policy).Statement[0].Condition.NumericLessThan["s3express:TlsVersion"][0] == "1.3"
    error_message = "One statement for each rule."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3_bucket_policy.this.policy).Statement[2]) == jsonencode({ Action = ["s3express:CreateSession"], Condition = { StringEquals = { "s3express:DataAccessPointAccount" = ["111122223333"] } }, Effect = "Allow", Principal = { AWS = ["*"] }, Resource = ["arn:aws:s3express:eu-west-1:111122223333:bucket/shop-dev-main--euw1-az1--x-s3"], Sid = "LetAccessPointsDecide" })
    error_message = "Only access points of this account decide."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3_bucket_policy.this.policy).Statement[3]) == jsonencode({ Action = ["s3express:CreateSession"], Effect = "Allow", Principal = { AWS = ["arn:aws:iam::111122223333:role/a", "arn:aws:iam::111122223333:role/b"] }, Resource = ["arn:aws:s3express:eu-west-1:111122223333:bucket/shop-dev-main--euw1-az1--x-s3"], Sid = "AllowDataJob" }) && jsondecode(aws_s3_bucket_policy.this.policy).Statement[4].Condition.StringEquals["s3express:SessionMode"][0] == "ReadOnly" && jsondecode(aws_s3_bucket_policy.this.policy).Statement[4].Principal.AWS[0] == "arn:aws:iam::444455556666:root"
    error_message = "Read and write as asked, and only for the named ones."
  }

  assert {
    condition     = aws_s3_access_point.this["app"].name == "shop-dev-main-app--euw1-az1--xa-s3" && aws_s3_access_point.this["app"].vpc_configuration[0].vpc_id == "vpc-0123456789abcdef0" && length(aws_s3_access_point.this["open"].vpc_configuration) == 0 && aws_s3_access_point.this["app"].tags["Name"] == "shop-dev-main-app" && aws_s3_access_point.this["app"].bucket == "shop-dev-main--euw1-az1--x-s3"
    error_message = "Access points have the name that AWS wants."
  }

  assert {
    condition     = jsonencode(keys(aws_s3control_directory_bucket_access_point_scope.this)) == jsonencode(["app"]) && jsonencode(aws_s3control_directory_bucket_access_point_scope.this["app"].scope[0].prefixes) == jsonencode(["app/*"]) && jsonencode(aws_s3control_directory_bucket_access_point_scope.this["app"].scope[0].permissions) == jsonencode(["GetObject"]) && aws_s3control_directory_bucket_access_point_scope.this["app"].name == "shop-dev-main-app--euw1-az1--xa-s3" && aws_s3control_directory_bucket_access_point_scope.this["app"].account_id == "111122223333"
    error_message = "The limits must reach AWS."
  }

  assert {
    condition     = jsonencode(keys(aws_s3control_access_point_policy.this)) == jsonencode(["app"]) && jsonencode(jsondecode(aws_s3control_access_point_policy.this["app"].policy).Statement) == jsonencode([{ Action = ["s3express:CreateSession"], Condition = { StringEquals = { "s3express:SessionMode" = ["ReadOnly"] } }, Effect = "Allow", Principal = { AWS = ["arn:aws:iam::111122223333:role/app"] }, Resource = ["arn:aws:s3express:eu-west-1:111122223333:accesspoint/mocked--euw1-az1--xa-s3"], Sid = "AllowApp" }, { Action = ["s3express:CreateSession"], Effect = "Allow", Principal = { AWS = ["arn:aws:iam::111122223333:role/job"] }, Resource = ["arn:aws:s3express:eu-west-1:111122223333:accesspoint/mocked--euw1-az1--xa-s3"], Sid = "AllowJob" }])
    error_message = "The access point has its own rights."
  }

  assert {
    condition     = jsonencode({ for rule in aws_s3_bucket_lifecycle_configuration.this[0].rule : rule.id => rule.expiration[0].days }) == jsonencode({ all = 4, big = 2, both = 30, folder = 1, retention = 30, small = 3 }) && jsonencode([for rule in aws_s3_bucket_lifecycle_configuration.this[0].rule : rule.id if rule.status == "Disabled"]) == jsonencode(["small"])
    error_message = "Each rule deletes at its time."
  }

  assert {
    condition     = jsonencode({ for rule in aws_s3_bucket_lifecycle_configuration.this[0].rule : rule.id => [rule.filter[0].prefix, rule.filter[0].object_size_greater_than, rule.filter[0].object_size_less_than] if rule.id != "retention" && rule.id != "both" && rule.id != "all" }) == jsonencode({ big = [null, 5, null], folder = ["tmp/", null, null], small = [null, null, 6] })
    error_message = "One limit goes straight into the filter."
  }

  assert {
    condition     = jsonencode(one([for rule in aws_s3_bucket_lifecycle_configuration.this[0].rule : [rule.filter[0].and[0].prefix, rule.filter[0].and[0].object_size_greater_than, rule.filter[0].and[0].object_size_less_than] if rule.id == "both"])) == jsonencode(["x/", 7, 8])
    error_message = "More limits go into and."
  }

  assert {
    condition     = aws_s3_bucket_inventory.this["own"].schedule[0].frequency == "Weekly" && aws_s3_bucket_inventory.this["own"].destination[0].bucket[0].account_id == "111122223333" && length(aws_s3_bucket_inventory.this["own"].destination[0].bucket[0].encryption[0].sse_s3) == 1 && length(aws_s3_bucket_inventory.this["own"].filter) == 0 && aws_s3_bucket_inventory.this["own"].destination[0].bucket[0].format == "Parquet"
    error_message = "A list has good defaults."
  }

  assert {
    condition     = !aws_s3_bucket_inventory.this["other"].enabled && aws_s3_bucket_inventory.this["other"].filter[0].prefix == "a/" && aws_s3_bucket_inventory.this["other"].schedule[0].frequency == "Daily" && aws_s3_bucket_inventory.this["other"].destination[0].bucket[0].format == "CSV" && aws_s3_bucket_inventory.this["other"].destination[0].bucket[0].account_id == "444455556666" && aws_s3_bucket_inventory.this["other"].destination[0].bucket[0].prefix == "express" && aws_s3_bucket_inventory.this["other"].destination[0].bucket[0].encryption[0].sse_kms[0].key_id == var.kms_key_arn && jsonencode(aws_s3_bucket_inventory.this["other"].optional_fields) == jsonencode(["Size"])
    error_message = "Each setting of a list must reach AWS."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["bucket_size", "client_errors", "first_byte_latency", "server_errors"]) && local.alarms["server_errors"].threshold == 0.02 && local.alarms["client_errors"].threshold == 0.25 && local.alarms["bucket_size"].threshold == 10737418240 && local.alarms["first_byte_latency"].threshold == 20 && length(aws_s3_bucket_metric.this) == 1
    error_message = "All alarms, with their metrics."
  }

  assert {
    condition     = jsonencode(local.alarms["bucket_size"].dimensions) == jsonencode({ BucketName = "shop-dev-main--euw1-az1--x-s3" }) && local.alarms["server_errors"].dimensions["FilterId"] == "EntireBucket" && local.alarms["first_byte_latency"].extended_statistic == "p99"
    error_message = "The dimensions that AWS documents."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_s3_directory_bucket.this.bucket == "shop-dev-main--euw1-az1--x-s3" && aws_s3_directory_bucket.this.location[0].name == "euw1-az1" && aws_s3_directory_bucket.this.location[0].type == "AvailabilityZone" && aws_s3_directory_bucket.this.data_redundancy == "SingleAvailabilityZone" && !aws_s3_directory_bucket.this.force_destroy
    error_message = "The bucket is in the zone, and a destroy with files must fail."
  }

  assert {
    condition     = jsonencode(aws_s3_directory_bucket.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-main" })
    error_message = "The four tags must be there."
  }

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default).sse_algorithm == "aws:kms" && one(one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default).kms_master_key_id == var.kms_key_arn && one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled
    error_message = "Encrypted with your key."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3_bucket_policy.this.policy).Statement) == jsonencode([{ Action = ["s3express:CreateSession"], Condition = { NumericLessThan = { "s3express:TlsVersion" = ["1.2"] } }, Effect = "Deny", Principal = { AWS = ["*"] }, Resource = ["arn:aws:s3express:eu-west-1:111122223333:bucket/shop-dev-main--euw1-az1--x-s3"], Sid = "OnlyNewTls" }, { Action = ["s3express:CreateSession"], Condition = { StringEquals = { "s3express:SessionMode" = ["ReadWrite"] } }, Effect = "Allow", Principal = { Service = ["lifecycle.s3.amazonaws.com"] }, Resource = ["arn:aws:s3express:eu-west-1:111122223333:bucket/shop-dev-main--euw1-az1--x-s3"], Sid = "AllowCleanUp" }])
    error_message = "Only new TLS, only the clean-up of AWS, and nobody else."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this[0].rule) == 1 && aws_s3_bucket_lifecycle_configuration.this[0].rule[0].abort_incomplete_multipart_upload[0].days_after_initiation == 7 && length(aws_s3_bucket_lifecycle_configuration.this[0].rule[0].expiration) == 0
    error_message = "Only unfinished uploads go away."
  }

  assert {
    condition     = length(aws_s3_access_point.this) + length(aws_s3control_directory_bucket_access_point_scope.this) + length(aws_s3control_access_point_policy.this) + length(aws_s3_bucket_inventory.this) + length(aws_s3_bucket_metric.this) + length(output.alarm_arns) + length(output.access_point_names) + length(output.access_point_arns) == 0
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.id == "shop-dev-main--euw1-az1--x-s3" && output.arn == "arn:aws:s3express:eu-west-1:111122223333:bucket/shop-dev-main--euw1-az1--x-s3"
    error_message = "The outputs must be there."
  }
}

run "new_name_fails" {
  command   = plan
  state_key = "all"

  variables {
    name = "other"
  }

  expect_failures = [aws_s3_directory_bucket.this]
}

run "new_zone_fails" {
  command   = plan
  state_key = "all"

  variables {
    zone_id = "euw1-az3"
  }

  expect_failures = [aws_s3_directory_bucket.this]
}

run "new_zone_type_fails" {
  command   = plan
  state_key = "all"

  variables {
    local_zone = true
  }

  expect_failures = [aws_s3_directory_bucket.this]
}

run "new_key_fails" {
  command   = plan
  state_key = "all"

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
  }

  expect_failures = [terraform_data.kms_key]
}

run "aws_key_in_a_local_zone" {
  command   = apply
  state_key = "local"

  variables {
    zone_id     = "usw2-lax1-az1"
    local_zone  = true
    bucket_name = "my-files"
    encryption  = "aws_key"
    kms_key_arn = null
    retention   = { abort_uploads_after_days = 0 }
    alarms      = { create = true, disabled = ["server_errors", "client_errors"], thresholds = { bucket_size = 1 } }
  }

  assert {
    condition     = aws_s3_directory_bucket.this.bucket == "my-files--usw2-lax1-az1--x-s3" && aws_s3_directory_bucket.this.location[0].type == "LocalZone" && aws_s3_directory_bucket.this.data_redundancy == "SingleLocalZone"
    error_message = "A Local Zone needs its own type."
  }

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256" && length(data.aws_kms_key.this) + length(terraform_data.kms_key) == 0 && length(jsondecode(output.reader_policy_json).Statement) == 1
    error_message = "The key of AWS needs no rights."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this) == 0 && length(jsondecode(aws_s3_bucket_policy.this.policy).Statement) == 1 && length(aws_s3_bucket_metric.this) == 0 && length(output.alarm_arns) == 1
    error_message = "No clean-up, no rights for it, and no paid metrics for the size."
  }
}

run "only_a_rule" {
  command   = apply
  state_key = "rule"

  variables {
    retention       = { abort_uploads_after_days = 0 }
    lifecycle_rules = { tmp = { delete_after_days = 5 } }
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this[0].rule) == 1 && jsondecode(aws_s3_bucket_policy.this.policy).Statement[1].Sid == "AllowCleanUp"
    error_message = "A rule alone also needs the rights."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    bucket_name     = null
    retention       = { delete_after_days = null, abort_uploads_after_days = null }
    allow           = { a = { principal_arns = ["arn:aws:iam::111122223333:role/a"], access = null } }
    access_points   = { a = { vpc = null, prefixes = null, permissions = null, allow = null } }
    lifecycle_rules = { a = { enabled = null, prefix = null, larger_than_bytes = null, smaller_than_bytes = null, delete_after_days = 1 } }
    inventories     = { a = { enabled = null, prefix = null, frequency = null, format = null, fields = null, bucket = { arn = "arn:aws:s3:::lists", account_id = null, prefix = null, kms_key = null } } }
    alarms          = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = aws_s3_bucket_lifecycle_configuration.this[0].rule[0].abort_incomplete_multipart_upload[0].days_after_initiation == 7 && jsondecode(aws_s3_bucket_policy.this.policy).Statement[3].Condition.StringEquals["s3express:SessionMode"][0] == "ReadOnly" && aws_s3_bucket_inventory.this["a"].schedule[0].frequency == "Weekly" && length(aws_s3control_access_point_policy.this) + length(output.alarm_arns) == 0
    error_message = "Null must be the same as not set."
  }
}

run "key_disabled_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Disabled", enabled = false, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_of_aws_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "AWS", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_spec_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "RSA_2048", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_usage_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "SIGN_VERIFY", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_account_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_region_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-central-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "application_fails" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_fails" {
  command = plan

  variables {
    name = "a_b"
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "bucket_name_fails" {
  command = plan

  variables {
    bucket_name = "A"
  }

  expect_failures = [var.bucket_name]
}

run "bucket_name_reserved_fails" {
  command = plan

  variables {
    bucket_name = "sthree-a"
  }

  expect_failures = [var.bucket_name]
}

run "zone_name_fails" {
  command = plan

  variables {
    zone_id = "eu-west-1a"
  }

  expect_failures = [var.zone_id]
}

run "zone_characters_fails" {
  command = plan

  variables {
    zone_id = "euw1"
  }

  expect_failures = [var.zone_id]
}

run "zone_length_fails" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.zone_id]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "kms_key_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "min_tls_version_fails" {
  command = plan

  variables {
    min_tls_version = "1.1"
  }

  expect_failures = [var.min_tls_version]
}

run "allow_access_fails" {
  command = plan

  variables {
    allow = { a = { principal_arns = ["arn:aws:iam::111122223333:role/a"], access = "write" } }
  }

  expect_failures = [var.allow]
}

run "allow_arn_fails" {
  command = plan

  variables {
    allow = { a = { principal_arns = ["*"] } }
  }

  expect_failures = [var.allow]
}

run "access_point_label_fails" {
  command = plan

  variables {
    access_points = { A = {} }
  }

  expect_failures = [var.access_points]
}

run "access_point_length_fails" {
  command = plan

  variables {
    access_points = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = {} }
  }

  expect_failures = [var.access_points]
}

run "access_point_vpc_fails" {
  command = plan

  variables {
    access_points = { a = { vpc = { id = "x" } } }
  }

  expect_failures = [var.access_points]
}

run "access_point_prefix_fails" {
  command = plan

  variables {
    access_points = { a = { prefixes = ["/a"] } }
  }

  expect_failures = [var.access_points]
}

run "access_point_prefix_length_fails" {
  command = plan

  variables {
    access_points = { a = { prefixes = ["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"] } }
  }

  expect_failures = [var.access_points]
}

run "access_point_permission_fails" {
  command = plan

  variables {
    access_points = { a = { permissions = ["s3:GetObject"] } }
  }

  expect_failures = [var.access_points]
}

run "access_point_allow_fails" {
  command = plan

  variables {
    access_points = { a = { allow = { a = { principal_arns = [] } } } }
  }

  expect_failures = [var.access_points]
}

run "access_point_arn_fails" {
  command = plan

  variables {
    access_points = { a = { allow = { a = { principal_arns = ["*"] } } } }
  }

  expect_failures = [var.access_points]
}

run "retention_days_fails" {
  command = plan

  variables {
    retention = { delete_after_days = 0 }
  }

  expect_failures = [var.retention]
}

run "retention_uploads_fails" {
  command = plan

  variables {
    retention = { abort_uploads_after_days = -1 }
  }

  expect_failures = [var.retention]
}

run "lifecycle_label_fails" {
  command = plan

  variables {
    lifecycle_rules = { retention = { delete_after_days = 1 } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "lifecycle_prefix_fails" {
  command = plan

  variables {
    lifecycle_rules = { a = { prefix = "tmp", delete_after_days = 1 } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "lifecycle_days_fails" {
  command = plan

  variables {
    lifecycle_rules = { a = { delete_after_days = 0 } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "lifecycle_after_retention_fails" {
  command = plan

  variables {
    retention       = { delete_after_days = 5 }
    lifecycle_rules = { a = { delete_after_days = 6 } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "lifecycle_size_fails" {
  command = plan

  variables {
    lifecycle_rules = { a = { larger_than_bytes = 5, smaller_than_bytes = 5, delete_after_days = 1 } }
  }

  expect_failures = [var.lifecycle_rules]
}

run "inventory_format_fails" {
  command = plan

  variables {
    inventories = { a = { format = "JSON", bucket = { arn = "arn:aws:s3:::lists" } } }
  }

  expect_failures = [var.inventories]
}

run "inventory_bucket_fails" {
  command = plan

  variables {
    inventories = { a = { bucket = { arn = "x" } } }
  }

  expect_failures = [var.inventories]
}

run "inventory_fields_fails" {
  command = plan

  variables {
    inventories = { a = { fields = ["ObjectOwner"], bucket = { arn = "arn:aws:s3:::lists" } } }
  }

  expect_failures = [var.inventories]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { server_errors = 101 } }
  }

  expect_failures = [var.alarms]
}
