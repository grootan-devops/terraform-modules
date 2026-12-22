resource "aws_ssoadmin_application" "this" {
  for_each = var.applications

  instance_arn             = local.instance_arn
  application_provider_arn = "arn:${data.aws_partition.current.partition}:sso::aws:applicationProvider/custom"
  name                     = coalesce(each.value.name, each.key)
  description              = each.value.description
  status                   = each.value.enabled ? "ENABLED" : "DISABLED"
  tags                     = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "portal_options" {
    for_each = each.value.url != null ? [each.value.url] : []

    content {
      visibility = "ENABLED"

      sign_in_options {
        origin          = "APPLICATION"
        application_url = portal_options.value
      }
    }
  }
}

resource "aws_ssoadmin_application_assignment_configuration" "this" {
  for_each = var.applications

  application_arn     = aws_ssoadmin_application.this[each.key].arn
  assignment_required = each.value.assignment_required
}

resource "aws_ssoadmin_application_assignment" "this" {
  for_each = local.application_assignments

  application_arn = aws_ssoadmin_application.this[each.value.application].arn
  principal_type  = each.value.type
  principal_id    = local.principal_ids[each.value.type][each.value.name]
}

resource "aws_ssoadmin_application_access_scope" "this" {
  for_each = local.application_access_scopes

  application_arn    = aws_ssoadmin_application.this[each.value.application].arn
  scope              = each.value.scope
  authorized_targets = length(each.value.targets) > 0 ? each.value.targets : null
}

resource "aws_ssoadmin_trusted_token_issuer" "this" {
  for_each = var.trusted_token_issuers

  instance_arn              = local.instance_arn
  name                      = each.key
  trusted_token_issuer_type = "OIDC_JWT"
  tags                      = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  trusted_token_issuer_configuration {
    oidc_jwt_configuration {
      issuer_url                    = each.value.issuer_url
      claim_attribute_path          = each.value.claim
      identity_store_attribute_path = each.value.identity_store_attribute
      jwks_retrieval_option         = "OPEN_ID_DISCOVERY"
    }
  }
}
