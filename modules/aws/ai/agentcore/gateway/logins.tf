resource "aws_bedrockagentcore_api_key_credential_provider" "this" {
  for_each = var.api_keys

  name                  = "${local.gateway_name}-${each.key}"
  api_key_secret_source = "EXTERNAL"

  api_key_secret_config {
    secret_id = each.value.secret_arn
    json_key  = each.value.json_key
  }

  tags = merge(local.tags, { Name = "${local.gateway_name}-${each.key}" })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_bedrockagentcore_oauth2_credential_provider" "this" {
  for_each = var.oauth_clients

  name                       = "${local.gateway_name}-${each.key}"
  credential_provider_vendor = "CustomOauth2"

  oauth2_provider_config {
    custom_oauth2_provider_config {
      client_id                    = each.value.client_id
      client_secret_source         = "EXTERNAL"
      client_authentication_method = each.value.client_authentication

      client_secret_config {
        secret_id = each.value.secret_arn
        json_key  = each.value.json_key
      }

      oauth_discovery {
        discovery_url = each.value.discovery_url

        dynamic "authorization_server_metadata" {
          for_each = each.value.endpoints == null ? [] : [each.value.endpoints]

          content {
            issuer                 = authorization_server_metadata.value.issuer
            authorization_endpoint = authorization_server_metadata.value.authorization
            token_endpoint         = authorization_server_metadata.value.token
          }
        }
      }

      dynamic "on_behalf_of_token_exchange_config" {
        for_each = each.value.token_exchange == null ? [] : [each.value.token_exchange]

        content {
          grant_type = on_behalf_of_token_exchange_config.value.grant

          dynamic "token_exchange_grant_type_config" {
            for_each = on_behalf_of_token_exchange_config.value.grant == "TOKEN_EXCHANGE" ? [on_behalf_of_token_exchange_config.value] : []

            content {
              actor_token_content = token_exchange_grant_type_config.value.actor_token
              actor_token_scopes  = length(token_exchange_grant_type_config.value.actor_scopes) > 0 ? token_exchange_grant_type_config.value.actor_scopes : null
            }
          }
        }
      }
    }
  }

  tags = merge(local.tags, { Name = "${local.gateway_name}-${each.key}" })

  lifecycle {
    create_before_destroy = true
  }
}
