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
  region = "eu-central-1"
}

locals {
  account_id = "111122223333"
  region     = "eu-central-1"
  models     = "arn:aws:bedrock:${local.region}::foundation-model"
  secrets    = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "knowledge"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] },
      ]
    }

    s3vectors-indexing = {
      principals = { Service = ["indexing.s3vectors.amazonaws.com"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3vectors:${local.region}:${local.account_id}:bucket/*"] },
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "ForAnyValue:StringEquals", variable = "kms:EncryptionContextKeys", values = ["aws:s3vectors:arn", "aws:s3vectors:resource-id"] },
      ]
    }
  }

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "knowledge-alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-*"
  }
}

module "documents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "handbook"
  kms_key_arn = module.kms.arn
}

module "handbook" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/knowledge-base?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "handbook"
  description = "Rules and guides for the staff"
  tags        = { Team = "people" }
  type        = "managed"
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  data_sources = {
    documents = {
      description = "Files of the people team"

      s3 = {
        bucket_arn       = module.documents.arn
        account_id       = local.account_id
        kms_key_arn      = module.kms.arn
        prefixes         = ["guides/", "rules/"]
        exclude_prefixes = ["guides/drafts/"]
        include_patterns = [".*\\.pdf", ".*\\.docx"]
        exclude_patterns = [".*/~.*"]
        max_file_size_mb = 100
        metadata_prefix  = "metadata/"
        access_list_key  = "access/lists.json"
      }

      access_lists       = true
      media              = ["images"]
      sync               = { every = "day" }
      max_delete_percent = 10
      chunking           = { fixed = { max_tokens = 500, overlap_percentage = 20 } }
    }

    intranet = {
      connector = {
        type               = "SHAREPOINT"
        secret_arn         = "${local.secrets}:shop-prod-sharepoint-a1b2c3"
        secret_kms_key_arn = module.kms.arn

        certificate = {
          bucket_arn  = module.documents.arn
          key         = "certificates/sharepoint.pfx"
          kms_key_arn = module.kms.arn
        }

        settings = jsonencode({
          connectionConfiguration = {
            tenantId = "11111111-1111-4111-8111-111111111111"
            authType = "ENTRA_ID_APP_ONLY"
          }
          dataEntityConfiguration = {
            crawlFiles = true
            crawlPages = true
            siteUrls   = ["https://example.sharepoint.com/sites/people"]
          }
        })
      }

      sync = { every = "week", day = "sunday" }
    }

    website = {
      connector = {
        type = "WEB"

        settings = jsonencode({
          connectionConfiguration = { authType = "NO_AUTH", seedUrls = ["https://www.example.com/help"] }
          crawlConfiguration      = { crawlDepth = 3, syncScope = "PATH_SPECIFIC" }
        })
      }

      sync = { every = "month", day = "last" }
    }

    tickets = { custom = {} }
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/company-boundary"

  shared_with = {
    Partner = { role_arn = "arn:aws:iam::444455556666:role/assistant", read_documents = true }
  }

  logs    = { create = true, retention_in_days = 14 }
  tracing = true

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["data_size"]
    thresholds    = { client_errors = 20, requests = 5000 }
  }
}

module "assistant_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "assistant"
  trusted_services    = ["lambda.amazonaws.com"]
  managed_policy_arns = ["arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"]

  inline_policies = {
    search-handbook = { json = module.handbook.retrieve_policy_json }
    search-products = { json = module.products.retrieve_policy_json }
  }
}

module "pictures" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "product-pictures"
  kms_key_arn = module.kms.arn
}

module "vectors" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/vector?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "products"
  kms_key_arn = module.kms.arn

  indexes = {
    products = { dimension = 512, distance_metric = "cosine", for_bedrock = true }
  }
}

module "products" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/knowledge-base?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "products"
  type        = "vector"
  kms_key_arn = module.kms.arn

  embedding = {
    model_arn  = "${local.models}/amazon.titan-embed-text-v2:0"
    dimensions = 512
  }

  store = {
    s3_vectors = { index_arn = module.vectors.index_arns["products"], kms_key_arn = module.kms.arn }
  }

  image_storage = { bucket_arn = module.pictures.arn, kms_key_arn = module.kms.arn }

  data_sources = {
    manuals = {
      s3       = { bucket_arn = "arn:aws:s3:::partner-manuals", account_id = "444455556666", prefixes = ["en/"] }
      chunking = { fixed = {} }

      parsing = {
        model_arn = "arn:aws:bedrock:${local.region}:${local.account_id}:inference-profile/eu.amazon.nova-2-lite-v1:0"
        prompt    = "Write down all text and describe each picture in one sentence."
        images    = true

        invoke_arns = [
          "arn:aws:bedrock:${local.region}:${local.account_id}:inference-profile/eu.amazon.nova-2-lite-v1:0",
          "arn:aws:bedrock:*::foundation-model/amazon.nova-2-lite-v1:0",
        ]
      }

      transformation = {
        function_arn = "arn:aws:lambda:${local.region}:${local.account_id}:function:shop-prod-add-product-number"
        bucket_arn   = module.documents.arn
        prefix       = "transformation"
        kms_key_arn  = module.kms.arn
      }
    }
  }

  logs   = { create = true }
  alarms = { create = true, sns_topic_arn = module.alerts.arn }
}

module "sync" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/scheduler?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "knowledge"
  kms_key_arn = module.kms.arn

  schedules = {
    products = {
      expression = "cron(0 3 * * ? *)"

      target = {
        type  = "universal"
        input = jsonencode({ KnowledgeBaseId = module.products.id, DataSourceId = module.products.data_source_ids["manuals"] })

        universal = {
          service       = "bedrockagent"
          action        = "startIngestionJob"
          iam_actions   = ["bedrock:StartIngestionJob"]
          iam_resources = [module.products.arn]
        }
      }
    }
  }
}

module "rules" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/knowledge-base?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "rules"
  kms_key_arn  = module.kms.arn
  role         = { arn = "arn:aws:iam::${local.account_id}:role/shop-prod-knowledge" }
  data_sources = { rules = { s3 = { bucket_arn = module.documents.arn, kms_key_arn = module.kms.arn, prefixes = ["rules/"] } } }
}

module "support_vectors" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/serverless?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "support"
  type                = "vector"
  kms_key_arn         = module.kms.arn
  network             = { bedrock = true }
  writer_arns         = { knowledge = module.support.role_arn }
  terraform_role_arns = { pipeline = "arn:aws:iam::${local.account_id}:role/deploy" }

  indexes = {
    support = { vectors = { embedding = { dimensions = 1024 } }, fields = { product = "keyword" }, for_bedrock = true }
  }
}

module "support" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/knowledge-base?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "support"
  type         = "vector"
  kms_key_arn  = module.kms.arn
  embedding    = { model_arn = "${local.models}/amazon.titan-embed-text-v2:0", dimensions = 1024 }
  data_sources = { answers = { s3 = { bucket_arn = module.documents.arn, kms_key_arn = module.kms.arn, prefixes = ["support/"] } } }

  store = {
    opensearch_serverless = {
      collection_arn = module.support_vectors.arn
      index_name     = module.support_vectors.index_names["support"]
    }
  }
}
