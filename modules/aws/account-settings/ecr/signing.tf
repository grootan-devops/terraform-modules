resource "aws_signer_signing_profile" "this" {
  for_each = local.own_signing

  name_prefix = "${substr(replace(local.rendered_name, "-", "_"), 0, 36 - length(each.key))}_${replace(each.key, "-", "_")}_"
  platform_id = "Notation-OCI-SHA384-ECDSA"
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  signature_validity_period {
    type  = "MONTHS"
    value = each.value.valid_months
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_signer_signing_profile_permission" "this" {
  for_each = merge([for label, rule in local.own_signing : { for account in rule.other_accounts : "${label}/${account}" => { label = label, account = account } }]...)

  profile_name = aws_signer_signing_profile.this[each.value.label].name
  statement_id = "Sign${each.value.account}"
  action       = "signer:SignPayload"
  principal    = each.value.account
}

resource "aws_cloudcontrolapi_resource" "signing" {
  count = length(var.signing) > 0 ? 1 : 0

  type_name = "AWS::ECR::SigningConfiguration"

  desired_state = jsonencode({
    Rules = [for label, rule in var.signing : merge(
      { SigningProfileArn = local.signing_profile_arns[label] },
      { for name, filters in { RepositoryFilters = [for filter in sort(rule.repositories) : { Filter = filter, FilterType = "WILDCARD_MATCH" }] } : name => filters if length(filters) > 0 },
    )]
  })

  lifecycle {
    precondition {
      condition     = alltrue([for rule in values(var.signing) : rule.profile == null ? true : split(":", rule.profile.arn)[3] == data.aws_region.current.region])
      error_message = "signing[*].profile.arn must be in the Region of the registry, ${data.aws_region.current.region}. AWS does not sign with a profile of another Region."
    }
  }
}
