variables {
  application        = "shop"
  environment        = "dev"
  name               = "main"
  bucket_arn         = "arn:aws:s3:::shop-files"
  kms_key_arn        = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  subnets            = { eu-west-1a = "subnet-0123456789abcdef0", eu-west-1b = "subnet-0123456789abcdef1" }
  security_group_ids = ["sg-0123456789abcdef0"]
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

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/sync" }
  }

  mock_resource "aws_s3files_file_system" {
    defaults = { id = "fs-0123456789abcdef0", arn = "arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0" }
  }

  mock_resource "aws_s3files_access_point" {
    defaults = { id = "fsap-0123456789abcdef0", arn = "arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_s3files_file_system.this.bucket == "arn:aws:s3:::shop-files" && aws_s3files_file_system.this.prefix == null && aws_s3files_file_system.this.accept_bucket_warning == null && aws_s3files_file_system.this.kms_key_id == var.kms_key_arn && aws_s3files_file_system.this.role_arn == "arn:aws:iam::111122223333:role/sync"
    error_message = "The whole bucket, with your key and the role of the module."
  }

  assert {
    condition     = jsonencode(aws_s3files_file_system.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-main" })
    error_message = "The four tags must be there."
  }

  assert {
    condition     = jsonencode([for rule in aws_s3files_synchronization_configuration.this.import_data_rule : [rule.prefix, rule.size_less_than, rule.trigger]]) == jsonencode([["", 131072, "ON_DIRECTORY_FIRST_ACCESS"]]) && one(aws_s3files_synchronization_configuration.this.expiration_data_rule).days_after_last_access == 30
    error_message = "The rules must be the defaults of AWS."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement) == jsonencode([{ Action = ["s3files-endpoint:ClientMount", "s3files-endpoint:ClientWrite", "s3files-endpoint:ClientRootAccess"], Effect = "Deny", Principal = { AWS = ["*"] }, Resource = "arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0", Sid = "OnlyFromTheVpc" }])
    error_message = "Nobody may connect from outside the VPC."
  }

  assert {
    condition     = jsonencode(keys(output.mount_target_ids)) == jsonencode(["eu-west-1a", "eu-west-1b"]) && aws_s3files_mount_target.this["eu-west-1a"].ip_address_type == "IPV4_ONLY" && aws_s3files_mount_target.this["eu-west-1b"].subnet_id == "subnet-0123456789abcdef1" && jsonencode(aws_s3files_mount_target.this["eu-west-1a"].security_groups) == jsonencode(["sg-0123456789abcdef0"])
    error_message = "An entrance in each zone."
  }

  assert {
    condition     = length(aws_s3files_access_point.this) + length(output.alarm_arns) + length(output.access_point_ids) + length(output.access_point_arns) == 0
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.id == "fs-0123456789abcdef0" && output.arn == "arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0" && output.sync_role_arn == "arn:aws:iam::111122223333:role/sync"
    error_message = "The outputs must be there."
  }
}

run "role_of_the_module" {
  command   = apply
  state_key = "all"

  assert {
    condition     = jsonencode(sort(keys(local.sync_statements))) == jsonencode(["ListBucket", "ManageChangeRule", "ReadRules", "SyncFiles", "UseBucketKeys"]) && jsonencode(local.sync_statements.SyncFiles.resources) == jsonencode(["arn:aws:s3:::shop-files/*"]) && jsonencode(local.sync_statements.ListBucket.resources) == jsonencode(["arn:aws:s3:::shop-files"])
    error_message = "The role needs the bucket, the key and the rule for changes."
  }

  assert {
    condition     = jsonencode(local.sync_statements.SyncFiles.actions) == jsonencode(["s3:AbortMultipartUpload", "s3:DeleteObject", "s3:DeleteObjectTagging", "s3:DeleteObjectVersion", "s3:DeleteObjectVersionTagging", "s3:GetObject", "s3:GetObjectAttributes", "s3:GetObjectTagging", "s3:GetObjectVersion", "s3:GetObjectVersionAttributes", "s3:GetObjectVersionTagging", "s3:ListMultipartUploadParts", "s3:PutObject", "s3:PutObjectTagging", "s3:PutObjectVersionTagging"]) && local.sync_statements.SyncFiles.conditions[0].values[0] == "111122223333"
    error_message = "Only reading, writing and deleting files, only in this account."
  }

  assert {
    condition     = jsonencode(local.sync_statements.UseBucketKeys.resources) == jsonencode([var.kms_key_arn]) && local.sync_statements.UseBucketKeys.conditions[0].values[0] == "s3.eu-west-1.amazonaws.com" && jsonencode(local.sync_statements.UseBucketKeys.conditions[1].values) == jsonencode(["arn:aws:s3:::shop-files", "arn:aws:s3:::shop-files/*"])
    error_message = "The key only through S3 and for this bucket."
  }

  assert {
    condition     = local.sync_statements.ManageChangeRule.resources[0] == "arn:aws:events:eu-west-1:111122223333:rule/DO-NOT-DELETE-S3-Files*" && local.sync_statements.ManageChangeRule.conditions[0].values[0] == "elasticfilesystem.amazonaws.com" && local.sync_statements.ReadRules.resources[0] == "arn:aws:events:eu-west-1:111122223333:rule/*"
    error_message = "Only the rule of S3 Files."
  }

  assert {
    condition     = length(module.sync_role) == 1 && terraform_data.region.output == "eu-west-1"
    error_message = "The module makes the role, with the Region in its name."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    tags                = { Team = "data", Name = "x" }
    prefix              = "data/"
    accept_large_bucket = true
    bucket_kms_key_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"]
    ip_type             = "dualstack"
    allow_outside_vpc   = true
    cache               = { max_bytes = 0, load_on = "file", unused_days = 1, folders = { "hot/" = { max_bytes = 52673613135872 }, "cold/" = { load_on = "file" } } }
    access_points       = { app = {}, reports = { path = "/data/reports", uid = 5, gid = 6, secondary_gids = [7], permissions = "0700" } }
    blocked_role_arns   = ["arn:aws:iam::111122223333:role/blocked"]
    clients = {
      app        = { role_arns = ["arn:aws:iam::111122223333:role/app"], root = true }
      report-job = { role_arns = ["arn:aws:iam::444455556666:role/report"], write = false, access_points = ["reports"] }
    }
    sync_role = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
    alarms    = { create = true, disabled = ["stored_bytes"], thresholds = { export_late = 60 } }
  }

  assert {
    condition     = aws_s3files_file_system.this.prefix == "data/" && aws_s3files_file_system.this.accept_bucket_warning && aws_s3files_file_system.this.tags["Name"] == "shop-dev-main" && aws_s3files_file_system.this.tags["Team"] == "data"
    error_message = "The settings must reach AWS."
  }

  assert {
    condition     = jsonencode({ for rule in aws_s3files_synchronization_configuration.this.import_data_rule : rule.prefix => [rule.size_less_than, rule.trigger] }) == jsonencode({ "data/" = [0, "ON_FILE_ACCESS"], "data/cold/" = [131072, "ON_FILE_ACCESS"], "data/hot/" = [52673613135872, "ON_DIRECTORY_FIRST_ACCESS"] }) && one(aws_s3files_synchronization_configuration.this.expiration_data_rule).days_after_last_access == 1
    error_message = "Folders are below the prefix."
  }

  assert {
    condition     = aws_s3files_access_point.this["app"].root_directory[0].path == "/app" && aws_s3files_access_point.this["app"].posix_user[0].uid == 1000 && aws_s3files_access_point.this["app"].posix_user[0].secondary_gids == null && aws_s3files_access_point.this["app"].tags["Name"] == "shop-dev-main-app"
    error_message = "An access point has good defaults."
  }

  assert {
    condition     = aws_s3files_access_point.this["reports"].root_directory[0].path == "/data/reports" && aws_s3files_access_point.this["reports"].root_directory[0].creation_permissions[0].permissions == "0700" && aws_s3files_access_point.this["reports"].root_directory[0].creation_permissions[0].owner_uid == 5 && aws_s3files_access_point.this["reports"].root_directory[0].creation_permissions[0].owner_gid == 6 && aws_s3files_access_point.this["reports"].posix_user[0].gid == 6 && jsonencode(aws_s3files_access_point.this["reports"].posix_user[0].secondary_gids) == "[7]"
    error_message = "Each app has its folder and user."
  }

  assert {
    condition     = jsonencode([for statement in jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement : statement.Sid]) == jsonencode(["BlockedRoles", "AllowApp", "AllowReportJob", "DenyReportJob", "SessionApp", "SessionReportJob"])
    error_message = "The policy has one statement for each rule."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement[0].Principal.AWS) == jsonencode(["arn:aws:iam::111122223333:role/blocked"]) && jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement[0].Effect == "Deny" && length(jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement[0].Action) == 6
    error_message = "A blocked role may do nothing."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement[1].Action) == jsonencode(["s3files:ClientMount", "s3files:ClientWrite", "s3files:ClientRootAccess", "s3files-endpoint:ClientMount", "s3files-endpoint:ClientWrite", "s3files-endpoint:ClientRootAccess"]) && !can(jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement[1].Condition)
    error_message = "The first client may do everything."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement[2].Action) == jsonencode(["s3files:ClientMount", "s3files-endpoint:ClientMount"]) && jsonencode(jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement[2].Condition) == jsonencode({ StringEquals = { "s3files:AccessPointArn" = ["arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0"] } }) && jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement[3].Effect == "Deny" && length(jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement[3].Action) == 6 && jsonencode(jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement[3].Condition) == jsonencode({ StringNotEquals = { "s3files:AccessPointArn" = ["arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0"] } })
    error_message = "The second one may only read, and only through its access point."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement[5]) == jsonencode({ Action = ["s3files:CreateMountSession"], Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:role/report"] }, Resource = "arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0", Sid = "SessionReportJob" })
    error_message = "The mount helper needs a session."
  }

  assert {
    condition     = jsonencode(local.sync_statements.SyncFiles.resources) == jsonencode(["arn:aws:s3:::shop-files/data/*"]) && length(local.sync_statements.UseBucketKeys.resources) == 2
    error_message = "The role may use only the prefix, and both keys."
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["export_failures", "export_late", "import_failures", "import_late", "lost_files"]) && local.alarms["export_late"].threshold == 60 && local.alarms["import_late"].threshold == 3600 && local.alarms["lost_files"].namespace == "AWS/S3/Files" && jsonencode(local.alarms["lost_files"].dimensions) == jsonencode({ FileSystemId = "fs-0123456789abcdef0" })
    error_message = "All alarms but one."
  }

  assert {
    condition     = jsonencode(jsondecode(output.writer_policy_json).Statement[0].Action) == jsonencode(["s3files:CreateMountSession", "s3files:ClientMount", "s3files:ClientWrite", "s3files-endpoint:ClientMount", "s3files-endpoint:ClientWrite"]) && jsonencode(jsondecode(output.reader_policy_json).Statement[1].Resource) == jsonencode(["arn:aws:s3:::shop-files/data/*"])
    error_message = "The policies must fit the way in and the prefix."
  }
}

run "access_point_for_everything" {
  command = plan

  variables {
    access_points = { all = { path = "/" } }
  }

  assert {
    condition     = aws_s3files_access_point.this["all"].root_directory[0].path == "/" && length(aws_s3files_access_point.this["all"].root_directory[0].creation_permissions) == 0 && aws_s3files_access_point.this["all"].posix_user[0].uid == 1000
    error_message = "A function must be able to see all files. AWS makes no folder for it."
  }
}

run "ip_type_makes_new_entrances" {
  command   = apply
  state_key = "all"

  variables {
    ip_type = "ipv6"
  }

  assert {
    condition     = aws_s3files_mount_target.this["eu-west-1a"].ip_address_type == "IPV6_ONLY" && terraform_data.ip_type.output == "ipv6"
    error_message = "A new type must reach the entrances."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_s3files_file_system.this.bucket == "arn:aws:s3:::shop-files" && aws_s3files_file_system.this.prefix == null && aws_s3files_file_system.this.accept_bucket_warning == null && aws_s3files_file_system.this.kms_key_id == var.kms_key_arn && aws_s3files_file_system.this.role_arn == "arn:aws:iam::111122223333:role/sync"
    error_message = "The whole bucket, with your key and the role of the module."
  }

  assert {
    condition     = jsonencode(aws_s3files_file_system.this.tags) == jsonencode({ Application = "shop", Environment = "dev", ManagedBy = "Terraform", Name = "shop-dev-main" })
    error_message = "The four tags must be there."
  }

  assert {
    condition     = jsonencode([for rule in aws_s3files_synchronization_configuration.this.import_data_rule : [rule.prefix, rule.size_less_than, rule.trigger]]) == jsonencode([["", 131072, "ON_DIRECTORY_FIRST_ACCESS"]]) && one(aws_s3files_synchronization_configuration.this.expiration_data_rule).days_after_last_access == 30
    error_message = "The rules must be the defaults of AWS."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement) == jsonencode([{ Action = ["s3files-endpoint:ClientMount", "s3files-endpoint:ClientWrite", "s3files-endpoint:ClientRootAccess"], Effect = "Deny", Principal = { AWS = ["*"] }, Resource = "arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0", Sid = "OnlyFromTheVpc" }])
    error_message = "Nobody may connect from outside the VPC."
  }

  assert {
    condition     = jsonencode(keys(output.mount_target_ids)) == jsonencode(["eu-west-1a", "eu-west-1b"]) && aws_s3files_mount_target.this["eu-west-1a"].ip_address_type == "IPV4_ONLY" && aws_s3files_mount_target.this["eu-west-1b"].subnet_id == "subnet-0123456789abcdef1" && jsonencode(aws_s3files_mount_target.this["eu-west-1a"].security_groups) == jsonencode(["sg-0123456789abcdef0"])
    error_message = "An entrance in each zone."
  }

  assert {
    condition     = length(aws_s3files_access_point.this) + length(output.alarm_arns) + length(output.access_point_ids) + length(output.access_point_arns) == 0
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.id == "fs-0123456789abcdef0" && output.arn == "arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0" && output.sync_role_arn == "arn:aws:iam::111122223333:role/sync"
    error_message = "The outputs must be there."
  }
}

run "policies_for_roles" {
  command   = apply
  state_key = "all"

  assert {
    condition     = jsonencode(jsondecode(output.reader_policy_json).Statement[0]) == jsonencode({ Action = ["s3files:ClientMount"], Effect = "Allow", Resource = ["arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0"], Sid = "UseFileSystem" })
    error_message = "A reader only mounts."
  }

  assert {
    condition     = jsonencode(jsondecode(output.writer_policy_json).Statement[0].Action) == jsonencode(["s3files:ClientMount", "s3files:ClientWrite"])
    error_message = "A writer also writes."
  }

  assert {
    condition     = jsonencode(jsondecode(output.reader_policy_json).Statement[3]) == jsonencode({ Action = ["kms:Decrypt"], Condition = { StringEquals = { "kms:ViaService" = "s3.eu-west-1.amazonaws.com" } }, Effect = "Allow", Resource = [var.kms_key_arn], Sid = "DecryptFiles" }) && jsondecode(output.reader_policy_json).Statement[2].Action[0] == "s3:ListBucket"
    error_message = "Big files come directly from the bucket."
  }
}

run "no_network" {
  command   = apply
  state_key = "none"

  variables {
    encryption         = "aws_key"
    kms_key_arn        = null
    subnets            = {}
    security_group_ids = []
    allow_outside_vpc  = true
    sync_role          = { role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  assert {
    condition     = length(aws_s3files_mount_target.this) + length(aws_s3files_file_system_policy.this) + length(data.aws_kms_key.this) + length(module.sync_role) == 0 && aws_s3files_file_system.this.role_arn == "arn:aws:iam::111122223333:role/own" && output.sync_role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "Without a VPC, with an own role and the key of AWS."
  }

  assert {
    condition     = !contains(keys(local.sync_statements), "UseBucketKeys") && length(jsondecode(output.reader_policy_json).Statement) == 3
    error_message = "No key, no rights for keys."
  }
}

run "aws_key_with_bucket_key" {
  command   = apply
  state_key = "bucket"

  variables {
    encryption          = "aws_key"
    kms_key_arn         = null
    bucket_kms_key_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"]
  }

  assert {
    condition     = jsonencode(local.sync_statements.UseBucketKeys.resources) == jsonencode(var.bucket_kms_key_arns)
    error_message = "The key of the bucket must still be allowed."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    prefix        = null
    cache         = { max_bytes = null, load_on = null, unused_days = null, folders = null }
    access_points = { app = { path = null, uid = null, gid = null, secondary_gids = null, permissions = null } }
    clients       = { app = { role_arns = ["arn:aws:iam::111122223333:role/app"], write = null, root = null, access_points = null } }
    sync_role     = { role = null, managed_policy_arns = null, permissions_boundary_arn = null }
    alarms        = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = one(aws_s3files_synchronization_configuration.this.import_data_rule).size_less_than == 131072 && aws_s3files_access_point.this["app"].posix_user[0].uid == 1000 && jsonencode(jsondecode(aws_s3files_file_system_policy.this[0].policy).Statement[1].Action) == jsonencode(["s3files:ClientMount", "s3files:ClientWrite"]) && length(output.alarm_arns) == 0
    error_message = "Null must be the same as not set."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = module.sync_role[0].data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    bucket_arn  = "arn:aws-cn:s3:::shop-files"
  }

  assert {
    condition     = local.sync_statements.UseBucketKeys.conditions[0].values[0] == "s3.cn-north-1.amazonaws.com.cn" && local.sync_statements.ReadRules.resources[0] == "arn:aws-cn:events:cn-north-1:111122223333:rule/*" && jsondecode(output.reader_policy_json).Statement[1].Resource[0] == "arn:aws-cn:s3:::shop-files/*"
    error_message = "ARNs must have the right partition."
  }
}

run "other_region_fails" {
  command   = plan
  state_key = "all"

  override_data {
    target = data.aws_region.current
    values = { region = "eu-central-1" }
  }

  expect_failures = [terraform_data.region]
}

run "disabled_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "PendingDeletion", enabled = false, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "signing_key_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "SIGN_VERIFY", key_spec = "RSA_2048", key_manager = "CUSTOMER" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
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
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(200) : "a"])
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

run "bucket_arn_fails" {
  command = plan

  variables {
    bucket_arn = "shop-files"
  }

  expect_failures = [var.bucket_arn]
}

run "bucket_kms_key_arns_fails" {
  command = plan

  variables {
    bucket_kms_key_arns = ["alias/x"]
  }

  expect_failures = [var.bucket_kms_key_arns]
}

run "prefix_without_end_fails" {
  command = plan

  variables {
    prefix = "data"
  }

  expect_failures = [var.prefix]
}

run "prefix_start_fails" {
  command = plan

  variables {
    prefix = "/data/"
  }

  expect_failures = [var.prefix]
}

run "prefix_double_fails" {
  command = plan

  variables {
    prefix = "data//x/"
  }

  expect_failures = [var.prefix]
}

run "prefix_length_fails" {
  command = plan

  variables {
    prefix = "${join("", [for index in range(1024) : "a"])}/"
  }

  expect_failures = [var.prefix]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "none"
  }

  expect_failures = [var.encryption]
}

run "kms_key_arn_fails" {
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

run "subnets_fails" {
  command = plan

  variables {
    subnets = { a = "x" }
  }

  expect_failures = [var.subnets]
}

run "subnets_missing_fails" {
  command = plan

  variables {
    subnets            = {}
    security_group_ids = []
  }

  expect_failures = [var.subnets]
}

run "security_group_ids_fails" {
  command = plan

  variables {
    security_group_ids = ["x"]
  }

  expect_failures = [var.security_group_ids]
}

run "security_group_ids_missing_fails" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "security_group_ids_count_fails" {
  command = plan

  variables {
    security_group_ids = [for index in range(17) : "sg-0123456789abcde${format("%02d", index)}"]
  }

  expect_failures = [var.security_group_ids]
}

run "ip_type_fails" {
  command = plan

  variables {
    ip_type = "x"
  }

  expect_failures = [var.ip_type]
}

run "cache_bytes_fails" {
  command = plan

  variables {
    cache = { max_bytes = -1 }
  }

  expect_failures = [var.cache]
}

run "cache_too_many_bytes_fails" {
  command = plan

  variables {
    cache = { max_bytes = 52673613135873 }
  }

  expect_failures = [var.cache]
}

run "cache_load_on_fails" {
  command = plan

  variables {
    cache = { load_on = "x" }
  }

  expect_failures = [var.cache]
}

run "cache_folder_rule_fails" {
  command = plan

  variables {
    cache = { folders = { "a/" = { load_on = "x" } } }
  }

  expect_failures = [var.cache]
}

run "cache_days_fails" {
  command = plan

  variables {
    cache = { unused_days = 0 }
  }

  expect_failures = [var.cache]
}

run "cache_days_high_fails" {
  command = plan

  variables {
    cache = { unused_days = 366 }
  }

  expect_failures = [var.cache]
}

run "cache_folder_name_fails" {
  command = plan

  variables {
    cache = { folders = { "a" = {} } }
  }

  expect_failures = [var.cache]
}

run "cache_folder_count_fails" {
  command = plan

  variables {
    cache = { folders = { for index in range(10) : "f${index}/" => {} } }
  }

  expect_failures = [var.cache]
}

run "access_points_path_fails" {
  command = plan

  variables {
    access_points = { a = { path = "a" } }
  }

  expect_failures = [var.access_points]
}

run "access_points_dot_fails" {
  command = plan

  variables {
    access_points = { a = { path = "/.a" } }
  }

  expect_failures = [var.access_points]
}

run "access_points_depth_fails" {
  command = plan

  variables {
    access_points = { a = { path = "/a/b/c/d/e" } }
  }

  expect_failures = [var.access_points]
}

run "access_points_permissions_fails" {
  command = plan

  variables {
    access_points = { a = { permissions = "999" } }
  }

  expect_failures = [var.access_points]
}

run "access_points_uid_fails" {
  command = plan

  variables {
    access_points = { a = { uid = 4294967296 } }
  }

  expect_failures = [var.access_points]
}

run "clients_role_fails" {
  command = plan

  variables {
    clients = { a = { role_arns = ["x"] } }
  }

  expect_failures = [var.clients]
}

run "clients_access_point_fails" {
  command = plan

  variables {
    clients = { a = { role_arns = ["arn:aws:iam::111122223333:role/a"], access_points = ["x"] } }
  }

  expect_failures = [var.clients]
}

run "clients_twice_fails" {
  command = plan

  variables {
    clients = { a = { role_arns = ["arn:aws:iam::111122223333:role/a"] }, b = { role_arns = ["arn:aws:iam::111122223333:role/a"] } }
  }

  expect_failures = [var.clients]
}

run "blocked_role_arns_fails" {
  command = plan

  variables {
    blocked_role_arns = ["x"]
  }

  expect_failures = [var.blocked_role_arns]
}

run "blocked_and_client_fails" {
  command = plan

  variables {
    blocked_role_arns = ["arn:aws:iam::111122223333:role/a"]
    clients           = { a = { role_arns = ["arn:aws:iam::111122223333:role/a"] } }
  }

  expect_failures = [var.blocked_role_arns]
}

run "sync_role_fails" {
  command = plan

  variables {
    sync_role = { role = { arn = "x" } }
  }

  expect_failures = [var.sync_role]
}

run "sync_role_two_fails" {
  command = plan

  variables {
    sync_role = { role = { arn = "arn:aws:iam::111122223333:role/a" }, permissions_boundary_arn = "arn:aws:iam::111122223333:policy/b" }
  }

  expect_failures = [var.sync_role]
}

run "sync_role_policy_fails" {
  command = plan

  variables {
    sync_role = { managed_policy_arns = ["x"] }
  }

  expect_failures = [var.sync_role]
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
    alarms = { thresholds = { lost_files = 0 } }
  }

  expect_failures = [var.alarms]
}
