resource "aws_cognito_resource_server" "this" {
  for_each = var.apis

  user_pool_id = aws_cognito_user_pool.this.id
  identifier   = coalesce(each.value.identifier, each.key)
  name         = each.key

  dynamic "scope" {
    for_each = each.value.scopes

    content {
      scope_name        = scope.key
      scope_description = scope.value
    }
  }
}

resource "aws_cognito_user_pool_client" "this" {
  for_each = { for label, client in local.clients : label => client if !client.secret }

  user_pool_id                                  = aws_cognito_user_pool.this.id
  name                                          = each.value.name
  generate_secret                               = false
  explicit_auth_flows                           = each.value.auth_flows
  supported_identity_providers                  = each.value.providers
  allowed_oauth_flows_user_pool_client          = each.value.oauth
  allowed_oauth_flows                           = each.value.oauth_flows
  allowed_oauth_scopes                          = each.value.scopes
  callback_urls                                 = each.value.callback_urls
  logout_urls                                   = each.value.logout_urls
  access_token_validity                         = each.value.access_token_minutes
  id_token_validity                             = each.value.id_token_minutes
  refresh_token_validity                        = each.value.refresh_token_days
  auth_session_validity                         = each.value.sign_in_minutes
  read_attributes                               = each.value.read_attributes
  write_attributes                              = each.value.write_attributes
  enable_token_revocation                       = true
  enable_propagate_additional_user_context_data = false
  prevent_user_existence_errors                 = "ENABLED"

  token_validity_units {
    access_token  = "minutes"
    id_token      = "minutes"
    refresh_token = "days"
  }

  refresh_token_rotation {
    feature                    = each.value.rotation ? "ENABLED" : "DISABLED"
    retry_grace_period_seconds = each.value.rotation ? each.value.rotation_grace_seconds : null
  }

  depends_on = [
    aws_cloudformation_stack.identity_provider,
    aws_cognito_identity_provider.saml,
    aws_cognito_resource_server.this,
  ]
}

resource "aws_cloudformation_stack" "client" {
  for_each = { for label, client in local.clients : label => client if client.secret }

  name = "${each.value.name}-cognito-client"
  tags = merge(local.tags, { Name = "${each.value.name}-cognito-client" })

  template_body = jsonencode({
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = "App client ${each.key} of the user pool ${local.rendered_name}. Terraform manages this stack."

    Resources = {
      Client = {
        Type = "AWS::Cognito::UserPoolClient"
        Properties = {
          for property, value in {
            UserPoolId                               = aws_cognito_user_pool.this.id
            ClientName                               = each.value.name
            GenerateSecret                           = true
            ExplicitAuthFlows                        = each.value.auth_flows
            SupportedIdentityProviders               = each.value.providers
            AllowedOAuthFlowsUserPoolClient          = each.value.oauth
            AllowedOAuthFlows                        = each.value.oauth_flows
            AllowedOAuthScopes                       = each.value.scopes
            CallbackURLs                             = each.value.callback_urls
            LogoutURLs                               = each.value.logout_urls
            AccessTokenValidity                      = each.value.access_token_minutes
            IdTokenValidity                          = each.value.id_token_minutes
            RefreshTokenValidity                     = each.value.refresh_token_days
            AuthSessionValidity                      = each.value.sign_in_minutes
            ReadAttributes                           = each.value.read_attributes
            WriteAttributes                          = each.value.write_attributes
            EnableTokenRevocation                    = true
            EnablePropagateAdditionalUserContextData = each.value.accept_ip_address_of_the_app
            PreventUserExistenceErrors               = "ENABLED"
            TokenValidityUnits                       = { AccessToken = "minutes", IdToken = "minutes", RefreshToken = "days" }
            RefreshTokenRotation = {
              for field, setting in {
                Feature                 = each.value.rotation ? "ENABLED" : "DISABLED"
                RetryGracePeriodSeconds = each.value.rotation ? each.value.rotation_grace_seconds : null
              } : field => setting if setting != null
            }
          } : property => value if value != null
        }
      }
    }

    Outputs = {
      Id = { Value = { Ref = "Client" } }
    }
  })

  lifecycle {
    replace_triggered_by = [aws_cognito_user_pool.this.id]
  }

  depends_on = [
    aws_cloudformation_stack.identity_provider,
    aws_cognito_identity_provider.saml,
    aws_cognito_resource_server.this,
  ]
}

resource "terraform_data" "secret_client_id" {
  for_each = aws_cloudformation_stack.client

  input = each.value.outputs["Id"]

  lifecycle {
    ignore_changes       = [input]
    replace_triggered_by = [aws_cloudformation_stack.client[each.key].id]
  }
}

resource "aws_cognito_managed_user_pool_client" "this" {
  for_each = var.aws_service_clients

  user_pool_id                 = aws_cognito_user_pool.this.id
  name_prefix                  = each.value.name_prefix
  supported_identity_providers = concat(each.value.cognito_users ? ["COGNITO"] : [], [for label in each.value.identity_providers : local.provider_names[label]])
  access_token_validity        = each.value.access_token_minutes
  id_token_validity            = each.value.id_token_minutes
  refresh_token_validity       = each.value.refresh_token_days

  token_validity_units {
    access_token  = "minutes"
    id_token      = "minutes"
    refresh_token = "days"
  }

  depends_on = [
    aws_cloudformation_stack.identity_provider,
    aws_cognito_identity_provider.saml,
  ]
}
