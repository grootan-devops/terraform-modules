resource "aws_bedrockagent_knowledge_base" "this" {
  name        = local.rendered_name
  description = var.description
  role_arn    = local.role_arn
  tags        = local.tags

  knowledge_base_configuration {
    type = upper(var.type)

    dynamic "managed_knowledge_base_configuration" {
      for_each = local.managed ? [var.embedding] : []

      content {
        embedding_model_type = var.embedding == null ? "MANAGED" : "CUSTOM"
        embedding_model_arn  = try(var.embedding.model_arn, null)

        dynamic "embedding_model_configuration" {
          for_each = var.embedding == null ? [] : [var.embedding]

          content {
            bedrock_embedding_model_configuration {
              dimensions          = 1024
              embedding_data_type = "FLOAT32"
            }
          }
        }

        dynamic "server_side_encryption_configuration" {
          for_each = var.encryption == "customer_key" ? [var.kms_key_arn] : []

          content {
            kms_key_arn = server_side_encryption_configuration.value
          }
        }
      }
    }

    dynamic "vector_knowledge_base_configuration" {
      for_each = local.managed ? [] : [var.embedding]

      content {
        embedding_model_arn = var.embedding.model_arn

        dynamic "embedding_model_configuration" {
          for_each = var.embedding.dimensions == null ? [] : [var.embedding]

          content {
            bedrock_embedding_model_configuration {
              dimensions          = embedding_model_configuration.value.dimensions
              embedding_data_type = embedding_model_configuration.value.binary ? "BINARY" : "FLOAT32"
            }
          }
        }

        dynamic "supplemental_data_storage_configuration" {
          for_each = var.image_storage == null ? [] : [var.image_storage]

          content {
            storage_location {
              type = "S3"

              s3_location {
                uri = "s3://${element(split(":::", supplemental_data_storage_configuration.value.bucket_arn), 1)}"
              }
            }
          }
        }
      }
    }
  }

  dynamic "storage_configuration" {
    for_each = var.store == null ? [] : [for name, store in var.store : name if store != null]

    content {
      type = {
        s3_vectors            = "S3_VECTORS"
        opensearch_serverless = "OPENSEARCH_SERVERLESS"
        opensearch            = "OPENSEARCH_MANAGED_CLUSTER"
        aurora                = "RDS"
        neptune_analytics     = "NEPTUNE_ANALYTICS"
        mongodb_atlas         = "MONGO_DB_ATLAS"
        pinecone              = "PINECONE"
        redis                 = "REDIS_ENTERPRISE_CLOUD"
      }[storage_configuration.value]

      dynamic "s3_vectors_configuration" {
        for_each = var.store.s3_vectors == null ? [] : [var.store.s3_vectors]

        content {
          index_arn = s3_vectors_configuration.value.index_arn
        }
      }

      dynamic "opensearch_serverless_configuration" {
        for_each = var.store.opensearch_serverless == null ? [] : [var.store.opensearch_serverless]

        content {
          collection_arn    = opensearch_serverless_configuration.value.collection_arn
          vector_index_name = opensearch_serverless_configuration.value.index_name

          field_mapping {
            vector_field   = opensearch_serverless_configuration.value.fields.vector
            text_field     = opensearch_serverless_configuration.value.fields.text
            metadata_field = opensearch_serverless_configuration.value.fields.metadata
          }
        }
      }

      dynamic "opensearch_managed_cluster_configuration" {
        for_each = var.store.opensearch == null ? [] : [var.store.opensearch]

        content {
          domain_arn        = opensearch_managed_cluster_configuration.value.domain_arn
          domain_endpoint   = "https://${trimprefix(opensearch_managed_cluster_configuration.value.endpoint, "https://")}"
          vector_index_name = opensearch_managed_cluster_configuration.value.index_name

          field_mapping {
            vector_field   = opensearch_managed_cluster_configuration.value.fields.vector
            text_field     = opensearch_managed_cluster_configuration.value.fields.text
            metadata_field = opensearch_managed_cluster_configuration.value.fields.metadata
          }
        }
      }

      dynamic "rds_configuration" {
        for_each = var.store.aurora == null ? [] : [var.store.aurora]

        content {
          resource_arn           = rds_configuration.value.cluster_arn
          credentials_secret_arn = rds_configuration.value.secret_arn
          database_name          = rds_configuration.value.database_name
          table_name             = rds_configuration.value.table_name

          field_mapping {
            primary_key_field     = rds_configuration.value.columns.id
            vector_field          = rds_configuration.value.columns.vector
            text_field            = rds_configuration.value.columns.text
            metadata_field        = rds_configuration.value.columns.metadata
            custom_metadata_field = rds_configuration.value.columns.custom_metadata
          }
        }
      }

      dynamic "neptune_analytics_configuration" {
        for_each = var.store.neptune_analytics == null ? [] : [var.store.neptune_analytics]

        content {
          graph_arn = neptune_analytics_configuration.value.graph_arn

          field_mapping {
            text_field     = neptune_analytics_configuration.value.fields.text
            metadata_field = neptune_analytics_configuration.value.fields.metadata
          }
        }
      }

      dynamic "mongo_db_atlas_configuration" {
        for_each = var.store.mongodb_atlas == null ? [] : [var.store.mongodb_atlas]

        content {
          endpoint               = mongo_db_atlas_configuration.value.endpoint
          endpoint_service_name  = mongo_db_atlas_configuration.value.endpoint_service_name
          credentials_secret_arn = mongo_db_atlas_configuration.value.secret_arn
          database_name          = mongo_db_atlas_configuration.value.database_name
          collection_name        = mongo_db_atlas_configuration.value.collection_name
          vector_index_name      = mongo_db_atlas_configuration.value.index_name
          text_index_name        = mongo_db_atlas_configuration.value.text_index_name

          field_mapping {
            vector_field   = mongo_db_atlas_configuration.value.fields.vector
            text_field     = mongo_db_atlas_configuration.value.fields.text
            metadata_field = mongo_db_atlas_configuration.value.fields.metadata
          }
        }
      }

      dynamic "pinecone_configuration" {
        for_each = var.store.pinecone == null ? [] : [var.store.pinecone]

        content {
          connection_string      = pinecone_configuration.value.endpoint
          credentials_secret_arn = pinecone_configuration.value.secret_arn
          namespace              = pinecone_configuration.value.namespace

          field_mapping {
            text_field     = pinecone_configuration.value.fields.text
            metadata_field = pinecone_configuration.value.fields.metadata
          }
        }
      }

      dynamic "redis_enterprise_cloud_configuration" {
        for_each = var.store.redis == null ? [] : [var.store.redis]

        content {
          endpoint               = redis_enterprise_cloud_configuration.value.endpoint
          credentials_secret_arn = redis_enterprise_cloud_configuration.value.secret_arn
          vector_index_name      = redis_enterprise_cloud_configuration.value.index_name

          field_mapping {
            vector_field   = redis_enterprise_cloud_configuration.value.fields.vector
            text_field     = redis_enterprise_cloud_configuration.value.fields.text
            metadata_field = redis_enterprise_cloud_configuration.value.fields.metadata
          }
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = split(":", local.role_arn)[4] == local.account_id
      error_message = "role.arn must be a role of this account, ${local.account_id}. Got ${local.role_arn}."
    }

    precondition {
      condition     = alltrue([for arn in local.store_arns : split(":", arn)[3] == local.region])
      error_message = "store must be in the Region of the knowledge base, ${local.region}. Got ${jsonencode(local.store_arns)}."
    }

    precondition {
      condition     = try(var.store.aurora, null) == null ? true : split(":", var.store.aurora.cluster_arn)[4] == local.account_id
      error_message = "store.aurora.cluster_arn must be a cluster of this account, ${local.account_id}: AWS does not take one of another account."
    }

    precondition {
      condition     = local.partition != "aws-us-gov" || !local.managed || var.embedding != null
      error_message = "type = \"managed\" needs embedding in GovCloud: AWS has no model of its own there."
    }

    precondition {
      condition     = local.partition != "aws-us-gov" || length(local.connectors) + length([for source in values(var.data_sources) : true if source.access_lists]) == 0
      error_message = "data_sources[*].connector and access_lists do not exist in GovCloud. Use s3 or custom."
    }
  }

  depends_on = [module.role, data.aws_kms_key.this]
}
