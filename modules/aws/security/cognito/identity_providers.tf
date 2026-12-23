resource "aws_cognito_identity_provider" "saml" {
  for_each = { for label, provider in var.identity_providers : label => provider if provider.type == "saml" }

  user_pool_id      = aws_cognito_user_pool.this.id
  provider_name     = local.provider_names[each.key]
  provider_type     = "SAML"
  provider_details  = local.saml_details[each.key]
  attribute_mapping = local.attribute_mappings[each.key]
  idp_identifiers   = length(each.value.email_domains) == 0 ? null : each.value.email_domains

  lifecycle {
    ignore_changes = [
      provider_details["ActiveEncryptionCertificate"],
      provider_details["SLORedirectBindingURI"],
      provider_details["SSORedirectBindingURI"],
    ]
  }
}

resource "aws_cloudformation_stack" "identity_provider" {
  for_each = { for label, provider in var.identity_providers : label => provider if provider.type != "saml" }

  name = "${local.rendered_name}-cognito-provider-${each.key}"
  tags = merge(local.tags, { Name = "${local.rendered_name}-cognito-provider-${each.key}" })

  template_body = jsonencode({
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = "Identity provider ${each.key} of the user pool ${local.rendered_name}. Terraform manages this stack."

    Resources = {
      Provider = {
        Type = "AWS::Cognito::UserPoolIdentityProvider"
        Properties = {
          UserPoolId       = aws_cognito_user_pool.this.id
          ProviderName     = local.provider_names[each.key]
          ProviderType     = local.provider_types[each.value.type].type
          ProviderDetails  = local.secret_provider_details[each.key]
          AttributeMapping = local.attribute_mappings[each.key]
          IdpIdentifiers   = each.value.email_domains
        }
      }
    }
  })

  lifecycle {
    replace_triggered_by = [aws_cognito_user_pool.this.id]
  }
}
