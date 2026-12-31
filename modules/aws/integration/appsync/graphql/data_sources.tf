resource "aws_appsync_datasource" "this" {
  for_each = var.data_sources

  api_id           = aws_appsync_graphql_api.this.id
  name             = each.key
  type             = local.source_types[local.source_kinds[each.key]]
  description      = each.value.description
  service_role_arn = lookup(local.source_role_arns, each.key, null)

  dynamic "dynamodb_config" {
    for_each = each.value.dynamodb == null ? [] : [each.value.dynamodb.table_arn]

    content {
      table_name = split("/", dynamodb_config.value)[1]
      region     = split(":", dynamodb_config.value)[3]
    }
  }

  dynamic "lambda_config" {
    for_each = each.value.lambda == null ? [] : [each.value.lambda]

    content {
      function_arn = lambda_config.value.function_arn
    }
  }

  dynamic "relational_database_config" {
    for_each = each.value.aurora == null ? [] : [each.value.aurora]

    content {
      source_type = "RDS_HTTP_ENDPOINT"

      http_endpoint_config {
        db_cluster_identifier = relational_database_config.value.cluster_arn
        aws_secret_store_arn  = relational_database_config.value.secret_arn
        database_name         = relational_database_config.value.database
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
        for_each = http_config.value.sign == null ? [] : [http_config.value.sign]

        content {
          authorization_type = "AWS_IAM"

          aws_iam_config {
            signing_service_name = authorization_config.value.service
            signing_region       = authorization_config.value.region == null ? data.aws_region.current.region : authorization_config.value.region
          }
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = each.value.dynamodb == null || try(split(":", each.value.dynamodb.table_arn)[4] == data.aws_caller_identity.current.account_id, false)
      error_message = "data_sources[\"${each.key}\"].dynamodb.table_arn must be a table of this account, ${data.aws_caller_identity.current.account_id}. AppSync takes only a name and a Region."
    }

    create_before_destroy = true
    replace_triggered_by  = [aws_appsync_graphql_api.this.id]
  }
}
