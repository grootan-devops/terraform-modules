provider "aws" {
  region = "eu-central-1"
}

variables {
  application = "knowledge-sbx"
  environment = "dev"
  name        = "it"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    name                    = "key"
    deletion_window_in_days = 7

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.eu-central-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-central-1:*:log-group:/aws/vendedlogs/knowledge-base/knowledge-sbx-*"] }]
      }

      s3vectors-indexing = {
        principals = { Service = ["indexing.s3vectors.amazonaws.com"] }
        actions    = ["kms:Decrypt"]
        conditions = [
          { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3vectors:eu-central-1:*:bucket/knowledge-sbx-*"] },
          { test = "ForAnyValue:StringEquals", variable = "kms:EncryptionContextKeys", values = ["aws:s3vectors:arn", "aws:s3vectors:resource-id"] },
        ]
      }
    }
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    name          = "documents"
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
  }
}

run "setup_vectors" {
  state_key = "vectors"

  module {
    source = "../../storage/s3/vector"
  }

  variables {
    name          = "vectors"
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true
    indexes       = { documents = { dimension = 256, distance_metric = "cosine", for_bedrock = true } }
  }
}

run "setup_reader" {
  state_key = "reader"

  module {
    source = "../../security/iam/role"
  }

  variables {
    name             = "reader"
    trusted_services = ["lambda.amazonaws.com"]
  }
}

run "managed" {
  state_key = "managed"

  variables {
    kms_key_arn = run.setup_kms.arn
    data_sources = {
      documents = { s3 = { bucket_arn = run.setup_bucket.arn, kms_key_arn = run.setup_kms.arn } }
      api       = { custom = {} }
      website   = { connector = { type = "WEB", settings = jsonencode({ connectionConfiguration = { authType = "NO_AUTH", seedUrls = ["https://www.example.com"] } }) } }
    }
  }

  assert {
    condition     = can(regex("^[0-9A-Z]{10}$", output.id)) && endswith(output.arn, ":knowledge-base/${output.id}") && length(output.data_source_ids) == 3
    error_message = "AWS must create a managed knowledge base with your key and three sources."
  }
}

run "managed_no_change" {
  command   = plan
  state_key = "managed"

  variables {
    kms_key_arn = run.setup_kms.arn
    data_sources = {
      documents = { s3 = { bucket_arn = run.setup_bucket.arn, kms_key_arn = run.setup_kms.arn } }
      api       = { custom = {} }
      website   = { connector = { type = "WEB", settings = jsonencode({ connectionConfiguration = { authType = "NO_AUTH", seedUrls = ["https://www.example.com"] } }) } }
    }
  }

  assert {
    condition     = output.id == run.managed.id && output.data_source_ids == run.managed.data_source_ids
    error_message = "A second plan must not replace the knowledge base or a source."
  }
}

run "managed_changes_in_place" {
  state_key = "managed"

  variables {
    name        = "renamed"
    description = "changed"
    kms_key_arn = run.setup_kms.arn
    logs        = { create = true }
    tracing     = true
    shared_with = { Reader = { role_arn = run.setup_reader.arn, read_documents = true } }
    alarms      = { create = true, thresholds = { client_errors = 1, requests = 100 } }

    data_sources = {
      documents = {
        s3                 = { bucket_arn = run.setup_bucket.arn, kms_key_arn = run.setup_kms.arn, prefixes = ["a/", "b/"], exclude_patterns = [".*\\.tmp"], max_file_size_mb = 10, metadata_prefix = "metadata/" }
        media              = ["audio", "images", "video"]
        sync               = { every = "month", day = "last" }
        max_delete_percent = 100
      }
      api     = { custom = {} }
      website = { connector = { type = "WEB", settings = jsonencode({ connectionConfiguration = { authType = "NO_AUTH", seedUrls = ["https://www.example.com"] } }) } }
    }
  }

  assert {
    condition     = output.id == run.managed.id && output.data_source_ids == run.managed.data_source_ids
    error_message = "A new name, schedule, filter and media must keep the knowledge base and its sources."
  }

  assert {
    condition     = length(output.alarm_arns) == 6 && length(aws_cloudwatch_log_delivery.this) == 2 && can(aws_cloudcontrolapi_resource.policy[0].id)
    error_message = "AWS must accept the alarms, both deliveries and the resource policy."
  }
}

run "managed_back_again" {
  state_key = "managed"

  variables {
    kms_key_arn  = run.setup_kms.arn
    data_sources = { documents = { s3 = { bucket_arn = run.setup_bucket.arn, kms_key_arn = run.setup_kms.arn } } }
  }

  assert {
    condition     = output.id == run.managed.id && output.data_source_ids["documents"] == run.managed.data_source_ids["documents"] && length(output.alarm_arns) == 0
    error_message = "Going back must keep the knowledge base and the first source."
  }
}

run "vector" {
  state_key = "vector"

  variables {
    name          = "vector"
    type          = "vector"
    kms_key_arn   = run.setup_kms.arn
    embedding     = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", dimensions = 256 }
    store         = { s3_vectors = { index_arn = run.setup_vectors.index_arns["documents"], kms_key_arn = run.setup_kms.arn } }
    image_storage = { bucket_arn = run.setup_bucket.arn, kms_key_arn = run.setup_kms.arn }
    logs          = { create = true }
    alarms        = { create = true }

    data_sources = {
      documents = { s3 = { bucket_arn = run.setup_bucket.arn, kms_key_arn = run.setup_kms.arn, prefixes = ["a/"] } }
      semantic  = { s3 = { bucket_arn = run.setup_bucket.arn, kms_key_arn = run.setup_kms.arn, prefixes = ["b/"] }, chunking = { semantic = { max_tokens = 300, buffer_size = 0, breakpoint_percentile = 95 } } }
      api       = { custom = {}, chunking = { fixed = {} }, keep_vectors = true }
    }
  }

  assert {
    condition     = can(regex("^[0-9A-Z]{10}$", output.id)) && length(output.data_source_ids) == 3 && keys(output.alarm_arns) == ["failed_documents"]
    error_message = "AWS must create a knowledge base on S3 Vectors with three sources."
  }
}

run "vector_no_change" {
  command   = plan
  state_key = "vector"

  variables {
    name          = "vector"
    type          = "vector"
    kms_key_arn   = run.setup_kms.arn
    embedding     = { model_arn = "arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0", dimensions = 256 }
    store         = { s3_vectors = { index_arn = run.setup_vectors.index_arns["documents"], kms_key_arn = run.setup_kms.arn } }
    image_storage = { bucket_arn = run.setup_bucket.arn, kms_key_arn = run.setup_kms.arn }
    logs          = { create = true }
    alarms        = { create = true }

    data_sources = {
      documents = { s3 = { bucket_arn = run.setup_bucket.arn, kms_key_arn = run.setup_kms.arn, prefixes = ["a/"] } }
      semantic  = { s3 = { bucket_arn = run.setup_bucket.arn, kms_key_arn = run.setup_kms.arn, prefixes = ["b/"] }, chunking = { semantic = { max_tokens = 300, buffer_size = 0, breakpoint_percentile = 95 } } }
      api       = { custom = {}, chunking = { fixed = {} }, keep_vectors = true }
    }
  }

  assert {
    condition     = output.id == run.vector.id && output.data_source_ids == run.vector.data_source_ids
    error_message = "A second plan must not replace the knowledge base or a source."
  }
}

run "access_lists_next_to_documents" {
  state_key = "access-lists"

  variables {
    name         = "access"
    kms_key_arn  = run.setup_kms.arn
    data_sources = { documents = { s3 = { bucket_arn = run.setup_bucket.arn, kms_key_arn = run.setup_kms.arn }, access_lists = true } }
  }

  assert {
    condition     = length(output.data_source_ids) == 1
    error_message = "AWS must take access lists that are only next to each document, without a list for the whole bucket."
  }
}
