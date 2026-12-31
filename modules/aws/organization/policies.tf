resource "aws_organizations_policy" "this" {
  for_each = var.policies

  name        = each.key
  type        = each.value.type
  description = each.value.description
  content     = local.policy_documents[each.key]
  tags        = merge(local.tags, { Name = each.key })

  depends_on = [aws_organizations_organization.this, aws_organizations_aws_service_access.this]

  lifecycle {
    precondition {
      condition     = length(local.policy_documents[each.key]) <= lookup(local.policy_size_limits, each.value.type, 10000)
      error_message = "policies[\"${each.key}\"] has ${length(local.policy_documents[each.key])} characters. ${each.value.type} allows ${lookup(local.policy_size_limits, each.value.type, 10000)}. Split it into two policies."
    }

    precondition {
      condition     = var.create_organization || contains(local.existing_policy_types, each.value.type)
      error_message = "policies[\"${each.key}\"] needs the policy type ${each.value.type}, which is off in this organization. Switch it on first, or manage the organization here with create_organization = true."
    }
  }
}

resource "aws_organizations_policy_attachment" "this" {
  for_each = local.policy_attachments

  policy_id = aws_organizations_policy.this[each.value.policy].id
  target_id = (
    each.value.target == "root" ? local.root_id :
    startswith(each.value.target, "ou/") ? local.units[trimprefix(each.value.target, "ou/")].id :
    contains(keys(var.accounts), trimprefix(each.value.target, "account/")) ? aws_organizations_account.this[trimprefix(each.value.target, "account/")].id :
    trimprefix(each.value.target, "account/")
  )

  lifecycle {
    precondition {
      condition     = local.attachment_counts["${var.policies[each.value.policy].type}/${each.value.target}"] <= lookup(local.policy_attachment_limits, var.policies[each.value.policy].type, 10)
      error_message = "${each.value.target} has ${local.attachment_counts["${var.policies[each.value.policy].type}/${each.value.target}"]} policies of type ${var.policies[each.value.policy].type}. Allowed: at most ${lookup(local.policy_attachment_limits, var.policies[each.value.policy].type, 10)}. For SCPs and RCPs the policy of AWS that allows everything takes one more place. Merge some of them."
    }
  }
}
