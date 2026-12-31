variables {
  application = "platform"
  environment = "dev"
  name        = "logs"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      multi_region   = false
    }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/service-role/mocked" }
  }

  mock_resource "aws_securitylake_data_lake" {
    defaults = {
      arn           = "arn:aws:securitylake:us-east-1:111122223333:data-lake/default"
      s3_bucket_arn = "arn:aws:s3:::aws-security-data-lake-mocked"
    }
  }

  mock_resource "aws_securitylake_custom_log_source" {
    defaults = { provider_details = [{ role_arn = "arn:aws:iam::111122223333:role/AmazonSecurityLake-Provider-OKTA", location = "s3://aws-security-data-lake-mocked/ext/OKTA/" }] }
  }

  mock_resource "aws_securitylake_subscriber" {
    defaults = {
      id                  = "sub-1"
      role_arn            = "arn:aws:iam::111122223333:role/AmazonSecurityLake-sub-1"
      resource_share_arn  = "arn:aws:ram:us-east-1:111122223333:resource-share/1"
      resource_share_name = "LakeFormation-1"
    }
  }

  mock_resource "aws_securitylake_subscriber_notification" {
    defaults = { subscriber_endpoint = "arn:aws:sqs:us-east-1:111122223333:AmazonSecurityLake-sub-1" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_securitylake_data_lake.this.configuration[0].region == "us-east-1" && aws_securitylake_data_lake.this.configuration[0].encryption_configuration[0].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && length(aws_securitylake_data_lake.this.configuration[0].replication_configuration) == 0
    error_message = "One data lake in the Region of the provider, with your key and no copy."
  }

  assert {
    condition     = aws_securitylake_data_lake.this.configuration[0].lifecycle_configuration[0].expiration[0].days == 365 && length(aws_securitylake_data_lake.this.configuration[0].lifecycle_configuration[0].transition) == 0
    error_message = "Logs are deleted after a year."
  }

  assert {
    condition     = length(aws_securitylake_data_lake.other) == 0 && length(aws_securitylake_aws_log_source.this) == 0 && length(aws_securitylake_custom_log_source.this) == 0 && length(aws_securitylake_subscriber.this) == 0 && length(aws_securitylake_subscriber_notification.this) == 0 && length(module.replication_role) == 0 && length(module.crawler_role) == 0 && length(module.notification_role) == 0 && length(output.alarm_arns) == 0
    error_message = "Everything else is off: no other account can read."
  }

  assert {
    condition     = aws_securitylake_data_lake.this.tags == tomap({ Application = "platform", Environment = "dev", Name = "platform-dev-logs", ManagedBy = "Terraform" })
    error_message = "The data lake must have the governance tags."
  }

  assert {
    condition     = aws_securitylake_data_lake.this.meta_store_manager_role_arn == module.metastore_role[0].arn && output.metastore_role_arn == module.metastore_role[0].arn && module.metastore_role[0].name == "AmazonSecurityLakeMetaStoreManagerV2"
    error_message = "The role must have the name that AWS expects."
  }

  assert {
    condition     = output.arn == "arn:aws:securitylake:us-east-1:111122223333:data-lake/default" && output.bucket_arns == tomap({ us-east-1 = "arn:aws:s3:::aws-security-data-lake-mocked" }) && length(output.subscribers) == 0 && length(output.custom_sources) == 0
    error_message = "The outputs must name the data lake and its bucket."
  }
}

run "nulls" {
  command = apply

  variables {
    tags           = null
    encryption     = null
    retention      = null
    other_regions  = null
    sources        = null
    custom_sources = null
    subscribers    = null
    roles          = null
    alarms         = null
  }

  assert {
    condition     = length(aws_securitylake_data_lake.other) == 0 && length(aws_securitylake_aws_log_source.this) == 0 && length(aws_securitylake_custom_log_source.this) == 0 && length(aws_securitylake_subscriber.this) == 0 && length(aws_securitylake_subscriber_notification.this) == 0 && length(module.replication_role) == 0 && length(module.crawler_role) == 0 && length(module.notification_role) == 0 && length(output.alarm_arns) == 0 && aws_securitylake_data_lake.this.configuration[0].lifecycle_configuration[0].expiration[0].days == 365
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  variables {
    retention = { delete_after_days = null, move_after_days = null }
    sources   = { ROUTE53 = { accounts = null, regions = null, version = null } }
    roles     = { metastore = null, replication = { role = null, managed_policy_arns = null, permissions_boundary_arn = null } }
    alarms    = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = aws_securitylake_data_lake.this.configuration[0].lifecycle_configuration[0].expiration[0].days == 365 && aws_securitylake_aws_log_source.this["ROUTE53"].source[0].source_version == "2.0" && length(module.metastore_role) == 1
    error_message = "null fields must use the defaults."
  }
}

run "retention" {
  command = apply

  variables {
    retention = { delete_after_days = 400, move_after_days = { STANDARD_IA = 30, GLACIER_IR = 90 } }
    tags      = { Team = "security", Name = "wrong" }
  }

  assert {
    condition     = aws_securitylake_data_lake.this.configuration[0].lifecycle_configuration[0].expiration[0].days == 400 && { for move in aws_securitylake_data_lake.this.configuration[0].lifecycle_configuration[0].transition : move.storage_class => move.days } == { STANDARD_IA = 30, GLACIER_IR = 90 }
    error_message = "Retention and moves must reach AWS."
  }

  assert {
    condition     = aws_securitylake_data_lake.this.tags["Team"] == "security" && aws_securitylake_data_lake.this.tags["Name"] == "platform-dev-logs"
    error_message = "The governance tags must win."
  }
}

run "forever" {
  command = apply

  variables {
    retention = { delete_after_days = 0 }
  }

  assert {
    condition     = length(aws_securitylake_data_lake.this.configuration[0].lifecycle_configuration) == 0
    error_message = "0 keeps the logs forever."
  }
}

run "forever_with_move" {
  command = apply

  variables {
    retention = { delete_after_days = 0, move_after_days = { DEEP_ARCHIVE = 1 } }
  }

  assert {
    condition     = length(aws_securitylake_data_lake.this.configuration[0].lifecycle_configuration[0].expiration) == 0 && length(aws_securitylake_data_lake.this.configuration[0].lifecycle_configuration[0].transition) == 1
    error_message = "Moves work without a deletion."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption     = "aws_key"
    kms_key_arn    = null
    other_regions  = { eu-west-1 = { copy_to_main_region = true } }
    custom_sources = { OKTA = { principal = "444455556666", external_id = "okta" } }
  }

  assert {
    condition     = aws_securitylake_data_lake.this.configuration[0].encryption_configuration[0].kms_key_id == "S3_MANAGED_KEY" && aws_securitylake_data_lake.other["eu-west-1"].configuration[0].encryption_configuration[0].kms_key_id == "S3_MANAGED_KEY" && length(data.aws_kms_key.this) == 0
    error_message = "aws_key uses the key of S3 in all Regions."
  }

  assert {
    condition     = toset(keys(local.replication_statements)) == toset(["ReadSource", "WriteCopy"]) && toset(keys(local.crawler_statements["OKTA"])) == toset(["ReadFiles"])
    error_message = "No role needs a key."
  }
}

run "regions" {
  command   = apply
  state_key = "regions"

  variables {
    other_regions = {
      eu-west-1      = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", copy_to_main_region = true, retention = { delete_after_days = 30 } }
      ap-southeast-2 = { kms_key_arn = "arn:aws:kms:ap-southeast-2:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
  }

  assert {
    condition     = aws_securitylake_data_lake.other["eu-west-1"].configuration[0].region == "eu-west-1" && aws_securitylake_data_lake.other["eu-west-1"].configuration[0].encryption_configuration[0].kms_key_id == "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_securitylake_data_lake.other["eu-west-1"].configuration[0].lifecycle_configuration[0].expiration[0].days == 30
    error_message = "Each Region has its own key and retention."
  }

  assert {
    condition     = aws_securitylake_data_lake.other["eu-west-1"].configuration[0].replication_configuration[0].regions == toset(["us-east-1"]) && aws_securitylake_data_lake.other["eu-west-1"].configuration[0].replication_configuration[0].role_arn == module.replication_role[0].arn && module.replication_role[0].name == "AmazonSecurityLakeS3ReplicationRole"
    error_message = "Ireland copies to the main Region."
  }

  assert {
    condition     = length(aws_securitylake_data_lake.other["ap-southeast-2"].configuration[0].replication_configuration) == 0 && aws_securitylake_data_lake.other["ap-southeast-2"].configuration[0].lifecycle_configuration[0].expiration[0].days == 365
    error_message = "Sydney copies nothing, and has the general retention."
  }

  assert {
    condition     = { for region, key in data.aws_kms_key.this : region => [key.region, key.key_id] } == { us-east-1 = ["us-east-1", "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], eu-west-1 = ["eu-west-1", "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"], ap-southeast-2 = ["ap-southeast-2", "arn:aws:kms:ap-southeast-2:111122223333:key/11111111-1111-4111-8111-111111111111"] }
    error_message = "Each key is checked in its own Region."
  }

  assert {
    condition     = local.replication_statements.ReadSource.resources == ["arn:aws:s3:::aws-security-data-lake-eu-west-1-*", "arn:aws:s3:::aws-security-data-lake-eu-west-1-*/*"] && local.replication_statements.WriteCopy.resources == ["arn:aws:s3:::aws-security-data-lake-us-east-1-*/*"]
    error_message = "The role reads only copied Regions, and writes only to the main one."
  }

  assert {
    condition     = local.replication_statements.DecryptSource.resources == ["arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"] && local.replication_statements.EncryptCopy.resources == ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] && local.replication_statements.DecryptSource.conditions[0].values == ["s3.eu-west-1.amazonaws.com"] && local.replication_statements.EncryptCopy.conditions[1].values == ["arn:aws:s3:::aws-security-data-lake-us-east-1-*"]
    error_message = "The role decrypts with the source key and encrypts with the main one."
  }

  assert {
    condition     = toset(keys(output.bucket_arns)) == toset(["us-east-1", "eu-west-1", "ap-southeast-2"])
    error_message = "Each Region has a bucket."
  }
}

run "regions_off" {
  command   = apply
  state_key = "regions"

  assert {
    condition     = length(aws_securitylake_data_lake.other) == 0 && length(module.replication_role) == 0 && aws_securitylake_data_lake.this.configuration[0].region == "us-east-1"
    error_message = "The other Regions go, and the main one stays."
  }
}

run "sources" {
  command   = apply
  state_key = "sources"

  variables {
    other_regions = {
      eu-west-1      = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", copy_to_main_region = true, retention = { delete_after_days = 30 } }
      ap-southeast-2 = { kms_key_arn = "arn:aws:kms:ap-southeast-2:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
    sources = {
      ROUTE53  = {}
      VPC_FLOW = { accounts = ["444455556666", "777788889999"], regions = ["eu-west-1"], version = "1.0" }
    }
  }

  assert {
    condition     = aws_securitylake_aws_log_source.this["ROUTE53"].source[0].source_name == "ROUTE53" && aws_securitylake_aws_log_source.this["ROUTE53"].source[0].source_version == "2.0" && aws_securitylake_aws_log_source.this["ROUTE53"].source[0].regions == toset(["us-east-1", "eu-west-1", "ap-southeast-2"])
    error_message = "By default a source collects in every Region of the data lake."
  }

  assert {
    condition     = aws_securitylake_aws_log_source.this["VPC_FLOW"].source[0].accounts == toset(["444455556666", "777788889999"]) && aws_securitylake_aws_log_source.this["VPC_FLOW"].source[0].regions == toset(["eu-west-1"]) && aws_securitylake_aws_log_source.this["VPC_FLOW"].source[0].source_version == "1.0"
    error_message = "Accounts, Regions and version must reach AWS."
  }
}

run "sources_off" {
  command   = apply
  state_key = "sources"

  assert {
    condition     = length(aws_securitylake_aws_log_source.this) == 0
    error_message = "No source is left."
  }
}

run "all_sources" {
  command = plan

  variables {
    sources = { CLOUD_TRAIL_MGMT = {}, EKS_AUDIT = {}, LAMBDA_EXECUTION = {}, ROUTE53 = {}, S3_DATA = {}, SH_FINDINGS = {}, VPC_FLOW = {}, WAF = {} }
  }

  assert {
    condition     = length(aws_securitylake_aws_log_source.this) == 8
    error_message = "All eight sources of AWS must work."
  }
}

run "custom_sources" {
  command   = apply
  state_key = "custom"

  variables {
    other_regions = {
      eu-west-1      = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", copy_to_main_region = true, retention = { delete_after_days = 30 } }
      ap-southeast-2 = { kms_key_arn = "arn:aws:kms:ap-southeast-2:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
    custom_sources = {
      OKTA = { principal = "444455556666", external_id = "okta-1", event_classes = ["AUTHENTICATION"], regions = ["us-east-1", "eu-west-1"], version = "2.1" }
      dns  = { principal = "appfabric.amazonaws.com", external_id = "dns-1" }
    }
  }

  assert {
    condition     = toset(keys(aws_securitylake_custom_log_source.this)) == toset(["OKTA-us-east-1", "OKTA-eu-west-1", "dns-us-east-1"]) && aws_securitylake_custom_log_source.this["OKTA-eu-west-1"].region == "eu-west-1" && aws_securitylake_custom_log_source.this["OKTA-eu-west-1"].source_name == "OKTA" && aws_securitylake_custom_log_source.this["OKTA-eu-west-1"].source_version == "2.1" && aws_securitylake_custom_log_source.this["OKTA-eu-west-1"].event_classes == toset(["AUTHENTICATION"])
    error_message = "A custom source is made in each of its Regions."
  }

  assert {
    condition     = aws_securitylake_custom_log_source.this["dns-us-east-1"].source_version == "1.0" && aws_securitylake_custom_log_source.this["dns-us-east-1"].configuration[0].provider_identity[0].principal == "appfabric.amazonaws.com" && aws_securitylake_custom_log_source.this["OKTA-us-east-1"].configuration[0].provider_identity[0].external_id == "okta-1" && aws_securitylake_custom_log_source.this["OKTA-us-east-1"].configuration[0].crawler_configuration[0].role_arn == module.crawler_role["OKTA"].arn
    error_message = "The writer and the crawler role must reach AWS."
  }

  assert {
    condition     = module.crawler_role["OKTA"].name == "AmazonSecurityLakeCustomDataGlueCrawler-OKTA" && local.crawler_statements["dns"].ReadFiles.resources == ["arn:aws:s3:::aws-security-data-lake-mocked/ext/dns/*"] && local.crawler_statements["dns"].UseKeys.resources == ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"]
    error_message = "Each crawler reads only the folder of its own source."
  }

  assert {
    condition     = output.custom_sources["OKTA-eu-west-1"] == { role_arn = "arn:aws:iam::111122223333:role/AmazonSecurityLake-Provider-OKTA", location = "s3://aws-security-data-lake-mocked/ext/OKTA/" }
    error_message = "The writer needs its role and folder."
  }
}

run "custom_sources_off" {
  command   = apply
  state_key = "custom"

  assert {
    condition     = length(aws_securitylake_custom_log_source.this) == 0 && length(module.crawler_role) == 0
    error_message = "No custom source and no crawler role is left."
  }
}

run "subscribers" {
  command   = apply
  state_key = "subs"

  variables {
    other_regions = {
      eu-west-1      = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", copy_to_main_region = true, retention = { delete_after_days = 30 } }
      ap-southeast-2 = { kms_key_arn = "arn:aws:kms:ap-southeast-2:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
    custom_sources = {
      OKTA = { principal = "444455556666", external_id = "okta-1", event_classes = ["AUTHENTICATION"], regions = ["us-east-1", "eu-west-1"], version = "2.1" }
      dns  = { principal = "appfabric.amazonaws.com", external_id = "dns-1" }
    }
    sources = { ROUTE53 = {}, S3_DATA = { regions = ["us-east-1"], version = "1.0" } }
    subscribers = {
      siem     = { principal = "777788889999", external_id = "siem-1", sources = ["ROUTE53", "S3_DATA"], custom_sources = ["OKTA"], description = "SIEM", notification = {} }
      web      = { principal = "777788889999", external_id = "web-1", sources = ["S3_DATA"], notification = { https = { endpoint = "https://siem.example.com/files", method = "PUT" } } }
      analysts = { principal = "444455556666", external_id = "analysts-1", sources = ["ROUTE53"], access = "query", region = "eu-west-1" }
    }
  }

  assert {
    condition     = aws_securitylake_subscriber.this["siem"].subscriber_name == "platform-dev-logs-siem" && aws_securitylake_subscriber.this["siem"].access_type == "S3" && aws_securitylake_subscriber.this["siem"].region == "us-east-1" && aws_securitylake_subscriber.this["siem"].subscriber_description == "SIEM" && aws_securitylake_subscriber.this["siem"].tags["Name"] == "platform-dev-logs-siem" && aws_securitylake_subscriber.this["siem"].subscriber_identity[0].principal == "777788889999" && aws_securitylake_subscriber.this["siem"].subscriber_identity[0].external_id == "siem-1"
    error_message = "Name, access, Region and identity must reach AWS."
  }

  assert {
    condition     = { for source in flatten(aws_securitylake_subscriber.this["siem"].source[*].aws_log_source_resource) : source.source_name => source.source_version } == { ROUTE53 = "2.0", S3_DATA = "1.0" } && { for source in flatten(aws_securitylake_subscriber.this["siem"].source[*].custom_log_source_resource) : source.source_name => source.source_version } == { OKTA = "2.1" }
    error_message = "The subscriber reads its sources in the version that is collected."
  }

  assert {
    condition     = aws_securitylake_subscriber.this["analysts"].access_type == "LAKEFORMATION" && aws_securitylake_subscriber.this["analysts"].region == "eu-west-1" && toset(keys(aws_securitylake_subscriber_notification.this)) == toset(["siem", "web"])
    error_message = "A query subscriber uses Lake Formation, and gets no messages."
  }

  assert {
    condition     = length(aws_securitylake_subscriber_notification.this["siem"].configuration[0].sqs_notification_configuration) == 1 && length(aws_securitylake_subscriber_notification.this["siem"].configuration[0].https_notification_configuration) == 0 && aws_securitylake_subscriber_notification.this["siem"].subscriber_id == "sub-1" && aws_securitylake_subscriber_notification.this["siem"].region == "us-east-1"
    error_message = "{{}} makes a queue."
  }

  assert {
    condition     = length(aws_securitylake_subscriber_notification.this["web"].configuration[0].sqs_notification_configuration) == 0 && aws_securitylake_subscriber_notification.this["web"].configuration[0].https_notification_configuration[0].endpoint == "https://siem.example.com/files" && aws_securitylake_subscriber_notification.this["web"].configuration[0].https_notification_configuration[0].http_method == "PUT" && aws_securitylake_subscriber_notification.this["web"].configuration[0].https_notification_configuration[0].target_role_arn == module.notification_role[0].arn && aws_securitylake_subscriber_notification.this["web"].configuration[0].https_notification_configuration[0].authorization_api_key_value == null && module.notification_role[0].name == "AmazonSecurityLakeSubscriberEventBridge"
    error_message = "An endpoint is called with the role of the module, and no key is in the state."
  }

  assert {
    condition     = output.subscribers["siem"].endpoint == "arn:aws:sqs:us-east-1:111122223333:AmazonSecurityLake-sub-1" && output.subscribers["siem"].role_arn == "arn:aws:iam::111122223333:role/AmazonSecurityLake-sub-1" && output.subscribers["analysts"].endpoint == null && output.subscribers["analysts"].resource_share_name == "LakeFormation-1"
    error_message = "Each subscriber gets what it needs."
  }
}

run "subscribers_off" {
  command   = apply
  state_key = "subs"

  variables {
    other_regions = {
      eu-west-1      = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", copy_to_main_region = true, retention = { delete_after_days = 30 } }
      ap-southeast-2 = { kms_key_arn = "arn:aws:kms:ap-southeast-2:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
    custom_sources = {
      OKTA = { principal = "444455556666", external_id = "okta-1", event_classes = ["AUTHENTICATION"], regions = ["us-east-1", "eu-west-1"], version = "2.1" }
      dns  = { principal = "appfabric.amazonaws.com", external_id = "dns-1" }
    }
    sources = { ROUTE53 = {} }
  }

  assert {
    condition     = length(aws_securitylake_subscriber.this) == 0 && length(aws_securitylake_subscriber_notification.this) == 0 && length(module.notification_role) == 0 && length(aws_securitylake_aws_log_source.this) == 1
    error_message = "No subscriber is left, the sources stay."
  }
}

run "own_roles" {
  command = apply

  variables {
    other_regions = {
      eu-west-1      = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", copy_to_main_region = true, retention = { delete_after_days = 30 } }
      ap-southeast-2 = { kms_key_arn = "arn:aws:kms:ap-southeast-2:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
    custom_sources = {
      OKTA = { principal = "444455556666", external_id = "okta-1", event_classes = ["AUTHENTICATION"], regions = ["us-east-1", "eu-west-1"], version = "2.1" }
      dns  = { principal = "appfabric.amazonaws.com", external_id = "dns-1" }
    }
    sources = { ROUTE53 = {}, S3_DATA = { regions = ["us-east-1"], version = "1.0" } }
    subscribers = {
      siem     = { principal = "777788889999", external_id = "siem-1", sources = ["ROUTE53", "S3_DATA"], custom_sources = ["OKTA"], description = "SIEM", notification = {} }
      web      = { principal = "777788889999", external_id = "web-1", sources = ["S3_DATA"], notification = { https = { endpoint = "https://siem.example.com/files", method = "PUT" } } }
      analysts = { principal = "444455556666", external_id = "analysts-1", sources = ["ROUTE53"], access = "query", region = "eu-west-1" }
    }
    roles = { metastore = { role = { arn = "arn:aws:iam::111122223333:role/own-metastore" } }, replication = { role = { arn = "arn:aws:iam::111122223333:role/own-replication" } }, crawler = { role = { arn = "arn:aws:iam::111122223333:role/own-crawler" } }, notification = { role = { arn = "arn:aws:iam::111122223333:role/own-notification" } } }
  }

  assert {
    condition     = length(module.metastore_role) + length(module.replication_role) + length(module.crawler_role) + length(module.notification_role) == 0
    error_message = "No role is made."
  }

  assert {
    condition     = aws_securitylake_data_lake.this.meta_store_manager_role_arn == "arn:aws:iam::111122223333:role/own-metastore" && aws_securitylake_data_lake.other["eu-west-1"].configuration[0].replication_configuration[0].role_arn == "arn:aws:iam::111122223333:role/own-replication" && aws_securitylake_custom_log_source.this["OKTA-us-east-1"].configuration[0].crawler_configuration[0].role_arn == "arn:aws:iam::111122223333:role/own-crawler" && aws_securitylake_subscriber_notification.this["web"].configuration[0].https_notification_configuration[0].target_role_arn == "arn:aws:iam::111122223333:role/own-notification"
    error_message = "Your own roles must be used."
  }
}

run "extended_roles" {
  command = apply

  variables {
    other_regions = {
      eu-west-1      = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", copy_to_main_region = true, retention = { delete_after_days = 30 } }
      ap-southeast-2 = { kms_key_arn = "arn:aws:kms:ap-southeast-2:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
    custom_sources = {
      OKTA = { principal = "444455556666", external_id = "okta-1", event_classes = ["AUTHENTICATION"], regions = ["us-east-1", "eu-west-1"], version = "2.1" }
      dns  = { principal = "appfabric.amazonaws.com", external_id = "dns-1" }
    }
    sources = { ROUTE53 = {}, S3_DATA = { regions = ["us-east-1"], version = "1.0" } }
    subscribers = {
      siem     = { principal = "777788889999", external_id = "siem-1", sources = ["ROUTE53", "S3_DATA"], custom_sources = ["OKTA"], description = "SIEM", notification = {} }
      web      = { principal = "777788889999", external_id = "web-1", sources = ["S3_DATA"], notification = { https = { endpoint = "https://siem.example.com/files", method = "PUT" } } }
      analysts = { principal = "444455556666", external_id = "analysts-1", sources = ["ROUTE53"], access = "query", region = "eu-west-1" }
    }
    roles = { metastore = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }, replication = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }, crawler = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }, notification = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" } }
  }

  assert {
    condition     = length(module.metastore_role) == 1 && length(module.replication_role) == 1 && length(module.crawler_role) == 2 && length(module.notification_role) == 1
    error_message = "The roles of the module take more policies and a boundary."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    sources = { VPC_FLOW = {}, WAF = {} }
    alarms  = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alarms", thresholds = { vpc_flow_size = 2, waf_size = 1 }, disabled = ["waf_size"] }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["vpc_flow_size"]) && local.alarms["vpc_flow_size"].threshold == 2147483648 && strcontains(local.alarms["vpc_flow_size"].metric_queries.size.expression, "Source = 'VPC_FLOW' AND Region = 'us-east-1'")
    error_message = "Only alarms with a threshold that are not disabled."
  }
}

run "alarms_without_threshold" {
  command   = apply
  state_key = "alarms"

  variables {
    sources = { VPC_FLOW = {} }
    alarms  = { create = true }
  }

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "Without a threshold there is no alarm."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  variables {
    sources = { VPC_FLOW = {} }
    alarms  = { thresholds = { vpc_flow_size = 2 } }
  }

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "create = false turns all alarms off."
  }
}

run "wrong_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name_end" {
  command = plan

  variables {
    name = "logs-"
  }

  expect_failures = [var.name]
}

run "wrong_name_long" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "wrong_tags_47" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_aws" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_character" {
  command = plan

  variables {
    tags = { "a#b" = "v" }
  }

  expect_failures = [var.tags]
}

run "wrong_encryption" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "wrong_key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_multi_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-11111111111111111111111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_retention_class" {
  command = plan

  variables {
    retention = { move_after_days = { STANDARD = 30 } }
  }

  expect_failures = [var.retention]
}

run "wrong_retention_ia_early" {
  command = plan

  variables {
    retention = { move_after_days = { STANDARD_IA = 29 } }
  }

  expect_failures = [var.retention]
}

run "wrong_retention_move_late" {
  command = plan

  variables {
    retention = { delete_after_days = 30, move_after_days = { GLACIER_IR = 30 } }
  }

  expect_failures = [var.retention]
}

run "wrong_retention_negative" {
  command = plan

  variables {
    retention = { delete_after_days = -1 }
  }

  expect_failures = [var.retention]
}

run "wrong_retention_half" {
  command = plan

  variables {
    retention = { delete_after_days = 1.5 }
  }

  expect_failures = [var.retention]
}

run "wrong_region_name" {
  command = plan

  variables {
    other_regions = { Ireland = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
  }

  expect_failures = [var.other_regions]
}

run "wrong_region_null" {
  command = plan

  variables {
    other_regions = { eu-west-1 = null }
  }

  expect_failures = [var.other_regions]
}

run "wrong_region_no_key" {
  command = plan

  variables {
    other_regions = { eu-west-1 = {} }
  }

  expect_failures = [var.other_regions]
}

run "wrong_region_key" {
  command = plan

  variables {
    other_regions = { eu-west-1 = { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
  }

  expect_failures = [var.other_regions]
}

run "wrong_region_retention" {
  command = plan

  variables {
    other_regions = { eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", retention = { delete_after_days = -1 } } }
  }

  expect_failures = [var.other_regions]
}

run "wrong_source_name" {
  command = plan

  variables {
    sources = { CLOUDFRONT = {} }
  }

  expect_failures = [var.sources]
}

run "wrong_source_null" {
  command = plan

  variables {
    sources = { WAF = null }
  }

  expect_failures = [var.sources]
}

run "wrong_source_account" {
  command = plan

  variables {
    sources = { WAF = { accounts = ["1"] } }
  }

  expect_failures = [var.sources]
}

run "wrong_source_no_account" {
  command = plan

  variables {
    sources = { WAF = { accounts = [] } }
  }

  expect_failures = [var.sources]
}

run "wrong_source_region" {
  command = plan

  variables {
    sources = { WAF = { regions = ["Ireland"] } }
  }

  expect_failures = [var.sources]
}

run "wrong_source_version" {
  command = plan

  variables {
    sources = { WAF = { version = "latest" } }
  }

  expect_failures = [var.sources]
}

run "wrong_waf_version_1" {
  command = plan

  variables {
    sources = { WAF = { version = "1.0" } }
  }

  expect_failures = [var.sources]
}

run "wrong_eks_version_1" {
  command = plan

  variables {
    sources = { EKS_AUDIT = { version = "1.0" } }
  }

  expect_failures = [var.sources]
}

run "waf_without_us_east_1" {
  command = plan

  variables {
    other_regions = { eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
    sources       = { WAF = { regions = ["eu-west-1"] } }
  }

  expect_failures = [check.waf_of_cloudfront]
}

run "metastore_reads_encrypted_queues" {
  command = plan

  assert {
    condition     = local.metastore_statements.UseKeys.conditions[0].values == ["s3.*.amazonaws.com", "sqs.*.amazonaws.com"] && tolist(local.metastore_statements.UseKeys.resources) == tolist([var.kms_key_arn])
    error_message = "The metastore role must use the key through S3 and through its queues."
  }
}

run "wrong_custom_name" {
  command = plan

  variables {
    custom_sources = { "aaaaaaaaaaaaaaaaaaaaa" = { principal = "444455556666", external_id = "okta-1" } }
  }

  expect_failures = [var.custom_sources]
}

run "wrong_custom_principal" {
  command = plan

  variables {
    custom_sources = { OKTA = { principal = "*", external_id = "okta-1" } }
  }

  expect_failures = [var.custom_sources]
}

run "wrong_custom_external_id" {
  command = plan

  variables {
    custom_sources = { OKTA = { principal = "444455556666", external_id = "a" } }
  }

  expect_failures = [var.custom_sources]
}

run "wrong_custom_class" {
  command = plan

  variables {
    custom_sources = { OKTA = { principal = "444455556666", external_id = "okta-1", event_classes = ["login"] } }
  }

  expect_failures = [var.custom_sources]
}

run "wrong_custom_region" {
  command = plan

  variables {
    custom_sources = { OKTA = { principal = "444455556666", external_id = "okta-1", regions = ["Ireland"] } }
  }

  expect_failures = [var.custom_sources]
}

run "wrong_custom_version" {
  command = plan

  variables {
    custom_sources = { OKTA = { principal = "444455556666", external_id = "okta-1", version = "a b" } }
  }

  expect_failures = [var.custom_sources]
}

run "wrong_custom_null" {
  command = plan

  variables {
    custom_sources = { OKTA = null }
  }

  expect_failures = [var.custom_sources]
}

run "wrong_subscriber_label" {
  command = plan

  variables {
    sources     = { WAF = {} }
    subscribers = { Siem = { principal = "444455556666", external_id = "okta-1", sources = ["WAF"] } }
  }

  expect_failures = [var.subscribers]
}

run "wrong_subscriber_principal" {
  command = plan

  variables {
    sources     = { WAF = {} }
    subscribers = { siem = { principal = "*", external_id = "okta-1", sources = ["WAF"] } }
  }

  expect_failures = [var.subscribers]
}

run "wrong_subscriber_external_id" {
  command = plan

  variables {
    sources     = { WAF = {} }
    subscribers = { siem = { principal = "444455556666", external_id = "a", sources = ["WAF"] } }
  }

  expect_failures = [var.subscribers]
}

run "wrong_subscriber_access" {
  command = plan

  variables {
    sources     = { WAF = {} }
    subscribers = { siem = { principal = "444455556666", external_id = "okta-1", sources = ["WAF"], access = "s3" } }
  }

  expect_failures = [var.subscribers]
}

run "wrong_subscriber_no_source" {
  command = plan

  variables {
    sources     = { WAF = {} }
    subscribers = { siem = { principal = "444455556666", external_id = "okta-1", sources = [] } }
  }

  expect_failures = [var.subscribers]
}

run "wrong_subscriber_unknown_source" {
  command = plan

  variables {
    sources     = { WAF = {} }
    subscribers = { siem = { principal = "444455556666", external_id = "okta-1", sources = ["VPC_FLOW"] } }
  }

  expect_failures = [var.subscribers]
}

run "wrong_subscriber_unknown_custom" {
  command = plan

  variables {
    sources     = { WAF = {} }
    subscribers = { siem = { principal = "444455556666", external_id = "okta-1", sources = ["WAF"], custom_sources = ["OKTA"] } }
  }

  expect_failures = [var.subscribers]
}

run "wrong_subscriber_region_name" {
  command = plan

  variables {
    sources     = { WAF = {} }
    subscribers = { siem = { principal = "444455556666", external_id = "okta-1", sources = ["WAF"], region = "Ireland" } }
  }

  expect_failures = [var.subscribers]
}

run "wrong_subscriber_http" {
  command = plan

  variables {
    sources     = { WAF = {} }
    subscribers = { siem = { principal = "444455556666", external_id = "okta-1", sources = ["WAF"], notification = { https = { endpoint = "http://a.example.com" } } } }
  }

  expect_failures = [var.subscribers]
}

run "wrong_subscriber_method" {
  command = plan

  variables {
    sources     = { WAF = {} }
    subscribers = { siem = { principal = "444455556666", external_id = "okta-1", sources = ["WAF"], notification = { https = { endpoint = "https://a.example.com", method = "GET" } } } }
  }

  expect_failures = [var.subscribers]
}

run "wrong_subscriber_query_notification" {
  command = plan

  variables {
    sources     = { WAF = {} }
    subscribers = { siem = { principal = "444455556666", external_id = "okta-1", sources = ["WAF"], access = "query", notification = {} } }
  }

  expect_failures = [var.subscribers]
}

run "wrong_subscriber_null" {
  command = plan

  variables {
    subscribers = { siem = null }
  }

  expect_failures = [var.subscribers]
}

run "wrong_subscriber_11_sources" {
  command = plan

  variables {
    custom_sources = { for i in range(11) : "s${i}" => { principal = "444455556666", external_id = "id" } }
    subscribers    = { siem = { principal = "444455556666", external_id = "id", custom_sources = [for i in range(11) : "s${i}"] } }
  }

  expect_failures = [var.subscribers]
}

run "wrong_role_arn" {
  command = plan

  variables {
    roles = { metastore = { role = { arn = "x" } } }
  }

  expect_failures = [var.roles]
}

run "wrong_role_both" {
  command = plan

  variables {
    roles = { metastore = { role = { arn = "arn:aws:iam::111122223333:role/x" }, managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] } }
  }

  expect_failures = [var.roles]
}

run "wrong_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_key" {
  command = plan

  variables {
    alarms = { thresholds = { waf_size = 1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_zero" {
  command = plan

  variables {
    sources = { WAF = {} }
    alarms  = { thresholds = { waf_size = 0 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_main_region_twice" {
  command = plan

  variables {
    other_regions = { us-east-1 = { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
  }

  expect_failures = [aws_securitylake_data_lake.this]
}

run "wrong_source_region_without_lake" {
  command = plan

  variables {
    sources = { ROUTE53 = { regions = ["eu-west-1"] } }
  }

  expect_failures = [aws_securitylake_aws_log_source.this["ROUTE53"]]
}

run "wrong_custom_region_without_lake" {
  command = plan

  variables {
    custom_sources = { OKTA = { principal = "444455556666", external_id = "okta-1", regions = ["eu-west-1"] } }
  }

  expect_failures = [aws_securitylake_custom_log_source.this["OKTA-eu-west-1"]]
}

run "wrong_subscriber_region_without_source" {
  command = plan

  variables {
    other_regions = {
      eu-west-1      = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", copy_to_main_region = true, retention = { delete_after_days = 30 } }
      ap-southeast-2 = { kms_key_arn = "arn:aws:kms:ap-southeast-2:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
    sources     = { WAF = { regions = ["us-east-1"] } }
    subscribers = { siem = { principal = "444455556666", external_id = "id", sources = ["WAF"], region = "eu-west-1" } }
  }

  expect_failures = [aws_securitylake_subscriber.this["siem"]]
}

run "wrong_subscriber_region_without_custom" {
  command = plan

  variables {
    other_regions = {
      eu-west-1      = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", copy_to_main_region = true, retention = { delete_after_days = 30 } }
      ap-southeast-2 = { kms_key_arn = "arn:aws:kms:ap-southeast-2:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
    custom_sources = { OKTA = { principal = "444455556666", external_id = "id" } }
    subscribers    = { siem = { principal = "444455556666", external_id = "id", custom_sources = ["OKTA"], region = "eu-west-1" } }
  }

  expect_failures = [aws_securitylake_subscriber.this["siem"]]
}

run "key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      multi_region   = false
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_aws_managed" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      multi_region   = false
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_spec" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      multi_region   = false
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
      multi_region   = false
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
      multi_region   = false
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_multi_region" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      multi_region   = true
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_key_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}
