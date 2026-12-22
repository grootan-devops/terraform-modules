resource "aws_appsync_datasource" "this" {
  for_each = var.data_sources

  api_id           = aws_appsync_graphql_api.this.id
  name             = each.key
  type             = each.value.type
  description      = each.value.description
  service_role_arn = lookup(local.data_source_role_arns, each.key, null)

  dynamic "lambda_config" {
    for_each = each.value.lambda == null ? [] : [each.value.lambda]

    content {
      function_arn = lambda_config.value.function_arn
    }
  }

  dynamic "dynamodb_config" {
    for_each = each.value.dynamodb == null ? [] : [each.value.dynamodb]

    content {
      table_name             = split("/", dynamodb_config.value.table_arn)[1]
      region                 = split(":", dynamodb_config.value.table_arn)[3]
      use_caller_credentials = dynamodb_config.value.use_caller_credentials
      versioned              = dynamodb_config.value.versioned

      dynamic "delta_sync_config" {
        for_each = dynamodb_config.value.delta_sync == null ? [] : [dynamodb_config.value.delta_sync]

        content {
          delta_sync_table_name = split("/", delta_sync_config.value.table_arn)[1]
          base_table_ttl        = delta_sync_config.value.base_table_ttl
          delta_sync_table_ttl  = delta_sync_config.value.delta_sync_table_ttl
        }
      }
    }
  }

  dynamic "opensearchservice_config" {
    for_each = each.value.opensearch == null ? [] : [each.value.opensearch]

    content {
      endpoint = opensearchservice_config.value.endpoint
      region   = split(":", opensearchservice_config.value.domain_arn)[3]
    }
  }

  dynamic "http_config" {
    for_each = each.value.http == null ? [] : [each.value.http]

    content {
      endpoint = http_config.value.endpoint

      dynamic "authorization_config" {
        for_each = http_config.value.iam_signing == null ? [] : [http_config.value.iam_signing]

        content {
          authorization_type = "AWS_IAM"

          aws_iam_config {
            signing_region       = authorization_config.value.signing_region
            signing_service_name = authorization_config.value.signing_service_name
          }
        }
      }
    }
  }

  dynamic "relational_database_config" {
    for_each = each.value.rds == null ? [] : [each.value.rds]

    content {
      source_type = "RDS_HTTP_ENDPOINT"

      http_endpoint_config {
        db_cluster_identifier = relational_database_config.value.cluster_arn
        aws_secret_store_arn  = relational_database_config.value.secret_arn
        database_name         = relational_database_config.value.database_name
        schema                = relational_database_config.value.schema
        region                = split(":", relational_database_config.value.cluster_arn)[3]
      }
    }
  }

  dynamic "event_bridge_config" {
    for_each = each.value.eventbridge == null ? [] : [each.value.eventbridge]

    content {
      event_bus_arn = event_bridge_config.value.event_bus_arn
    }
  }
}
