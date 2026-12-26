variables {
  application = "shop"
  environment = "dev"
  name        = "files"
  buckets     = { eu-west-1 = { name = "files-ireland" }, us-east-1 = { name = "files-virginia" } }
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_resource "aws_s3control_multi_region_access_point" {
    defaults = { id = "111122223333:shop-dev-files", alias = "mfzwi23gnjvgw.mrap", arn = "arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap", domain_name = "mfzwi23gnjvgw.mrap.accesspoint.s3-global.amazonaws.com" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_s3control_multi_region_access_point.this.details[0].name == "shop-dev-files" && jsonencode(sort([for bucket in aws_s3control_multi_region_access_point.this.details[0].region : bucket.bucket])) == jsonencode(["files-ireland", "files-virginia"]) && aws_s3control_multi_region_access_point.this.account_id == "111122223333"
    error_message = "One bucket for each Region, with the name."
  }

  assert {
    condition     = aws_s3control_multi_region_access_point.this.details[0].public_access_block[0].block_public_acls && aws_s3control_multi_region_access_point.this.details[0].public_access_block[0].block_public_policy && aws_s3control_multi_region_access_point.this.details[0].public_access_block[0].ignore_public_acls && aws_s3control_multi_region_access_point.this.details[0].public_access_block[0].restrict_public_buckets
    error_message = "Nothing may be public."
  }

  assert {
    condition     = jsonencode({ for route in aws_s3control_multi_region_access_point_routes.this.route : route.region => [route.bucket, route.traffic_dial_percentage] }) == jsonencode({ eu-west-1 = ["files-ireland", 100], us-east-1 = ["files-virginia", 100] }) && aws_s3control_multi_region_access_point_routes.this.region == "us-west-2" && aws_s3control_multi_region_access_point_routes.this.mrap == "arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap"
    error_message = "All buckets must be active, set through Oregon."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement) == jsonencode([{ Action = "s3:*", Condition = { Bool = { "aws:SecureTransport" = "false" } }, Effect = "Deny", Principal = "*", Resource = ["arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap", "arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap/object/*"], Sid = "HttpsOnly" }]) && aws_s3control_multi_region_access_point_policy.this.details[0].name == "shop-dev-files"
    error_message = "No other account has access."
  }

  assert {
    condition     = output.id == "111122223333:shop-dev-files" && output.arn == "arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap" && output.alias == "mfzwi23gnjvgw.mrap" && output.domain_name == "mfzwi23gnjvgw.mrap.accesspoint.s3-global.amazonaws.com"
    error_message = "The outputs must be there."
  }
}

run "policies_for_roles" {
  command   = apply
  state_key = "all"

  assert {
    condition     = length(jsondecode(output.reader_policy_json).Statement) == 4 && jsonencode(jsondecode(output.reader_policy_json).Statement[0]) == jsonencode({ Action = ["s3:GetObject", "s3:GetObjectVersion"], Effect = "Allow", Resource = ["arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap/object/*"], Sid = "Files" }) && jsonencode(jsondecode(output.reader_policy_json).Statement[1]) == jsonencode({ Action = ["s3:ListBucket"], Effect = "Allow", Resource = ["arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap"], Sid = "List" })
    error_message = "A reader reads and lists."
  }

  assert {
    condition     = jsonencode(jsondecode(output.reader_policy_json).Statement[2].Resource) == jsonencode(["arn:aws:s3:::files-ireland/*", "arn:aws:s3:::files-virginia/*"]) && jsondecode(output.reader_policy_json).Statement[2].Condition.StringEquals["s3:DataAccessPointArn"] == "arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap" && jsonencode(jsondecode(output.reader_policy_json).Statement[3].Resource) == jsonencode(["arn:aws:s3:::files-ireland", "arn:aws:s3:::files-virginia"]) && jsondecode(output.reader_policy_json).Statement[3].Condition.StringEquals["s3:DataAccessPointArn"] == "arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap"
    error_message = "The buckets only through the access point."
  }

  assert {
    condition     = jsonencode(jsondecode(output.writer_policy_json).Statement[0].Action) == jsonencode(["s3:GetObject", "s3:GetObjectVersion", "s3:PutObject", "s3:DeleteObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"])
    error_message = "A writer also writes and deletes."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    failover_region   = "ap-southeast-2"
    only_from_vpc_ids = ["vpc-0123456789abcdef0"]
    buckets = {
      eu-west-1 = { name = "files-ireland", kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
      us-east-1 = { name = "files-virginia", active = false }
    }
    allow = {
      drop-box = { principal_arns = ["arn:aws:iam::444455556666:root"], access = "write" }
      partner  = { principal_arns = ["arn:aws:iam::444455556666:role/b", "arn:aws:iam::444455556666:role/a"], prefix = "reports/" }
      worker   = { principal_arns = ["arn:aws:iam::111122223333:user/worker"], access = "read_write" }
    }
  }

  assert {
    condition     = jsonencode({ for route in aws_s3control_multi_region_access_point_routes.this.route : route.region => [route.bucket, route.traffic_dial_percentage] }) == jsonencode({ eu-west-1 = ["files-ireland", 100], us-east-1 = ["files-virginia", 0] }) && aws_s3control_multi_region_access_point_routes.this.region == "ap-southeast-2"
    error_message = "One bucket must wait."
  }

  assert {
    condition     = jsonencode([for statement in jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement : statement.Sid]) == jsonencode(["HttpsOnly", "OnlyFromVpcs", "FilesDropBox", "FilesPartner", "FilesWorker", "ListPartner", "ListWorker"])
    error_message = "Who only writes cannot list."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement[1].Condition) == jsonencode({ StringNotEquals = { "aws:SourceVpc" = ["vpc-0123456789abcdef0"] } }) && jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement[1].Effect == "Deny"
    error_message = "Other networks must be refused."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement[3]) == jsonencode({ Action = ["s3:GetObject", "s3:GetObjectVersion"], Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:role/a", "arn:aws:iam::444455556666:role/b"] }, Resource = ["arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap/object/reports/*"], Sid = "FilesPartner" }) && jsonencode(jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement[5].Condition) == jsonencode({ StringLike = { "s3:prefix" = "reports/*" } })
    error_message = "The partner sees only its folder."
  }

  assert {
    condition     = jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement[2].Principal.AWS[0] == "arn:aws:iam::444455556666:root" && !contains(jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement[2].Action, "s3:GetObject") && length(jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement[4].Action) == 6 && !can(jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement[6].Condition)
    error_message = "Each entry has its own rights."
  }

  assert {
    condition     = jsonencode(jsondecode(output.writer_policy_json).Statement[4]) == jsonencode({ Action = ["kms:Decrypt", "kms:GenerateDataKey"], Condition = { StringEquals = { "kms:ViaService" = ["s3.eu-west-1.amazonaws.com"] } }, Effect = "Allow", Resource = ["arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"], Sid = "Keys" }) && jsonencode(jsondecode(output.reader_policy_json).Statement[4].Action) == jsonencode(["kms:Decrypt"])
    error_message = "The keys only through S3."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_s3control_multi_region_access_point.this.details[0].name == "shop-dev-files" && jsonencode(sort([for bucket in aws_s3control_multi_region_access_point.this.details[0].region : bucket.bucket])) == jsonencode(["files-ireland", "files-virginia"]) && aws_s3control_multi_region_access_point.this.account_id == "111122223333"
    error_message = "One bucket for each Region, with the name."
  }

  assert {
    condition     = aws_s3control_multi_region_access_point.this.details[0].public_access_block[0].block_public_acls && aws_s3control_multi_region_access_point.this.details[0].public_access_block[0].block_public_policy && aws_s3control_multi_region_access_point.this.details[0].public_access_block[0].ignore_public_acls && aws_s3control_multi_region_access_point.this.details[0].public_access_block[0].restrict_public_buckets
    error_message = "Nothing may be public."
  }

  assert {
    condition     = jsonencode({ for route in aws_s3control_multi_region_access_point_routes.this.route : route.region => [route.bucket, route.traffic_dial_percentage] }) == jsonencode({ eu-west-1 = ["files-ireland", 100], us-east-1 = ["files-virginia", 100] }) && aws_s3control_multi_region_access_point_routes.this.region == "us-west-2" && aws_s3control_multi_region_access_point_routes.this.mrap == "arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap"
    error_message = "All buckets must be active, set through Oregon."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement) == jsonencode([{ Action = "s3:*", Condition = { Bool = { "aws:SecureTransport" = "false" } }, Effect = "Deny", Principal = "*", Resource = ["arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap", "arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap/object/*"], Sid = "HttpsOnly" }]) && aws_s3control_multi_region_access_point_policy.this.details[0].name == "shop-dev-files"
    error_message = "No other account has access."
  }
}

run "other_account_and_name" {
  command   = apply
  state_key = "other"

  variables {
    access_point_name = "abc"
    name              = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    buckets           = { eu-west-1 = { name = "files-ireland" }, us-east-1 = { name = "files-virginia", account_id = "444455556666" } }
  }

  assert {
    condition     = aws_s3control_multi_region_access_point.this.details[0].name == "abc" && contains([for bucket in aws_s3control_multi_region_access_point.this.details[0].region : bucket.bucket_account_id], "444455556666")
    error_message = "An own name and a bucket of another account."
  }
}

run "most_regions" {
  command   = apply
  state_key = "most"

  variables {
    buckets = { for region in ["us-east-1", "us-east-2", "us-west-1", "us-west-2", "ap-south-1", "ap-northeast-1", "ap-northeast-2", "ap-northeast-3", "ap-southeast-1", "ap-southeast-2", "ca-central-1", "eu-central-1", "eu-west-1", "eu-west-2", "eu-west-3", "eu-north-1", "sa-east-1"] : region => { name = "files-${region}" } }
  }

  assert {
    condition     = length(aws_s3control_multi_region_access_point_routes.this.route) == 17
    error_message = "17 Regions are allowed."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    buckets = { eu-west-1 = { name = "files-ireland", account_id = null, kms_key_arn = null, active = null }, us-east-1 = { name = "files-virginia" } }
    allow   = { partner = { principal_arns = ["arn:aws:iam::444455556666:role/a"], access = null, prefix = null } }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement[1].Resource) == jsonencode(["arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap/object/*"]) && !contains(jsondecode(aws_s3control_multi_region_access_point_policy.this.details[0].policy).Statement[1].Action, "s3:PutObject") && length(jsondecode(output.reader_policy_json).Statement) == 4
    error_message = "Null must be the same as not set."
  }
}

run "china_fails" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  expect_failures = [aws_s3control_multi_region_access_point.this]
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

run "name_characters_fails" {
  command = plan

  variables {
    name = "a_b"
  }

  expect_failures = [var.name]
}

run "name_end_fails" {
  command = plan

  variables {
    name = "a-"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "access_point_name_fails" {
  command = plan

  variables {
    access_point_name = "-abc"
  }

  expect_failures = [var.access_point_name]
}

run "access_point_name_short_fails" {
  command = plan

  variables {
    access_point_name = "ab"
  }

  expect_failures = [var.access_point_name]
}

run "access_point_name_long_fails" {
  command = plan

  variables {
    access_point_name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.access_point_name]
}

run "buckets_one_fails" {
  command = plan

  variables {
    buckets = { eu-west-1 = { name = "files" } }
  }

  expect_failures = [var.buckets]
}

run "buckets_region_fails" {
  command = plan

  variables {
    buckets = { ireland = { name = "files-a" }, us-east-1 = { name = "files-b" } }
  }

  expect_failures = [var.buckets]
}

run "buckets_name_fails" {
  command = plan

  variables {
    buckets = { eu-west-1 = { name = "arn:aws:s3:::x" }, us-east-1 = { name = "files-virginia" } }
  }

  expect_failures = [var.buckets]
}

run "buckets_account_fails" {
  command = plan

  variables {
    buckets = { eu-west-1 = { name = "files-a", account_id = "1" }, us-east-1 = { name = "files-virginia" } }
  }

  expect_failures = [var.buckets]
}

run "buckets_key_fails" {
  command = plan

  variables {
    buckets = { eu-west-1 = { name = "files-a", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }, us-east-1 = { name = "files-virginia" } }
  }

  expect_failures = [var.buckets]
}

run "buckets_all_passive_fails" {
  command = plan

  variables {
    buckets = { eu-west-1 = { name = "files-a", active = false }, us-east-1 = { name = "files-virginia", active = false } }
  }

  expect_failures = [var.buckets]
}

run "failover_region_fails" {
  command = plan

  variables {
    failover_region = "eu-central-1"
  }

  expect_failures = [var.failover_region]
}

run "allow_label_fails" {
  command = plan

  variables {
    allow = { A = { principal_arns = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.allow]
}

run "allow_access_fails" {
  command = plan

  variables {
    allow = { a = { principal_arns = ["arn:aws:iam::444455556666:root"], access = "all" } }
  }

  expect_failures = [var.allow]
}

run "allow_prefix_fails" {
  command = plan

  variables {
    allow = { a = { principal_arns = ["arn:aws:iam::444455556666:root"], prefix = "/a" } }
  }

  expect_failures = [var.allow]
}

run "allow_everybody_fails" {
  command = plan

  variables {
    allow = { a = { principal_arns = ["*"] } }
  }

  expect_failures = [var.allow]
}

run "allow_nobody_fails" {
  command = plan

  variables {
    allow = { a = { principal_arns = [] } }
  }

  expect_failures = [var.allow]
}

run "allow_same_labels_fails" {
  command = plan

  variables {
    allow = { ab = { principal_arns = ["arn:aws:iam::444455556666:root"] }, a-b = { principal_arns = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.allow]
}

run "only_from_vpc_ids_fails" {
  command = plan

  variables {
    only_from_vpc_ids = ["x"]
  }

  expect_failures = [var.only_from_vpc_ids]
}

run "buckets_too_many_fails" {
  command = plan

  variables {
    buckets = { for region in ["us-east-1", "us-east-2", "us-west-1", "us-west-2", "ap-south-1", "ap-northeast-1", "ap-northeast-2", "ap-northeast-3", "ap-southeast-1", "ap-southeast-2", "ca-central-1", "eu-central-1", "eu-west-1", "eu-west-2", "eu-west-3", "eu-north-1", "sa-east-1", "af-south-1"] : region => { name = "files-${region}" } }
  }

  expect_failures = [var.buckets]
}
