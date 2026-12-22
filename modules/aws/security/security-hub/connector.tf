# name, connector_provider and kms_key_arn force a new connector, and a new connector repeats the
# OAuth authorization. Connectors need the aggregator in this Region.
resource "aws_securityhub_connector_v2" "this" {
  for_each = var.connectors

  name        = each.key
  description = each.value.description
  kms_key_arn = data.aws_kms_key.this.arn

  connector_provider {
    dynamic "jira_cloud" {
      for_each = each.value.connector_provider.jira_cloud == null ? [] : [each.value.connector_provider.jira_cloud]

      content {
        project_key = jira_cloud.value.project_key
      }
    }

    dynamic "service_now" {
      for_each = each.value.connector_provider.service_now == null ? [] : [each.value.connector_provider.service_now]

      content {
        instance_name = service_now.value.instance_name
        secret_arn    = service_now.value.secret_arn
      }
    }

    dynamic "azure" {
      for_each = each.value.connector_provider.azure == null ? [] : [each.value.connector_provider.azure]

      content {
        aws_config_connector_arn = azure.value.aws_config_connector_arn
        azure_regions            = azure.value.azure_regions

        scope_configuration {
          scope_type   = azure.value.scope_configuration.scope_type
          scope_values = length(azure.value.scope_configuration.scope_values) > 0 ? azure.value.scope_configuration.scope_values : null
        }
      }
    }
  }

  tags = merge(var.tags, each.value.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_securityhub_account_v2.this, aws_securityhub_aggregator_v2.this]
}
