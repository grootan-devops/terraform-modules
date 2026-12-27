resource "aws_verifiedpermissions_identity_source" "this" {
  count = var.identity_source != null ? 1 : 0

  policy_store_id       = local.store_id
  principal_entity_type = var.identity_source.user_type

  configuration {
    dynamic "cognito_user_pool_configuration" {
      for_each = var.identity_source.cognito == null ? [] : [var.identity_source.cognito]

      content {
        user_pool_arn = cognito_user_pool_configuration.value.user_pool_arn
        client_ids    = sort(cognito_user_pool_configuration.value.client_ids)

        dynamic "group_configuration" {
          for_each = cognito_user_pool_configuration.value.group_type == null ? [] : [cognito_user_pool_configuration.value.group_type]

          content {
            group_entity_type = group_configuration.value
          }
        }
      }
    }

    dynamic "open_id_connect_configuration" {
      for_each = var.identity_source.oidc == null ? [] : [var.identity_source.oidc]

      content {
        issuer           = open_id_connect_configuration.value.issuer
        entity_id_prefix = open_id_connect_configuration.value.user_prefix

        token_selection {
          dynamic "access_token_only" {
            for_each = open_id_connect_configuration.value.token == "access" ? [open_id_connect_configuration.value] : []

            content {
              audiences          = sort(access_token_only.value.audiences)
              principal_id_claim = access_token_only.value.user_claim
            }
          }

          dynamic "identity_token_only" {
            for_each = open_id_connect_configuration.value.token == "identity" ? [open_id_connect_configuration.value] : []

            content {
              client_ids         = sort(identity_token_only.value.audiences)
              principal_id_claim = identity_token_only.value.user_claim
            }
          }
        }

        dynamic "group_configuration" {
          for_each = open_id_connect_configuration.value.group_claim == null ? [] : [open_id_connect_configuration.value]

          content {
            group_claim       = group_configuration.value.group_claim
            group_entity_type = group_configuration.value.group_type
          }
        }
      }
    }
  }

  depends_on = [aws_verifiedpermissions_schema.this]

  lifecycle {
    precondition {
      condition     = var.identity_source.cognito == null ? true : split(":", var.identity_source.cognito.user_pool_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "identity_source.cognito.user_pool_arn must be a user pool of this account. For another account use oidc with the issuer of the pool."
    }
  }
}
