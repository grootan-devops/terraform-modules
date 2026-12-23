resource "aws_bedrockagent_knowledge_base" "this" {
  for_each = var.knowledge_base.create ? { this = true } : {}

  name     = local.rendered_name
  role_arn = var.knowledge_base.role_arn

  knowledge_base_configuration {
    type = "VECTOR"

    vector_knowledge_base_configuration {
      embedding_model_arn = var.knowledge_base.embedding_model_arn
    }
  }

  storage_configuration {
    type = "OPENSEARCH_SERVERLESS"

    opensearch_serverless_configuration {
      collection_arn    = var.knowledge_base.vector_store.collection_arn
      vector_index_name = var.knowledge_base.vector_store.index_name

      field_mapping {
        vector_field   = var.knowledge_base.vector_store.vector_field
        text_field     = var.knowledge_base.vector_store.text_field
        metadata_field = var.knowledge_base.vector_store.metadata_field
      }
    }
  }

  tags = local.tags
}

resource "aws_bedrockagent_data_source" "this" {
  for_each = var.knowledge_base.create ? { this = true } : {}

  knowledge_base_id = local.knowledge_base.id
  name              = local.rendered_name

  data_source_configuration {
    type = "S3"

    s3_configuration {
      bucket_arn         = var.knowledge_base.s3.bucket_arn
      inclusion_prefixes = length(var.knowledge_base.s3.inclusion_prefixes) > 0 ? var.knowledge_base.s3.inclusion_prefixes : null
    }
  }

  vector_ingestion_configuration {
    chunking_configuration {
      chunking_strategy = "FIXED_SIZE"

      fixed_size_chunking_configuration {
        max_tokens         = var.knowledge_base.chunking.max_tokens
        overlap_percentage = var.knowledge_base.chunking.overlap_percentage
      }
    }
  }

  # Ingestion temporary data is encrypted with the caller's key.
  server_side_encryption_configuration {
    kms_key_arn = data.aws_kms_key.this.arn
  }
}
