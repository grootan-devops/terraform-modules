variables {
  application  = "shop"
  environment  = "prod"
  name         = "handbook"
  kms_key_arn  = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  data_sources = { documents = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" } } }
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-central-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111", key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_bedrockagent_knowledge_base" {
    defaults = { id = "KB12345678", arn = "arn:aws:bedrock:eu-central-1:111122223333:knowledge-base/KB12345678" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-central-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws:logs:eu-central-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-central-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111", key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_bedrockagent_knowledge_base" {
    defaults = { id = "KB12345678", arn = "arn:aws-cn:bedrock:cn-north-1:111122223333:knowledge-base/KB12345678" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws-cn:logs:cn-north-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws-cn:logs:cn-north-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws-cn:cloudwatch:cn-north-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "govcloud"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-us-gov", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-gov-west-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws-us-gov:kms:us-gov-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-us-gov:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_bedrockagent_knowledge_base" {
    defaults = { id = "KB12345678", arn = "arn:aws-us-gov:bedrock:us-gov-west-1:111122223333:knowledge-base/KB12345678" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws-us-gov:logs:us-gov-west-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws-us-gov:logs:us-gov-west-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws-us-gov:cloudwatch:us-gov-west-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.name == "shop-prod-handbook" && aws_bedrockagent_knowledge_base.this.description == null && aws_bedrockagent_knowledge_base.this.role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The knowledge base must have the base name, no description and the role of the module."
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].type == "MANAGED" && aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].managed_knowledge_base_configuration[0].embedding_model_type == "MANAGED" && length(aws_bedrockagent_knowledge_base.this.storage_configuration) == 0
    error_message = "By default AWS keeps the vectors and picks the model."
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].managed_knowledge_base_configuration[0].server_side_encryption_configuration[0].kms_key_arn == "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].managed_knowledge_base_configuration[0].embedding_model_arn == null && length(aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].managed_knowledge_base_configuration[0].embedding_model_configuration) == 0
    error_message = "The data must be encrypted with the key of the caller, and no model is named."
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-handbook", ManagedBy = "Terraform" })
    error_message = "The knowledge base must have the governance tags."
  }

  assert {
    condition     = aws_bedrockagent_data_source.this["documents"].name == "documents" && aws_bedrockagent_data_source.this["documents"].knowledge_base_id == "KB12345678" && aws_bedrockagent_data_source.this["documents"].data_deletion_policy == "DELETE" && length(aws_bedrockagent_data_source.this["documents"].server_side_encryption_configuration) == 0 && length(aws_bedrockagent_data_source.this["documents"].vector_ingestion_configuration) == 0
    error_message = "The data source must have its label as the name and the default way of AWS to cut texts."
  }

  assert {
    condition = jsondecode(aws_bedrockagent_data_source.this["documents"].data_source_configuration[0].managed_knowledge_base_connector_configuration[0].connector_parameters) == {
      type                    = "S3"
      version                 = "1"
      aclEnabled              = false
      connectionConfiguration = { bucketName = "shop-prod-handbook", bucketOwnerAccountId = "111122223333" }
      filterConfiguration     = { maxFileSizeInMegaBytes = "500" }
    }
    error_message = "The connector must name the bucket and its owner, and every value that AWS would fill in."
  }

  assert {
    condition = alltrue([
      for config in aws_bedrockagent_data_source.this["documents"].data_source_configuration[0].managed_knowledge_base_connector_configuration :
      config.deletion_protection_configuration[0].deletion_protection_status == "ENABLED" && config.deletion_protection_configuration[0].deletion_protection_threshold == 15
      && config.media_extraction_configuration[0].image_extraction_configuration[0].image_extraction_status == "DISABLED"
      && config.media_extraction_configuration[0].audio_extraction_configuration[0].audio_extraction_status == "DISABLED"
      && config.media_extraction_configuration[0].video_extraction_configuration[0].video_extraction_status == "DISABLED"
      && length(config.sync_schedule) == 0
    ]) && aws_bedrockagent_data_source.this["documents"].data_source_configuration[0].type == "MANAGED_KNOWLEDGE_BASE_CONNECTOR"
    error_message = "A sync must stop before it deletes more than 15 percent, and media and the schedule are off."
  }

  assert {
    condition = jsonencode(local.role_statements) == jsonencode([
      {
        Sid       = "ListBucketsOf111122223333"
        Effect    = "Allow"
        Action    = ["s3:ListBucket"]
        Resource  = ["arn:aws:s3:::shop-prod-handbook"]
        Condition = { StringEquals = { "aws:ResourceAccount" = "111122223333" } }
      },
      {
        Sid       = "ReadDocumentsOf111122223333"
        Effect    = "Allow"
        Action    = ["s3:GetObject"]
        Resource  = ["arn:aws:s3:::shop-prod-handbook/*"]
        Condition = { StringEquals = { "aws:ResourceAccount" = "111122223333" } }
      },
      {
        Sid       = "WriteMetrics"
        Effect    = "Allow"
        Action    = ["cloudwatch:PutMetricData"]
        Resource  = ["*"]
        Condition = { StringEquals = { "cloudwatch:namespace" = "AWS/Bedrock/KnowledgeBases" } }
      },
    ])
    error_message = "By default the role reads this bucket, writes its metrics and nothing else."
  }

  assert {
    condition     = module.role[0].name == "shop-prod-handbook-knowledge-base-access-eu-central-1" && output.role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "The role must have the name of the standard, with the Region."
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.policy) == 0 && length(module.log_group) == 0 && length(aws_cloudwatch_log_delivery.this) == 0 && length(output.alarm_arns) == 0
    error_message = "Sharing, logs, traces and alarms must be off."
  }

  assert {
    condition     = output.id == "KB12345678" && output.arn == "arn:aws:bedrock:eu-central-1:111122223333:knowledge-base/KB12345678" && output.type == "managed" && jsonencode(keys(output.data_source_ids)) == jsonencode(["documents"])
    error_message = "The outputs must name the knowledge base and its source."
  }

  assert {
    condition = jsondecode(output.retrieve_policy_json) == {
      Version   = "2012-10-17"
      Statement = [{ Sid = "SearchKnowledgeBase", Effect = "Allow", Action = ["bedrock:Retrieve"], Resource = "arn:aws:bedrock:eu-central-1:111122223333:knowledge-base/KB12345678" }]
    }
    error_message = "The policy must search only this knowledge base."
  }
}

run "trust" {
  command = apply

  module {
    source = "../../security/iam/role"
  }

  variables {
    name             = "trust"
    trusted_services = ["bedrock.amazonaws.com"]
    trust_conditions = { "bedrock.amazonaws.com" = { source_accounts = ["111122223333"], source_arns = ["arn:aws:bedrock:eu-central-1:111122223333:knowledge-base/*"] } }
    inline_policies  = { none = { statements = { None = { actions = ["s3:GetObject"], resources = ["arn:aws:s3:::x/*"] } } } }
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition == { StringEquals = { "aws:SourceAccount" = ["111122223333"] }, ArnLike = { "aws:SourceArn" = ["arn:aws:bedrock:eu-central-1:111122223333:knowledge-base/*"] } }
    error_message = "Only knowledge bases of this account and Region may use the role."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                     = null
    description              = null
    type                     = null
    encryption               = null
    embedding                = null
    store                    = null
    image_storage            = null
    data_sources             = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    shared_with              = null
    logs                     = null
    tracing                  = null
    alarms                   = null
  }

  assert {
    condition     = output.type == "managed" && length(output.data_source_ids) == 0 && length(module.role) == 1 && jsonencode([for statement in local.role_statements : statement.Sid]) == jsonencode(["WriteMetrics"]) && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set, and a knowledge base works without a source."
  }
}

run "null_fields" {
  command = apply

  variables {
    data_sources = {
      documents = {
        description = null
        s3 = {
          bucket_arn       = "arn:aws:s3:::shop-prod-handbook", account_id = null, kms_key_arn = null, prefixes = null, exclude_prefixes = null, include_patterns = null
          exclude_patterns = null, max_file_size_mb = null, metadata_prefix = null, access_list_key = null
        }
        connector          = null
        custom             = null
        access_lists       = null
        media              = null
        sync               = null
        max_delete_percent = null
        chunking           = null
        parsing            = null
        transformation     = null
        keep_vectors       = null
      }
    }
    logs   = { create = null, retention_in_days = null }
    alarms = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
  }

  assert {
    condition     = length(local.role_statements) == 3 && aws_bedrockagent_data_source.this["documents"].data_deletion_policy == "DELETE" && length(module.log_group) == 0 && length(output.alarm_arns) == 0
    error_message = "null fields must use the defaults."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = length(aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].managed_knowledge_base_configuration[0].server_side_encryption_configuration) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "With aws_key no key is sent."
  }
}

run "own_model" {
  command = apply

  variables {
    description = "Rules and guides"
    tags        = { Team = "people", Name = "wrong" }
    embedding   = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
  }

  assert {
    condition = alltrue([
      for config in aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].managed_knowledge_base_configuration : config.embedding_model_type == "CUSTOM"
      && config.embedding_model_arn == "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0"
      && config.embedding_model_configuration[0].bedrock_embedding_model_configuration[0].dimensions == 1024
      && config.embedding_model_configuration[0].bedrock_embedding_model_configuration[0].embedding_data_type == "FLOAT32"
    ])
    error_message = "A model of your own must have the only size that AWS takes with managed."
  }

  assert {
    condition     = jsonencode([for statement in local.role_statements : statement.Resource if statement.Sid == "CallModels"]) == jsonencode([["arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0"]])
    error_message = "The role may call only this model."
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.description == "Rules and guides" && aws_bedrockagent_knowledge_base.this.tags["Team"] == "people" && aws_bedrockagent_knowledge_base.this.tags["Name"] == "shop-prod-handbook"
    error_message = "The text and your tags must be there, and the governance tags must win."
  }
}

run "bucket_options" {
  command = apply

  variables {
    data_sources = {
      documents = {
        description = "Files of the people team"
        s3 = {
          bucket_arn       = "arn:aws:s3:::partner-handbook"
          account_id       = "444455556666"
          kms_key_arn      = "arn:aws:kms:eu-central-1:444455556666:key/11111111-1111-4111-8111-111111111111"
          prefixes         = ["rules/", "guides/"]
          exclude_prefixes = ["guides/drafts/"]
          include_patterns = [".*\\.pdf"]
          exclude_patterns = [".*/~.*"]
          max_file_size_mb = 100
          metadata_prefix  = "metadata/"
          access_list_key  = "access/lists.json"
        }
        access_lists       = true
        media              = ["audio", "images", "video"]
        sync               = { every = "day" }
        max_delete_percent = 0
        chunking           = { fixed = {} }
      }
      open  = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-open" }, max_delete_percent = 100, chunking = { none = {} }, sync = { every = "week", day = "sunday" } }
      month = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-open", prefixes = ["m/"] }, sync = { every = "month", day = "28" }, max_delete_percent = 99 }
      last  = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-open", prefixes = ["l/"] }, sync = { every = "month", day = "last" } }
    }
  }

  assert {
    condition = jsondecode(local.connector_parameters["documents"]) == {
      type                    = "S3"
      version                 = "1"
      aclEnabled              = true
      aclConfiguration        = { globalAccessControlListS3Uri = "s3://partner-handbook/access/lists.json" }
      metadataFilesPrefix     = "metadata/"
      connectionConfiguration = { bucketName = "partner-handbook", bucketOwnerAccountId = "444455556666" }
      filterConfiguration = {
        maxFileSizeInMegaBytes = "100"
        inclusionPrefixes      = ["guides/", "rules/"]
        exclusionPrefixes      = ["guides/drafts/"]
        inclusionPatterns      = [".*\\.pdf"]
        exclusionPatterns      = [".*/~.*"]
      }
    }
    error_message = "Every field of the bucket must reach the connector."
  }

  assert {
    condition = alltrue([
      for config in aws_bedrockagent_data_source.this["documents"].data_source_configuration[0].managed_knowledge_base_connector_configuration :
      config.deletion_protection_configuration[0].deletion_protection_threshold == 0 && length(config.sync_schedule[0].daily) == 1 && length(config.sync_schedule[0].weekly) == 0
      && config.media_extraction_configuration[0].image_extraction_configuration[0].image_extraction_status == "ENABLED"
      && config.media_extraction_configuration[0].audio_extraction_configuration[0].audio_extraction_status == "ENABLED"
      && config.media_extraction_configuration[0].video_extraction_configuration[0].video_extraction_status == "ENABLED"
    ]) && aws_bedrockagent_data_source.this["documents"].description == "Files of the people team"
    error_message = "Media, the schedule and the limit for deletes must reach the source."
  }

  assert {
    condition = alltrue([
      for config in aws_bedrockagent_data_source.this["documents"].vector_ingestion_configuration : config.parsing_configuration[0].parsing_strategy == "SMART_PARSING"
      && config.chunking_configuration[0].chunking_strategy == "FIXED_SIZE" && config.chunking_configuration[0].fixed_size_chunking_configuration[0].max_tokens == 300 && config.chunking_configuration[0].fixed_size_chunking_configuration[0].overlap_percentage == 20
    ]) && aws_bedrockagent_data_source.this["open"].vector_ingestion_configuration[0].chunking_configuration[0].chunking_strategy == "NONE"
    error_message = "Fixed pieces have 300 tokens and 20 percent overlap by default, and none keeps each document whole."
  }

  assert {
    condition     = aws_bedrockagent_data_source.this["open"].data_source_configuration[0].managed_knowledge_base_connector_configuration[0].deletion_protection_configuration[0].deletion_protection_status == "DISABLED" && aws_bedrockagent_data_source.this["open"].data_source_configuration[0].managed_knowledge_base_connector_configuration[0].sync_schedule[0].weekly[0].day_of_week == "SUNDAY"
    error_message = "100 percent turns the limit off, and a week has a day."
  }

  assert {
    condition     = aws_bedrockagent_data_source.this["month"].data_source_configuration[0].managed_knowledge_base_connector_configuration[0].sync_schedule[0].monthly[0].day_of_month[0].day_number == 28 && length(aws_bedrockagent_data_source.this["last"].data_source_configuration[0].managed_knowledge_base_connector_configuration[0].sync_schedule[0].monthly[0].day_of_month[0].last_day_of_month) == 1
    error_message = "A month takes a day or its last day."
  }

  assert {
    condition = jsonencode({ for statement in local.role_statements : statement.Sid => statement.Resource }) == jsonencode({
      ListBucketsOf444455556666   = ["arn:aws:s3:::partner-handbook"]
      ListBucketsOf111122223333   = ["arn:aws:s3:::shop-prod-open"]
      ReadDocumentsOf444455556666 = ["arn:aws:s3:::partner-handbook/guides/*", "arn:aws:s3:::partner-handbook/rules/*", "arn:aws:s3:::partner-handbook/metadata/*", "arn:aws:s3:::partner-handbook/access/lists.json"]
      ReadDocumentsOf111122223333 = ["arn:aws:s3:::shop-prod-open/l/*", "arn:aws:s3:::shop-prod-open/m/*", "arn:aws:s3:::shop-prod-open/*"]
      DecryptFiles                = ["arn:aws:kms:eu-central-1:444455556666:key/11111111-1111-4111-8111-111111111111"]
      LookUpKeys                  = ["arn:aws:kms:eu-central-1:444455556666:key/11111111-1111-4111-8111-111111111111"]
      WriteMetrics                = ["*"]
    })
    error_message = "The role must read only the named paths of each bucket, and use the key of the bucket."
  }

  assert {
    condition     = [for statement in local.role_statements : statement.Condition if statement.Sid == "DecryptFiles"][0] == { StringEquals = { "kms:ViaService" = "s3.eu-central-1.amazonaws.com" } } && [for statement in local.role_statements : statement.Condition if statement.Sid == "ListBucketsOf444455556666"][0] == { StringEquals = { "aws:ResourceAccount" = "444455556666" } }
    error_message = "The key works only through S3, and each bucket must belong to the named account."
  }
}

run "connectors" {
  command = apply

  variables {
    data_sources = {
      wiki = {
        access_lists = true
        connector = {
          type               = "CONFLUENCE"
          secret_arn         = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3"
          secret_kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222"
          renew_secret       = true
          certificate        = { bucket_arn = "arn:aws:s3:::shop-prod-certificates", key = "wiki.pem", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
          settings           = jsonencode({ connectionConfiguration = { authType = "OAUTH2", hostUrl = "https://example.atlassian.net", type = "SAAS" }, dataEntityConfiguration = { crawlPage = true } })
        }
      }
      crm     = { connector = { type = "SALESFORCE", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:crm-a1b2c3", settings = jsonencode({ connectionConfiguration = { authType = "OAUTH2" } }) } }
      website = { connector = { type = "WEB", settings = jsonencode({ connectionConfiguration = { authType = "NO_AUTH", seedUrls = ["https://www.example.com"] } }) } }
      tickets = { custom = {}, access_lists = true }
      videos  = { custom = {}, media = ["video"] }
    }
  }

  assert {
    condition = jsondecode(local.connector_parameters["wiki"]) == {
      type       = "CONFLUENCE"
      version    = "1"
      aclEnabled = true
      connectionConfiguration = {
        authType          = "OAUTH2"
        hostUrl           = "https://example.atlassian.net"
        type              = "SAAS"
        secretArn         = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3"
        certificateS3Path = { s3BucketName = "shop-prod-certificates", s3KeyName = "wiki.pem" }
      }
      dataEntityConfiguration = { crawlPage = true }
    }
    error_message = "The module must add type, version, access lists, secret and certificate to your settings."
  }

  assert {
    condition     = jsondecode(local.connector_parameters["crm"]) == { type = "SALESFORCE", connectorType = "SALESFORCE", version = "1", aclEnabled = false, connectionConfiguration = { authType = "OAUTH2", secretArn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:crm-a1b2c3" } }
    error_message = "Salesforce needs connectorType too, and access lists are off by default."
  }

  assert {
    condition     = jsondecode(local.connector_parameters["website"]) == { type = "WEB", version = "1", connectionConfiguration = { authType = "NO_AUTH", seedUrls = ["https://www.example.com"] } }
    error_message = "A website has no access lists and needs no secret."
  }

  assert {
    condition     = jsondecode(local.connector_parameters["tickets"]) == { type = "CUSTOM", version = "1", aclEnabled = true } && length(aws_bedrockagent_data_source.this["tickets"].data_source_configuration[0].managed_knowledge_base_connector_configuration[0].deletion_protection_configuration) == 0 && length(aws_bedrockagent_data_source.this["tickets"].data_source_configuration[0].managed_knowledge_base_connector_configuration[0].media_extraction_configuration) == 0 && length(aws_bedrockagent_data_source.this["videos"].data_source_configuration[0].managed_knowledge_base_connector_configuration[0].media_extraction_configuration) == 1
    error_message = "AWS has no limit for deletes for a custom source, and media only when asked."
  }

  assert {
    condition = jsonencode({ for statement in local.role_statements : statement.Sid => [statement.Action, statement.Resource] }) == jsonencode({
      DecryptFiles     = [["kms:Decrypt"], ["arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"]]
      DecryptSecrets   = [["kms:Decrypt"], ["arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222"]]
      EncryptSecrets   = [["kms:GenerateDataKey"], ["arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222"]]
      ReadCertificates = [["s3:GetObject"], ["arn:aws:s3:::shop-prod-certificates/wiki.pem"]]
      ReadSecrets      = [["secretsmanager:GetSecretValue"], ["arn:aws:secretsmanager:eu-central-1:111122223333:secret:crm-a1b2c3", "arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3"]]
      RenewSecrets     = [["secretsmanager:PutSecretValue"], ["arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3"]]
      WriteMetrics     = [["cloudwatch:PutMetricData"], ["*"]]
    })
    error_message = "The role reads each secret, writes only the one that renews itself, and reads only the certificate file."
  }
}

run "vector" {
  command   = apply
  state_key = "vector"

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].type == "VECTOR" && aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].vector_knowledge_base_configuration[0].embedding_model_arn == "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" && length(aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].vector_knowledge_base_configuration[0].embedding_model_configuration) == 0 && length(aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].vector_knowledge_base_configuration[0].supplemental_data_storage_configuration) == 0
    error_message = "The model must be sent, without a size or a bucket for pictures."
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.storage_configuration[0].type == "S3_VECTORS" && aws_bedrockagent_knowledge_base.this.storage_configuration[0].s3_vectors_configuration[0].index_arn == "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products"
    error_message = "The vectors must go into this index."
  }

  assert {
    condition = alltrue([
      for source in values(aws_bedrockagent_data_source.this) : source.data_source_configuration[0].type == "S3" && source.data_source_configuration[0].s3_configuration[0].bucket_arn == "arn:aws:s3:::shop-prod-handbook"
      && source.data_source_configuration[0].s3_configuration[0].bucket_owner_account_id == "111122223333" && source.data_source_configuration[0].s3_configuration[0].inclusion_prefixes == null
      && length(source.data_source_configuration[0].managed_knowledge_base_connector_configuration) == 0 && source.server_side_encryption_configuration[0].kms_key_arn == "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      && length(source.vector_ingestion_configuration) == 0 && source.data_deletion_policy == "DELETE"
    ])
    error_message = "The source must be the plain S3 one, with the key for the data of a sync."
  }

  assert {
    condition = jsonencode({ for statement in local.role_statements : statement.Sid => [statement.Action, statement.Resource] if !startswith(statement.Sid, "ListBuckets") && !startswith(statement.Sid, "ReadDocuments") }) == jsonencode({
      CallModels     = [["bedrock:InvokeModel"], ["arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0"]]
      EncryptSyncs   = [["kms:Decrypt", "kms:GenerateDataKey"], ["arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"]]
      UseVectorIndex = [["s3vectors:DeleteVectors", "s3vectors:GetIndex", "s3vectors:GetVectors", "s3vectors:PutVectors", "s3vectors:QueryVectors"], ["arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products"]]
    })
    error_message = "The role may use this model, this key and this index, and writes no metrics."
  }

  assert {
    condition     = output.type == "vector"
    error_message = "The output must say vector, so that a gateway can refuse it."
  }
}

run "pictures_and_sound" {
  command   = apply
  state_key = "pictures"

  variables {
    type          = "vector"
    embedding     = { model_arn = "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-2-multimodal-embeddings-v1:0" }
    store         = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    image_storage = { bucket_arn = "arn:aws:s3:::shop-prod-pictures" }
  }

  assert {
    condition     = jsonencode([for statement in local.role_statements : [statement.Action, statement.Resource] if statement.Sid == "CallModelsLater"]) == jsonencode([[["bedrock:GetAsyncInvoke", "bedrock:InvokeModel"], ["arn:aws:bedrock:eu-central-1::async-invoke/*", "arn:aws:bedrock:eu-central-1:111122223333:async-invoke/*"]]])
    error_message = "This model reads pictures, sound and video in the background, which needs two more rights."
  }
}

run "vector_options" {
  command   = apply
  state_key = "vector"

  variables {
    type          = "vector"
    embedding     = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", dimensions = 512 }
    store         = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
    image_storage = { bucket_arn = "arn:aws:s3:::shop-prod-pictures", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111" }

    data_sources = {
      documents = {
        s3           = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", prefixes = ["en/"] }
        chunking     = { hierarchical = { parent_tokens = 1500, child_tokens = 300, overlap_tokens = 60 } }
        keep_vectors = true
        parsing = {
          model_arn   = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0"
          prompt      = "Write down all text."
          images      = true
          invoke_arns = ["arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0", "arn:aws:bedrock:*::foundation-model/amazon.nova-2-lite-v1:0"]
        }
        transformation = { function_arn = "arn:aws:lambda:eu-central-1:111122223333:function:cut-texts", bucket_arn = "arn:aws:s3:::shop-prod-work", prefix = "cut", kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222" }
      }
      meaning = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = { semantic = { max_tokens = 8192, buffer_size = 1, breakpoint_percentile = 99 } }, parsing = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.nova-2-lite-v1:0" } }
      work    = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = { none = {} }, transformation = { function_arn = "arn:aws:lambda:eu-central-1:111122223333:function:cut-texts:live", bucket_arn = "arn:aws:s3:::shop-prod-work" } }
      api     = { custom = {} }
    }
  }

  assert {
    condition = alltrue([
      for config in aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].vector_knowledge_base_configuration : config.embedding_model_configuration[0].bedrock_embedding_model_configuration[0].dimensions == 512
      && config.embedding_model_configuration[0].bedrock_embedding_model_configuration[0].embedding_data_type == "FLOAT32"
      && config.supplemental_data_storage_configuration[0].storage_location[0].s3_location[0].uri == "s3://shop-prod-pictures"
    ])
    error_message = "The size of the vectors and the bucket for pictures must be sent."
  }

  assert {
    condition = alltrue([
      for config in aws_bedrockagent_data_source.this["documents"].vector_ingestion_configuration : config.chunking_configuration[0].chunking_strategy == "HIERARCHICAL"
      && config.chunking_configuration[0].hierarchical_chunking_configuration[0].overlap_tokens == 60 && config.chunking_configuration[0].hierarchical_chunking_configuration[0].level_configuration[*].max_tokens == tolist([1500, 300])
      && config.parsing_configuration[0].parsing_strategy == "BEDROCK_FOUNDATION_MODEL" && config.parsing_configuration[0].bedrock_foundation_model_configuration[0].model_arn == "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0"
      && config.parsing_configuration[0].bedrock_foundation_model_configuration[0].parsing_modality == "MULTIMODAL" && config.parsing_configuration[0].bedrock_foundation_model_configuration[0].parsing_prompt[0].parsing_prompt_string == "Write down all text."
      && config.custom_transformation_configuration[0].intermediate_storage[0].s3_location[0].uri == "s3://shop-prod-work/cut/" && config.custom_transformation_configuration[0].transformation[0].step_to_apply == "POST_CHUNKING"
      && config.custom_transformation_configuration[0].transformation[0].transformation_function[0].transformation_lambda_configuration[0].lambda_arn == "arn:aws:lambda:eu-central-1:111122223333:function:cut-texts"
      && length(config.context_enrichment_configuration) == 0
    ])
    error_message = "Pieces, parsing and transformation must reach the source."
  }

  assert {
    condition = alltrue([
      for config in aws_bedrockagent_data_source.this["meaning"].vector_ingestion_configuration : config.chunking_configuration[0].chunking_strategy == "SEMANTIC"
      && config.chunking_configuration[0].semantic_chunking_configuration[0].max_token == 8192 && config.chunking_configuration[0].semantic_chunking_configuration[0].buffer_size == 1 && config.chunking_configuration[0].semantic_chunking_configuration[0].breakpoint_percentile_threshold == 99
      && config.parsing_configuration[0].bedrock_foundation_model_configuration[0].parsing_modality == null && length(config.parsing_configuration[0].bedrock_foundation_model_configuration[0].parsing_prompt) == 0
    ]) && aws_bedrockagent_data_source.this["work"].vector_ingestion_configuration[0].custom_transformation_configuration[0].intermediate_storage[0].s3_location[0].uri == "s3://shop-prod-work/" && length(aws_bedrockagent_data_source.this["work"].vector_ingestion_configuration[0].parsing_configuration) == 0
    error_message = "Semantic pieces and a transformation without a path must reach the source."
  }

  assert {
    condition     = aws_bedrockagent_data_source.this["documents"].data_deletion_policy == "RETAIN" && aws_bedrockagent_data_source.this["documents"].data_source_configuration[0].s3_configuration[0].inclusion_prefixes == toset(["en/"]) && aws_bedrockagent_data_source.this["api"].data_source_configuration[0].type == "CUSTOM"
    error_message = "keep_vectors keeps the vectors, a prefix limits the bucket, and a custom source has no settings."
  }

  assert {
    condition = jsonencode({ for statement in local.role_statements : statement.Sid => [statement.Action, statement.Resource] if !startswith(statement.Sid, "ListBuckets") && !startswith(statement.Sid, "ReadDocuments") }) == jsonencode({
      CallFunctions           = [["lambda:InvokeFunction"], ["arn:aws:lambda:eu-central-1:111122223333:function:cut-texts", "arn:aws:lambda:eu-central-1:111122223333:function:cut-texts:*", "arn:aws:lambda:eu-central-1:111122223333:function:cut-texts:live", "arn:aws:lambda:eu-central-1:111122223333:function:cut-texts:live:*"]]
      CallModels              = [["bedrock:InvokeModel"], ["arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0", "arn:aws:bedrock:*::foundation-model/amazon.nova-2-lite-v1:0", "arn:aws:bedrock:eu-central-1::foundation-model/amazon.nova-2-lite-v1:0"]]
      DecryptVectorIndex      = [["kms:Decrypt"], ["arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222"]]
      EncryptSyncs            = [["kms:Decrypt", "kms:GenerateDataKey"], ["arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"]]
      EncryptWorkBuckets      = [["kms:Decrypt", "kms:GenerateDataKey"], ["arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111", "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222"]]
      ListWorkBuckets         = [["s3:ListBucket"], ["arn:aws:s3:::shop-prod-pictures", "arn:aws:s3:::shop-prod-work"]]
      LookUpInferenceProfiles = [["bedrock:GetInferenceProfile"], ["*"]]
      UseVectorIndex          = [["s3vectors:DeleteVectors", "s3vectors:GetIndex", "s3vectors:GetVectors", "s3vectors:PutVectors", "s3vectors:QueryVectors"], ["arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products"]]
      UseWorkBuckets          = [["s3:DeleteObject", "s3:GetObject", "s3:PutObject"], ["arn:aws:s3:::shop-prod-pictures/*", "arn:aws:s3:::shop-prod-work/cut/*", "arn:aws:s3:::shop-prod-work/*"]]
    })
    error_message = "The role must get each model, function, bucket, key and index by name."
  }

  assert {
    condition     = jsonencode([for statement in local.role_statements : statement.Condition if statement.Sid == "DecryptVectorIndex"]) == jsonencode([{ StringEquals = { "kms:ViaService" = "s3vectors.eu-central-1.amazonaws.com" } }])
    error_message = "The key of the index must work only through S3 Vectors."
  }
}

run "vector_options_off" {
  command   = apply
  state_key = "vector"

  variables {
    type        = "vector"
    encryption  = "aws_key"
    kms_key_arn = null
    embedding   = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", dimensions = 512 }
    store       = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
  }

  assert {
    condition     = jsonencode(keys(output.data_source_ids)) == jsonencode(["documents"]) && length(aws_bedrockagent_data_source.this["documents"].vector_ingestion_configuration) == 0 && length(aws_bedrockagent_data_source.this["documents"].server_side_encryption_configuration) == 0 && !contains([for statement in local.role_statements : statement.Sid], "EncryptSyncs")
    error_message = "The options must go, and with aws_key no key is used."
  }
}

run "store_opensearch_serverless" {
  command = apply

  variables {
    type         = "vector"
    data_sources = {}
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", dimensions = 1024, binary = true }
    store        = { opensearch_serverless = { collection_arn = "arn:aws:aoss:eu-central-1:111122223333:collection/a1b2c3d4e5", index_name = "products" } }
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.storage_configuration[0].type == "OPENSEARCH_SERVERLESS" && jsonencode(aws_bedrockagent_knowledge_base.this.storage_configuration[0].opensearch_serverless_configuration[0]) == jsonencode({ collection_arn = "arn:aws:aoss:eu-central-1:111122223333:collection/a1b2c3d4e5", vector_index_name = "products", field_mapping = [{ vector_field = "embedding", text_field = "AMAZON_BEDROCK_TEXT_CHUNK", metadata_field = "AMAZON_BEDROCK_METADATA" }] })
    error_message = "Every field of the store must be sent."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : statement.Sid => [statement.Action, statement.Resource] if !contains(["CallModels", "EncryptSyncs"], statement.Sid) }) == jsonencode({ UseCollection = [["aoss:APIAccessAll"], ["arn:aws:aoss:eu-central-1:111122223333:collection/a1b2c3d4e5"]] })
    error_message = "The role may use only this store and its secret."
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.knowledge_base_configuration[0].vector_knowledge_base_configuration[0].embedding_model_configuration[0].bedrock_embedding_model_configuration[0].embedding_data_type == "BINARY"
    error_message = "binary must be sent."
  }
}

run "store_opensearch" {
  command = apply

  variables {
    type         = "vector"
    data_sources = {}
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { opensearch = { domain_arn = "arn:aws:es:eu-central-1:111122223333:domain/products", endpoint = "search-products.eu-central-1.es.amazonaws.com", index_name = "products", fields = { vector = "v", text = "t", metadata = "m" } } }
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.storage_configuration[0].type == "OPENSEARCH_MANAGED_CLUSTER" && jsonencode(aws_bedrockagent_knowledge_base.this.storage_configuration[0].opensearch_managed_cluster_configuration[0]) == jsonencode({ domain_arn = "arn:aws:es:eu-central-1:111122223333:domain/products", domain_endpoint = "https://search-products.eu-central-1.es.amazonaws.com", vector_index_name = "products", field_mapping = [{ vector_field = "v", text_field = "t", metadata_field = "m" }] })
    error_message = "Every field of the store must be sent."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : statement.Sid => [statement.Action, statement.Resource] if !contains(["CallModels", "EncryptSyncs"], statement.Sid) }) == jsonencode({ DescribeDomain = [["es:DescribeDomain"], ["arn:aws:es:eu-central-1:111122223333:domain/products"]], UseDomainIndex = [["es:ESHttpDelete", "es:ESHttpGet", "es:ESHttpHead", "es:ESHttpPost", "es:ESHttpPut"], ["arn:aws:es:eu-central-1:111122223333:domain/products/products", "arn:aws:es:eu-central-1:111122223333:domain/products/products/*"]] })
    error_message = "The role may use only this store and its secret."
  }
}

run "store_aurora" {
  command = apply

  variables {
    type         = "vector"
    data_sources = {}
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { aurora = { cluster_arn = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-products", database_name = "products", table_name = "knowledge.chunks", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:products-a1b2c3", secret_kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222", columns = { custom_metadata = "custom" } } }
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.storage_configuration[0].type == "RDS" && jsonencode(aws_bedrockagent_knowledge_base.this.storage_configuration[0].rds_configuration[0]) == jsonencode({ resource_arn = "arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-products", credentials_secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:products-a1b2c3", database_name = "products", table_name = "knowledge.chunks", field_mapping = [{ primary_key_field = "id", vector_field = "embedding", text_field = "chunks", metadata_field = "metadata", custom_metadata_field = "custom" }] })
    error_message = "Every field of the store must be sent."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : statement.Sid => [statement.Action, statement.Resource] if !contains(["CallModels", "EncryptSyncs"], statement.Sid) }) == jsonencode({ DecryptSecrets = [["kms:Decrypt"], ["arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222"]], ReadSecrets = [["secretsmanager:GetSecretValue"], ["arn:aws:secretsmanager:eu-central-1:111122223333:secret:products-a1b2c3"]], UseCluster = [["rds-data:BatchExecuteStatement", "rds-data:ExecuteStatement", "rds:DescribeDBClusters"], ["arn:aws:rds:eu-central-1:111122223333:cluster:shop-prod-products"]] })
    error_message = "The role may use only this store and its secret."
  }
}

run "store_mongodb_atlas" {
  command = apply

  variables {
    type         = "vector"
    data_sources = {}
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { mongodb_atlas = { endpoint = "products.a1b2c.mongodb.net", endpoint_service_name = "com.amazonaws.vpce.eu-central-1.vpce-svc-0a1b2c3d4e5f60001", database_name = "products", collection_name = "chunks", index_name = "vectors", text_index_name = "texts", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:atlas-a1b2c3" } }
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.storage_configuration[0].type == "MONGO_DB_ATLAS" && jsonencode(aws_bedrockagent_knowledge_base.this.storage_configuration[0].mongo_db_atlas_configuration[0]) == jsonencode({ endpoint = "products.a1b2c.mongodb.net", endpoint_service_name = "com.amazonaws.vpce.eu-central-1.vpce-svc-0a1b2c3d4e5f60001", database_name = "products", collection_name = "chunks", vector_index_name = "vectors", text_index_name = "texts", credentials_secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:atlas-a1b2c3", field_mapping = [{ vector_field = "embedding", text_field = "AMAZON_BEDROCK_TEXT_CHUNK", metadata_field = "AMAZON_BEDROCK_METADATA" }] })
    error_message = "Every field of the store must be sent."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : statement.Sid => [statement.Action, statement.Resource] if !contains(["CallModels", "EncryptSyncs"], statement.Sid) }) == jsonencode({ ReadSecrets = [["secretsmanager:GetSecretValue"], ["arn:aws:secretsmanager:eu-central-1:111122223333:secret:atlas-a1b2c3"]], UseThirdPartyStore = [["bedrock:AssociateThirdPartyKnowledgeBase"], ["*"]] })
    error_message = "The role may use only this store and its secret."
  }

  assert {
    condition     = jsonencode([for statement in local.role_statements : statement.Condition if statement.Sid == "UseThirdPartyStore"]) == jsonencode([{ StringEquals = { "bedrock:ThirdPartyKnowledgeBaseCredentialsSecretArn" = ["arn:aws:secretsmanager:eu-central-1:111122223333:secret:atlas-a1b2c3"] } }])
    error_message = "The right for a store of another company must be limited to its secret."
  }
}

run "store_pinecone" {
  command = apply

  variables {
    type         = "vector"
    data_sources = {}
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { pinecone = { endpoint = "https://products-a1b2c3.svc.pinecone.io", namespace = "shop", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:shop-prod-vectors-a1b2c3", secret_kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.storage_configuration[0].type == "PINECONE" && jsonencode(aws_bedrockagent_knowledge_base.this.storage_configuration[0].pinecone_configuration[0]) == jsonencode({ connection_string = "https://products-a1b2c3.svc.pinecone.io", namespace = "shop", credentials_secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:shop-prod-vectors-a1b2c3", field_mapping = [{ text_field = "AMAZON_BEDROCK_TEXT_CHUNK", metadata_field = "AMAZON_BEDROCK_METADATA" }] })
    error_message = "Every field of the store must be sent."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : statement.Sid => [statement.Action, statement.Resource] if !contains(["CallModels", "EncryptSyncs"], statement.Sid) }) == jsonencode({ DecryptSecrets = [["kms:Decrypt"], ["arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222"]], ReadSecrets = [["secretsmanager:GetSecretValue"], ["arn:aws:secretsmanager:eu-central-1:111122223333:secret:shop-prod-vectors-a1b2c3"]], UseThirdPartyStore = [["bedrock:AssociateThirdPartyKnowledgeBase"], ["*"]] })
    error_message = "The role may use only this store and its secret."
  }

  assert {
    condition     = jsonencode([for statement in local.role_statements : statement.Condition if statement.Sid == "UseThirdPartyStore"]) == jsonencode([{ StringEquals = { "bedrock:ThirdPartyKnowledgeBaseCredentialsSecretArn" = ["arn:aws:secretsmanager:eu-central-1:111122223333:secret:shop-prod-vectors-a1b2c3"] } }])
    error_message = "The right for a store of another company must be limited to its secret."
  }
}

run "store_redis" {
  command = apply

  variables {
    type         = "vector"
    data_sources = {}
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { redis = { endpoint = "redis-12345.c1.eu-central-1-1.ec2.cloud.redislabs.com:12345", index_name = "products", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:redis-a1b2c3", secret_kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.storage_configuration[0].type == "REDIS_ENTERPRISE_CLOUD" && jsonencode(aws_bedrockagent_knowledge_base.this.storage_configuration[0].redis_enterprise_cloud_configuration[0]) == jsonencode({ endpoint = "redis-12345.c1.eu-central-1-1.ec2.cloud.redislabs.com:12345", vector_index_name = "products", credentials_secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:redis-a1b2c3", field_mapping = [{ vector_field = "embedding", text_field = "AMAZON_BEDROCK_TEXT_CHUNK", metadata_field = "AMAZON_BEDROCK_METADATA" }] })
    error_message = "Every field of the store must be sent."
  }

  assert {
    condition     = jsonencode({ for statement in local.role_statements : statement.Sid => [statement.Action, statement.Resource] if !contains(["CallModels", "EncryptSyncs"], statement.Sid) }) == jsonencode({ DecryptSecrets = [["kms:Decrypt"], ["arn:aws:kms:eu-central-1:111122223333:key/22222222-2222-4222-8222-222222222222"]], ReadSecrets = [["secretsmanager:GetSecretValue"], ["arn:aws:secretsmanager:eu-central-1:111122223333:secret:redis-a1b2c3"]], UseThirdPartyStore = [["bedrock:AssociateThirdPartyKnowledgeBase"], ["*"]] })
    error_message = "The role may use only this store and its secret."
  }

  assert {
    condition     = jsonencode([for statement in local.role_statements : statement.Condition if statement.Sid == "UseThirdPartyStore"]) == jsonencode([{ StringEquals = { "bedrock:ThirdPartyKnowledgeBaseCredentialsSecretArn" = ["arn:aws:secretsmanager:eu-central-1:111122223333:secret:redis-a1b2c3"] } }])
    error_message = "The right for a store of another company must be limited to its secret."
  }
}

run "store_neptune_analytics" {
  command = apply

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", dimensions = 1024 }
    store = {
      neptune_analytics = {
        graph_arn   = "arn:aws:neptune-graph:eu-central-1:111122223333:graph/g-a1b2c3d4e5"
        model_arn   = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0"
        invoke_arns = ["arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0", "arn:aws:bedrock:*::foundation-model/amazon.nova-2-lite-v1:0"]
      }
    }
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.storage_configuration[0].type == "NEPTUNE_ANALYTICS" && aws_bedrockagent_knowledge_base.this.storage_configuration[0].neptune_analytics_configuration[0].graph_arn == "arn:aws:neptune-graph:eu-central-1:111122223333:graph/g-a1b2c3d4e5" && aws_bedrockagent_knowledge_base.this.storage_configuration[0].neptune_analytics_configuration[0].field_mapping[0].text_field == "text" && aws_bedrockagent_knowledge_base.this.storage_configuration[0].neptune_analytics_configuration[0].field_mapping[0].metadata_field == "metadata"
    error_message = "The graph and its fields must be sent."
  }

  assert {
    condition = alltrue([
      for config in aws_bedrockagent_data_source.this["documents"].vector_ingestion_configuration[0].context_enrichment_configuration : config.type == "BEDROCK_FOUNDATION_MODEL"
      && config.bedrock_foundation_model_configuration[0].model_arn == "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0" && config.bedrock_foundation_model_configuration[0].enrichment_strategy_configuration[0].method == "CHUNK_ENTITY_EXTRACTION"
    ]) && length(aws_bedrockagent_data_source.this["documents"].vector_ingestion_configuration[0].context_enrichment_configuration) == 1
    error_message = "Each source of a graph needs the model that builds it."
  }

  assert {
    condition = jsonencode({ for statement in local.role_statements : statement.Sid => [statement.Action, statement.Resource] if contains(["CallModels", "LookUpInferenceProfiles", "UseGraph"], statement.Sid) }) == jsonencode({
      CallModels              = [["bedrock:InvokeModel"], ["arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0", "arn:aws:bedrock:*::foundation-model/amazon.nova-2-lite-v1:0"]]
      LookUpInferenceProfiles = [["bedrock:GetInferenceProfile"], ["*"]]
      UseGraph                = [["neptune-graph:DeleteDataViaQuery", "neptune-graph:GetGraph", "neptune-graph:ReadDataViaQuery", "neptune-graph:WriteDataViaQuery"], ["arn:aws:neptune-graph:eu-central-1:111122223333:graph/g-a1b2c3d4e5"]]
    })
    error_message = "The role may use the graph and both models."
  }
}

run "options_on" {
  command   = apply
  state_key = "options"

  variables {
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/company-baseline"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/company-boundary"
    tracing                  = true
    logs                     = { create = true, retention_in_days = 14 }

    shared_with = {
      Partner = { role_arn = "arn:aws:iam::444455556666:role/assistant" }
      Reader  = { role_arn = "arn:aws:iam::777788889999:role/team/reader", read_documents = true }
    }

    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:eu-central-1:111122223333:shop-prod-alerts"
      thresholds    = { client_errors = 20, requests = 5000, throttles = 5 }
    }
  }

  assert {
    condition = aws_cloudcontrolapi_resource.policy[0].type_name == "AWS::Bedrock::KnowledgeBasePolicy" && jsondecode(aws_cloudcontrolapi_resource.policy[0].desired_state) == {
      KnowledgeBaseId = "KB12345678"
      PolicyDocument = {
        Version = "2012-10-17"
        Statement = [
          { Sid = "Partner", Effect = "Allow", Principal = { AWS = "arn:aws:iam::444455556666:role/assistant" }, Action = ["bedrock:Retrieve"], Resource = "arn:aws:bedrock:eu-central-1:111122223333:knowledge-base/KB12345678" },
          { Sid = "Reader", Effect = "Allow", Principal = { AWS = "arn:aws:iam::777788889999:role/team/reader" }, Action = ["bedrock:Retrieve", "bedrock:CheckIngestedDocumentAcl", "bedrock:GetDocumentContent"], Resource = "arn:aws:bedrock:eu-central-1:111122223333:knowledge-base/KB12345678" },
        ]
      }
    }
    error_message = "Each role must get only its rights, on this knowledge base only."
  }

  assert {
    condition     = module.log_group[0].name == "/aws/vendedlogs/knowledge-base/shop-prod-handbook/sync" && module.log_group[0].kms_key_arn == "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111" && { for key, source in aws_cloudwatch_log_delivery_source.this : key => [source.name, source.log_type, source.resource_arn] } == { logs = ["shop-prod-handbook-knowledge-base-logs", "APPLICATION_LOGS", "arn:aws:bedrock:eu-central-1:111122223333:knowledge-base/KB12345678"], traces = ["shop-prod-handbook-knowledge-base-traces", "TRACES", "arn:aws:bedrock:eu-central-1:111122223333:knowledge-base/KB12345678"] }
    error_message = "Both deliveries must start at this knowledge base, and the log group must use your key."
  }

  assert {
    condition     = aws_cloudwatch_log_delivery_destination.this["traces"].delivery_destination_type == "XRAY" && length(aws_cloudwatch_log_delivery_destination.this["traces"].delivery_destination_configuration) == 0 && aws_cloudwatch_log_delivery_destination.this["logs"].output_format == "json" && aws_cloudwatch_log_delivery_destination.this["logs"].delivery_destination_configuration[0].destination_resource_arn == "arn:aws:logs:eu-central-1:111122223333:log-group:mocked" && length(aws_cloudwatch_log_delivery.this) == 2
    error_message = "Logs go as JSON to the log group, traces to X-Ray."
  }

  assert {
    condition     = jsonencode(keys(module.log_group[0].metric_filter_names)) == jsonencode(["failed_documents"])
    error_message = "The log must count the errors for the alarm."
  }

  assert {
    condition     = local.failure_pattern == "{ ($.level = \"ERROR\") || ($.event.ingestion_job_status = \"FAILED\") || ($.event.connector_document_status.Status = \"FAILED\") || ($.event.status = \"FAILED\") || ($.event.status = \"INGESTION_JOB_FAILED\") }"
    error_message = "The filter must find a failed sync and a failed document of both types, also with the level INFO."
  }

  assert {
    condition = { for key, alarm in local.alarms : key => [alarm.namespace, alarm.metric_name, alarm.statistic, alarm.threshold, alarm.period, alarm.treat_missing_data] } == {
      client_errors    = ["AWS/Bedrock/KnowledgeBases", "ClientErrors", "Sum", 20, 300, "notBreaching"]
      data_size        = ["AWS/Bedrock/KnowledgeBases", "RawDataSize", "Maximum", 8000, 3600, "ignore"]
      failed_documents = ["shop-prod-handbook-knowledge-base", "FailedDocuments", "Sum", 0, 300, "notBreaching"]
      requests         = ["AWS/Bedrock/KnowledgeBases", "Invocations", "Sum", 5000, 300, "notBreaching"]
      server_errors    = ["AWS/Bedrock/KnowledgeBases", "ServerErrors", "Sum", 0, 300, "notBreaching"]
      throttles        = ["AWS/Bedrock/KnowledgeBases", "Throttles", "Sum", 5, 300, "notBreaching"]
    }
    error_message = "Each alarm must watch its metric with the right numbers."
  }

  assert {
    condition     = jsonencode(local.alarms.throttles.dimensions) == jsonencode({ KnowledgeBaseId = "knowledge-base/KB12345678", Operation = "Retrieve" }) && jsonencode(local.alarms.data_size.dimensions) == jsonencode({ KnowledgeBaseId = "knowledge-base/KB12345678" }) && toset(keys(output.alarm_arns)) == toset(["client_errors", "data_size", "failed_documents", "requests", "server_errors", "throttles"])
    error_message = "Each alarm must watch only this knowledge base."
  }
}

run "options_partly" {
  command   = apply
  state_key = "options"

  variables {
    logs   = { create = true }
    alarms = { create = true, disabled = ["failed_documents", "data_size", "requests"], thresholds = { requests = 10 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["server_errors", "throttles"]) && length(module.log_group[0].metric_filter_names) == 0 && jsonencode(keys(aws_cloudwatch_log_delivery.this)) == jsonencode(["logs"]) && length(aws_cloudcontrolapi_resource.policy) == 0
    error_message = "disabled must win, and the filter goes with its alarm."
  }
}

run "options_off" {
  command   = apply
  state_key = "options"

  assert {
    condition     = length(output.alarm_arns) == 0 && length(module.log_group) == 0 && length(aws_cloudwatch_log_delivery_source.this) == 0 && length(aws_cloudwatch_log_delivery_destination.this) == 0 && output.data_source_ids == run.options_on.data_source_ids && output.id == "KB12345678"
    error_message = "Everything extra must go, and the source must stay."
  }
}

run "vector_alarm" {
  command = apply

  variables {
    type         = "vector"
    name         = "products-of-all-the-shops-in-every-country"
    data_sources = {}
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    logs         = { create = true, retention_in_days = 0 }
    alarms       = { create = true, thresholds = { failed_documents = 3 } }
  }

  assert {
    condition     = jsonencode(keys(output.alarm_arns)) == jsonencode(["failed_documents"]) && local.alarms.failed_documents.threshold == 3
    error_message = "vector has one alarm, on the log."
  }

  assert {
    condition     = length(aws_cloudwatch_log_delivery_source.this["logs"].name) <= 60 && startswith(aws_cloudwatch_log_delivery_source.this["logs"].name, "shop-prod-products-of-all-the-sh-")
    error_message = "A long name must be cut with a hash for the delivery, which takes 60 characters."
  }
}

run "longest_uncut_name" {
  command = apply

  variables {
    name    = "aaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    tracing = true
    logs    = { create = true }
  }

  assert {
    condition     = aws_cloudwatch_log_delivery_source.this["traces"].name == "shop-prod-aaaaaaaaaaaaaaaaaaaaaaaaaaaa-knowledge-base-traces" && length(aws_cloudwatch_log_delivery_source.this["traces"].name) == 60 && length(aws_cloudwatch_log_delivery_source.this["logs"].name) == 58
    error_message = "A name of 38 characters must fit the 60 characters of a delivery, for logs and traces."
  }

  assert {
    condition     = alltrue([for key, source in aws_cloudwatch_log_delivery_source.this : source.name == aws_cloudwatch_log_delivery_destination.this[key].name]) && aws_bedrockagent_knowledge_base.this.name == "shop-prod-aaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    error_message = "Source and destination must have the same name, and the knowledge base its full name."
  }
}

run "first_cut_name" {
  command = apply

  variables {
    name    = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    tracing = true
    logs    = { create = true }
  }

  assert {
    condition     = startswith(aws_cloudwatch_log_delivery_source.this["traces"].name, "shop-prod-aaaaaaaaaaaaaaaaaaaaaa-") && endswith(aws_cloudwatch_log_delivery_source.this["traces"].name, "-knowledge-base-traces") && length(aws_cloudwatch_log_delivery_source.this["traces"].name) == 60 && length(aws_cloudwatch_log_delivery_source.this["logs"].name) == 58
    error_message = "A name of 39 characters must fit the 60 characters of a delivery, for logs and traces."
  }

  assert {
    condition     = alltrue([for key, source in aws_cloudwatch_log_delivery_source.this : source.name == aws_cloudwatch_log_delivery_destination.this[key].name]) && aws_bedrockagent_knowledge_base.this.name == "shop-prod-aaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    error_message = "Source and destination must have the same name, and the knowledge base its full name."
  }
}

run "longest_name" {
  command = apply

  variables {
    name    = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    tracing = true
    logs    = { create = true }
  }

  assert {
    condition     = startswith(aws_cloudwatch_log_delivery_source.this["traces"].name, "shop-prod-aaaaaaaaaaaaaaaaaaaaaa-") && endswith(aws_cloudwatch_log_delivery_source.this["traces"].name, "-knowledge-base-traces") && length(aws_cloudwatch_log_delivery_source.this["traces"].name) == 60 && length(aws_cloudwatch_log_delivery_source.this["logs"].name) == 58
    error_message = "A name of 100 characters must fit the 60 characters of a delivery, for logs and traces."
  }

  assert {
    condition     = alltrue([for key, source in aws_cloudwatch_log_delivery_source.this : source.name == aws_cloudwatch_log_delivery_destination.this[key].name]) && aws_bedrockagent_knowledge_base.this.name == "shop-prod-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    error_message = "Source and destination must have the same name, and the knowledge base its full name."
  }
}

run "own_role" {
  command = apply

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/service/knowledge" }
  }

  assert {
    condition     = length(module.role) == 0 && aws_bedrockagent_knowledge_base.this.role_arn == "arn:aws:iam::111122223333:role/service/knowledge" && output.role_arn == "arn:aws:iam::111122223333:role/service/knowledge"
    error_message = "With your own role the module must make none."
  }
}

run "source_before" {
  command   = apply
  state_key = "replace"

  variables {
    data_sources = { a = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-a" } }, b = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-b" } }, c = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-c" } } }
  }
}

run "source_kind_changed" {
  command   = apply
  state_key = "replace"

  variables {
    data_sources = { a = { custom = {} }, b = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-b" }, access_lists = true }, c = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-other" }, media = ["images"] } }
  }

  assert {
    condition     = output.data_source_ids["a"] != run.source_before.data_source_ids["a"] && output.data_source_ids["b"] != run.source_before.data_source_ids["b"] && output.data_source_ids["c"] == run.source_before.data_source_ids["c"]
    error_message = "Another kind of source or access lists need a new source. Another bucket does not."
  }
}

run "renamed" {
  command   = apply
  state_key = "replace"

  variables {
    name         = "guides"
    data_sources = { a = { custom = {} }, b = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-b" }, access_lists = true }, c = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-other" }, media = ["images"] } }
  }

  assert {
    condition     = aws_bedrockagent_knowledge_base.this.name == "shop-prod-guides" && output.data_source_ids == run.source_kind_changed.data_source_ids
    error_message = "A new name must keep every source."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  providers = {
    aws = aws.china
  }

  variables {
    kms_key_arn  = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    data_sources = { documents = { s3 = { bucket_arn = "arn:aws-cn:s3:::shop-prod-handbook", kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111" } } }
    logs         = { create = true }
  }

  assert {
    condition     = strcontains(jsonencode(local.role_statements), "{\"kms:ViaService\":\"s3.cn-north-1.amazonaws.com.cn\"}") && output.arn == "arn:aws-cn:bedrock:cn-north-1:111122223333:knowledge-base/KB12345678" && jsondecode(local.connector_parameters["documents"]).connectionConfiguration.bucketName == "shop-prod-handbook"
    error_message = "ARNs and service names must use the partition."
  }
}

run "govcloud" {
  command   = apply
  state_key = "govcloud"

  providers = {
    aws = aws.govcloud
  }

  variables {
    kms_key_arn = "arn:aws-us-gov:kms:us-gov-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    embedding   = { model_arn = "arn:aws-us-gov:bedrock:us-gov-west-1::foundation-model/amazon.titan-embed-text-v2:0", dimensions = 1024 }
  }

  assert {
    condition     = output.id == "KB12345678"
    error_message = "GovCloud works with a bucket and a model of your own."
  }
}

run "rejects_govcloud_sharing" {
  command         = plan
  state_key       = "govcloud"
  expect_failures = [aws_cloudcontrolapi_resource.policy]

  providers = {
    aws = aws.govcloud
  }

  variables {
    kms_key_arn = "arn:aws-us-gov:kms:us-gov-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    embedding   = { model_arn = "arn:aws-us-gov:bedrock:us-gov-west-1::foundation-model/amazon.titan-embed-text-v2:0" }
    shared_with = { Partner = { role_arn = "arn:aws-us-gov:iam::444455556666:role/assistant" } }
  }
}

run "rejects_govcloud_without_model" {
  command         = plan
  expect_failures = [aws_bedrockagent_knowledge_base.this]

  providers = {
    aws = aws.govcloud
  }

  variables {
    kms_key_arn = "arn:aws-us-gov:kms:us-gov-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }
}

run "rejects_govcloud_with_access_lists" {
  command         = plan
  expect_failures = [aws_bedrockagent_knowledge_base.this]

  providers = {
    aws = aws.govcloud
  }

  variables {
    kms_key_arn  = "arn:aws-us-gov:kms:us-gov-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    embedding    = { model_arn = "arn:aws-us-gov:bedrock:us-gov-west-1::foundation-model/amazon.titan-embed-text-v2:0" }
    data_sources = { documents = { s3 = { bucket_arn = "arn:aws-us-gov:s3:::shop-prod-handbook" }, access_lists = true } }
  }
}

run "rejects_application" {
  command         = plan
  expect_failures = [var.application]

  variables {
    application = "Shop"
  }
}

run "rejects_application_double_hyphen" {
  command         = plan
  expect_failures = [var.application]

  variables {
    application = "shop--x"
  }
}

run "rejects_environment" {
  command         = plan
  expect_failures = [var.environment]

  variables {
    environment = "production"
  }
}

run "rejects_name" {
  command         = plan
  expect_failures = [var.name]

  variables {
    name = "handbook-"
  }
}

run "rejects_long_name" {
  command         = plan
  expect_failures = [var.name]

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }
}

run "rejects_too_many_tags" {
  command         = plan
  expect_failures = [var.tags]

  variables {
    tags = { for number in range(47) : "key${number}" => "x" }
  }
}

run "rejects_aws_tags" {
  command         = plan
  expect_failures = [var.tags]

  variables {
    tags = { "AWS:team" = "x" }
  }
}

run "rejects_empty_description" {
  command         = plan
  expect_failures = [var.description]

  variables {
    description = ""
  }
}

run "rejects_long_description" {
  command         = plan
  expect_failures = [var.description]

  variables {
    description = join("", [for number in range(201) : "x"])
  }
}

run "rejects_type" {
  command         = plan
  expect_failures = [var.type]

  variables {
    type = "kendra"
  }
}

run "rejects_encryption" {
  command         = plan
  expect_failures = [var.encryption]

  variables {
    encryption  = "off"
    kms_key_arn = null
  }
}

run "rejects_key_id" {
  command         = plan
  expect_failures = [var.kms_key_arn]

  variables {
    kms_key_arn = "11111111-1111-4111-8111-111111111111"
  }
}

run "rejects_no_key" {
  command         = plan
  expect_failures = [var.kms_key_arn]

  variables {
    kms_key_arn = null
  }
}

run "rejects_key_with_aws_key" {
  command         = plan
  expect_failures = [var.kms_key_arn]

  variables {
    encryption = "aws_key"
  }
}

run "rejects_vector_without_model" {
  command         = plan
  expect_failures = [var.embedding]

  variables {
    type  = "vector"
    store = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
  }
}

run "rejects_model" {
  command         = plan
  expect_failures = [var.embedding]

  variables {
    embedding = { model_arn = "amazon.titan-embed-text-v2:0" }
  }
}

run "rejects_profile_without_arns" {
  command         = plan
  expect_failures = [var.embedding]

  variables {
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.cohere.embed-v4:0" }
  }
}

run "rejects_arns_without_profile" {
  command         = plan
  expect_failures = [var.embedding]

  variables {
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", invoke_arns = ["arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0"] }
  }
}

run "rejects_bad_invoke_arns" {
  command         = plan
  expect_failures = [var.embedding]

  variables {
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.cohere.embed-v4:0", invoke_arns = ["*"] }
  }
}

run "rejects_empty_invoke_arns" {
  command         = plan
  expect_failures = [var.embedding]

  variables {
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.cohere.embed-v4:0", invoke_arns = [] }
  }
}

run "rejects_managed_dimensions" {
  command         = plan
  expect_failures = [var.embedding]

  variables {
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", dimensions = 512 }
  }
}

run "rejects_dimensions" {
  command         = plan
  expect_failures = [var.embedding]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", dimensions = 4097 }
    store     = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
  }
}

run "rejects_half_dimensions" {
  command         = plan
  expect_failures = [var.embedding]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", dimensions = 0.5 }
    store     = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
  }
}

run "rejects_binary_store" {
  command         = plan
  expect_failures = [var.embedding]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", dimensions = 512, binary = true }
    store     = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
  }
}

run "rejects_binary_without_dimensions" {
  command         = plan
  expect_failures = [var.embedding]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", binary = true }
    store     = { opensearch_serverless = { collection_arn = "arn:aws:aoss:eu-central-1:111122223333:collection/a1b2c3d4e5", index_name = "products" } }
  }
}

run "rejects_managed_store" {
  command         = plan
  expect_failures = [var.store]

  variables {
    store = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
  }
}

run "rejects_vector_without_store" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
  }
}

run "rejects_empty_store" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = {}
  }
}

run "rejects_two_stores" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" }, opensearch_serverless = { collection_arn = "arn:aws:aoss:eu-central-1:111122223333:collection/a1b2c3d4e5", index_name = "products" } }
  }
}

run "rejects_vector_bucket_without_index" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products" } }
  }
}

run "rejects_collection" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { opensearch_serverless = { collection_arn = "products", index_name = "products" } }
  }
}

run "rejects_domain" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { opensearch = { domain_arn = "products", endpoint = "search.example.com", index_name = "products" } }
  }
}

run "rejects_domain_endpoint" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { opensearch = { domain_arn = "arn:aws:es:eu-central-1:111122223333:domain/products", endpoint = "http://search.example.com", index_name = "products" } }
  }
}

run "rejects_cluster" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { aurora = { cluster_arn = "arn:aws:rds:eu-central-1:111122223333:db:products", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:products-a1b2c3", database_name = "products", table_name = "chunks" } }
  }
}

run "rejects_table" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { aurora = { cluster_arn = "arn:aws:rds:eu-central-1:111122223333:cluster:products", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:products-a1b2c3", database_name = "products", table_name = "a table" } }
  }
}

run "rejects_database" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { aurora = { cluster_arn = "arn:aws:rds:eu-central-1:111122223333:cluster:products", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:products-a1b2c3", database_name = "", table_name = "chunks" } }
  }
}

run "rejects_graph" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { neptune_analytics = { graph_arn = "g-a1b2c3d4e5", model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" } }
  }
}

run "rejects_graph_model" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { neptune_analytics = { graph_arn = "arn:aws:neptune-graph:eu-central-1:111122223333:graph/g-a1b2c3d4e5", model_arn = "nova" } }
  }
}

run "rejects_graph_profile_without_arns" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { neptune_analytics = { graph_arn = "arn:aws:neptune-graph:eu-central-1:111122223333:graph/g-a1b2c3d4e5", model_arn = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0" } }
  }
}

run "rejects_graph_empty_arns" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { neptune_analytics = { graph_arn = "arn:aws:neptune-graph:eu-central-1:111122223333:graph/g-a1b2c3d4e5", model_arn = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0", invoke_arns = [] } }
  }
}

run "rejects_graph_bad_arns" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { neptune_analytics = { graph_arn = "arn:aws:neptune-graph:eu-central-1:111122223333:graph/g-a1b2c3d4e5", model_arn = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0", invoke_arns = ["*"] } }
  }
}

run "rejects_user_in_endpoint" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { redis = { endpoint = "user:word@redis.example.com", index_name = "products", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:redis-a1b2c3" } }
  }
}

run "rejects_store_secret" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { pinecone = { endpoint = "https://a.example.com", secret_arn = "my-secret" } }
  }
}

run "rejects_store_key" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products", kms_key_arn = "alias/x" } }
  }
}

run "rejects_empty_index" {
  command         = plan
  expect_failures = [var.store]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { opensearch_serverless = { collection_arn = "arn:aws:aoss:eu-central-1:111122223333:collection/a1b2c3d4e5", index_name = "" } }
  }
}

run "rejects_managed_image_storage" {
  command         = plan
  expect_failures = [var.image_storage]

  variables {
    image_storage = { bucket_arn = "arn:aws:s3:::shop-prod-pictures" }
  }
}

run "rejects_image_storage_path" {
  command         = plan
  expect_failures = [var.image_storage]

  variables {
    type          = "vector"
    embedding     = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store         = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    image_storage = { bucket_arn = "arn:aws:s3:::shop-prod-pictures/x" }
  }
}

run "rejects_image_storage_key" {
  command         = plan
  expect_failures = [var.image_storage]

  variables {
    type          = "vector"
    embedding     = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store         = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    image_storage = { bucket_arn = "arn:aws:s3:::shop-prod-pictures", kms_key_arn = "alias/x" }
  }
}

run "rejects_source_label" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { "my files" = { custom = {} } }
  }
}

run "rejects_source_null" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = null }
  }
}

run "rejects_no_kind" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { description = "x" } }
  }
}

run "rejects_two_kinds" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, custom = {} } }
  }
}

run "rejects_source_description" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, description = "" } }
  }
}

run "rejects_bucket_path" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook/x" } } }
  }
}

run "rejects_bucket_owner" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", account_id = "1" } } }
  }
}

run "rejects_prefix_slash" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", prefixes = ["/x"] } } }
  }
}

run "rejects_metadata_uri" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", metadata_prefix = "s3://x/y" } } }
  }
}

run "rejects_vector_two_prefixes" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", prefixes = ["a/", "b/"] } } }
  }
}

run "rejects_vector_patterns" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", include_patterns = [".*"] } } }
  }
}

run "rejects_vector_exclude_prefixes" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", exclude_prefixes = ["a/"] } } }
  }
}

run "rejects_vector_exclude_patterns" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", exclude_patterns = ["a/"] } } }
  }
}

run "rejects_vector_file_size" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", max_file_size_mb = 10 } } }
  }
}

run "rejects_vector_metadata_prefix" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", metadata_prefix = "m/" } } }
  }
}

run "rejects_file_size" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", max_file_size_mb = 0 } } }
  }
}

run "rejects_half_file_size" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", max_file_size_mb = 1.5 } } }
  }
}

run "rejects_access_list_without_access_lists" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", access_list_key = "a.json" } } }
  }
}

run "rejects_vector_connector" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { connector = { type = "CONFLUENCE", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3", settings = jsonencode({ connectionConfiguration = { authType = "BASIC" } }) } } }
  }
}

run "rejects_connector_type" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "SLACK", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3", settings = jsonencode({ connectionConfiguration = { authType = "BASIC" } }) } } }
  }
}

run "rejects_settings_text" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "CONFLUENCE", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3", settings = "x" } } }
  }
}

run "rejects_settings_without_connection" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "CONFLUENCE", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3", settings = jsonencode({ a = 1 }) } } }
  }
}

run "rejects_settings_with_type" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "CONFLUENCE", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3", settings = jsonencode({ type = "BOX", connectionConfiguration = { a = "b" } }) } } }
  }
}

run "rejects_settings_with_secret_arn" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "CONFLUENCE", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3", settings = jsonencode({ connectionConfiguration = { secretArn = "x" } }) } } }
  }
}

run "rejects_settings_with_secret" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "CONFLUENCE", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3", settings = jsonencode({ connectionConfiguration = { clientSecret = "x" } }) } } }
  }
}

run "rejects_connector_without_secret" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "CONFLUENCE", settings = jsonencode({ connectionConfiguration = { authType = "BASIC" } }) } } }
  }
}

run "rejects_connector_secret" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "WEB", secret_arn = "x", settings = jsonencode({ connectionConfiguration = { authType = "BASIC" } }) } } }
  }
}

run "rejects_renew_without_secret" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "WEB", renew_secret = true, settings = jsonencode({ connectionConfiguration = { authType = "BASIC" } }) } } }
  }
}

run "rejects_secret_key_without_secret" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "WEB", secret_kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111", settings = jsonencode({ connectionConfiguration = { authType = "BASIC" } }) } } }
  }
}

run "rejects_certificate" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "SHAREPOINT", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3", settings = jsonencode({ connectionConfiguration = { authType = "BASIC" } }), certificate = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", key = "/x" } } } }
  }
}

run "rejects_certificate_bucket" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "SHAREPOINT", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:wiki-a1b2c3", settings = jsonencode({ connectionConfiguration = { authType = "BASIC" } }), certificate = { bucket_arn = "x", key = "x" } } } }
  }
}

run "rejects_source_key" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook", kms_key_arn = "alias/x" } } }
  }
}

run "rejects_vector_access_lists" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, access_lists = true } }
  }
}

run "rejects_web_access_lists" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { connector = { type = "WEB", settings = jsonencode({ connectionConfiguration = { authType = "BASIC" } }) }, access_lists = true } }
  }
}

run "rejects_media" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, media = ["text"] } }
  }
}

run "rejects_vector_media" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, media = ["images"] } }
  }
}

run "rejects_sync" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, sync = { every = "hour" } } }
  }
}

run "rejects_sync_day_with_day" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, sync = { every = "day", day = "monday" } } }
  }
}

run "rejects_sync_week_without_day" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, sync = { every = "week" } } }
  }
}

run "rejects_sync_month_day" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, sync = { every = "month", day = "29" } } }
  }
}

run "rejects_vector_sync" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, sync = { every = "day" } } }
  }
}

run "rejects_custom_sync" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { custom = {}, sync = { every = "day" } } }
  }
}

run "rejects_delete_percent" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, max_delete_percent = 101 } }
  }
}

run "rejects_vector_delete_percent" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, max_delete_percent = 10 } }
  }
}

run "rejects_custom_delete_percent" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { custom = {}, max_delete_percent = 10 } }
  }
}

run "rejects_empty_chunking" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = {} } }
  }
}

run "rejects_two_ways_of_chunking" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = { none = {}, fixed = {} } } }
  }
}

run "rejects_managed_hierarchical" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = { hierarchical = { parent_tokens = 1500, child_tokens = 300, overlap_tokens = 60 } } } }
  }
}

run "rejects_managed_semantic" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = { semantic = { max_tokens = 300, buffer_size = 0, breakpoint_percentile = 95 } } } }
  }
}

run "rejects_managed_parsing" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, parsing = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" } } }
  }
}

run "rejects_managed_transformation" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, transformation = { function_arn = "arn:aws:lambda:eu-central-1:111122223333:function:cut", bucket_arn = "arn:aws:s3:::work" } } }
  }
}

run "rejects_managed_keep_vectors" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, keep_vectors = true } }
  }
}

run "rejects_fixed_tokens" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = { fixed = { max_tokens = 8193 } } } }
  }
}

run "rejects_fixed_overlap" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = { fixed = { overlap_percentage = 0 } } } }
  }
}

run "rejects_child_above_parent" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = { hierarchical = { parent_tokens = 300, child_tokens = 300, overlap_tokens = 60 } } } }
  }
}

run "rejects_overlap_above_child" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = { hierarchical = { parent_tokens = 1500, child_tokens = 300, overlap_tokens = 300 } } } }
  }
}

run "rejects_semantic_buffer" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = { semantic = { max_tokens = 300, buffer_size = 2, breakpoint_percentile = 95 } } } }
  }
}

run "rejects_semantic_percentile" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = { semantic = { max_tokens = 300, buffer_size = 0, breakpoint_percentile = 49 } } } }
  }
}

run "rejects_semantic_tokens" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, chunking = { semantic = { max_tokens = 0, buffer_size = 0, breakpoint_percentile = 95 } } } }
  }
}

run "rejects_parsing_model" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, parsing = { model_arn = "nova" } } }
  }
}

run "rejects_parsing_profile_without_arns" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, parsing = { model_arn = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0" } } }
  }
}

run "rejects_parsing_bad_arns" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, parsing = { model_arn = "arn:aws:bedrock:eu-central-1:111122223333:inference-profile/eu.amazon.nova-2-lite-v1:0", invoke_arns = ["*"] } } }
  }
}

run "rejects_parsing_prompt" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, parsing = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", prompt = "" } } }
  }
}

run "rejects_images_without_storage" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, parsing = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", images = true } } }
  }
}

run "rejects_transformation_function" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, transformation = { function_arn = "cut", bucket_arn = "arn:aws:s3:::work" } } }
  }
}

run "rejects_transformation_bucket" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, transformation = { function_arn = "arn:aws:lambda:eu-central-1:111122223333:function:cut", bucket_arn = "work" } } }
  }
}

run "rejects_transformation_prefix" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, transformation = { function_arn = "arn:aws:lambda:eu-central-1:111122223333:function:cut", bucket_arn = "arn:aws:s3:::work", prefix = "/x" } } }
  }
}

run "rejects_graph_custom_source" {
  command         = plan
  expect_failures = [var.data_sources]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { neptune_analytics = { graph_arn = "arn:aws:neptune-graph:eu-central-1:111122223333:graph/g-a1b2c3d4e5", model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" } }
    data_sources = { x = { custom = {} } }
  }
}

run "rejects_role" {
  command         = plan
  expect_failures = [var.role]

  variables {
    role = { arn = "knowledge" }
  }
}

run "rejects_role_with_policies" {
  command         = plan
  expect_failures = [var.role]

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/x" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/x"]
  }
}

run "rejects_role_with_boundary" {
  command         = plan
  expect_failures = [var.role]

  variables {
    role                     = { arn = "arn:aws:iam::111122223333:role/x" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/x"
  }
}

run "rejects_policy_arns" {
  command         = plan
  expect_failures = [var.managed_policy_arns]

  variables {
    managed_policy_arns = ["x"]
  }
}

run "rejects_boundary" {
  command         = plan
  expect_failures = [var.permissions_boundary_arn]

  variables {
    permissions_boundary_arn = "x"
  }
}

run "rejects_vector_shared" {
  command         = plan
  expect_failures = [var.shared_with]

  variables {
    type        = "vector"
    embedding   = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store       = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    shared_with = { Partner = { role_arn = "arn:aws:iam::444455556666:role/assistant" } }
  }
}

run "rejects_share_label" {
  command         = plan
  expect_failures = [var.shared_with]

  variables {
    shared_with = { my-partner = { role_arn = "arn:aws:iam::444455556666:role/assistant" } }
  }
}

run "rejects_share_account" {
  command         = plan
  expect_failures = [var.shared_with]

  variables {
    shared_with = { Partner = { role_arn = "arn:aws:iam::444455556666:root" } }
  }
}

run "rejects_share_star" {
  command         = plan
  expect_failures = [var.shared_with]

  variables {
    shared_with = { Partner = { role_arn = "arn:aws:iam::444455556666:role/*" } }
  }
}

run "rejects_retention" {
  command         = plan
  expect_failures = [var.logs]

  variables {
    logs = { create = true, retention_in_days = 2 }
  }
}

run "rejects_vector_tracing" {
  command         = plan
  expect_failures = [var.tracing]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    tracing   = true
  }
}

run "rejects_topic" {
  command         = plan
  expect_failures = [var.alarms]

  variables {
    alarms = { sns_topic_arn = "x" }
  }
}

run "rejects_alarm_key" {
  command         = plan
  expect_failures = [var.alarms]

  variables {
    alarms = { disabled = ["errors"] }
  }
}

run "rejects_vector_alarm_key" {
  command         = plan
  expect_failures = [var.alarms]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    alarms    = { thresholds = { throttles = 1 } }
  }
}

run "rejects_negative_threshold" {
  command         = plan
  expect_failures = [var.alarms]

  variables {
    alarms = { thresholds = { throttles = -1 } }
  }
}

run "rejects_failed_documents_without_logs" {
  command         = plan
  expect_failures = [var.alarms]

  variables {
    alarms = { create = true, thresholds = { failed_documents = 1 } }
  }
}

run "rejects_vector_alarms_without_logs" {
  command         = plan
  expect_failures = [var.alarms]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    alarms    = { create = true }
  }
}

run "rejects_role_of_another_account" {
  command         = plan
  expect_failures = [aws_bedrockagent_knowledge_base.this]

  variables {
    role = { arn = "arn:aws:iam::444455556666:role/x" }
  }
}

run "rejects_store_of_another_region" {
  command         = plan
  expect_failures = [aws_bedrockagent_knowledge_base.this]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-west-1:111122223333:bucket/shop-prod-products/index/products" } }
  }
}

run "rejects_cluster_of_another_account" {
  command         = plan
  expect_failures = [aws_bedrockagent_knowledge_base.this]

  variables {
    type      = "vector"
    embedding = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store     = { aurora = { cluster_arn = "arn:aws:rds:eu-central-1:444455556666:cluster:products", secret_arn = "arn:aws:secretsmanager:eu-central-1:111122223333:secret:products-a1b2c3", database_name = "products", table_name = "chunks" } }
  }
}

run "rejects_function_of_another_region" {
  command         = plan
  expect_failures = [aws_bedrockagent_data_source.this]

  variables {
    type         = "vector"
    embedding    = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0" }
    store        = { s3_vectors = { index_arn = "arn:aws:s3vectors:eu-central-1:111122223333:bucket/shop-prod-products/index/products" } }
    data_sources = { x = { s3 = { bucket_arn = "arn:aws:s3:::shop-prod-handbook" }, transformation = { function_arn = "arn:aws:lambda:eu-west-1:111122223333:function:cut", bucket_arn = "arn:aws:s3:::work" } } }
  }
}

run "rejects_key_of_another_region" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }
}

run "rejects_disabled_key" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Disabled", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }
}

run "rejects_key_of_aws" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }
}

run "rejects_rsa_key" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }
}

run "rejects_signing_key" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY", aws_account_id = "111122223333" }
  }
}

run "rejects_key_of_another_account" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }
}
