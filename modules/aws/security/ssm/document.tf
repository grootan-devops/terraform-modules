resource "aws_ssm_document" "this" {
  for_each = var.documents

  name            = local.document_names[each.key]
  document_type   = each.value.document_type
  document_format = each.value.document_format
  content         = each.value.content
  target_type     = each.value.target_type
  tags            = merge(var.tags, local.governance_tags, { Name = local.document_names[each.key] })

  lifecycle {
    precondition {
      condition     = can(regex("^[A-Za-z0-9_.-]{3,128}$", local.document_names[each.key]))
      error_message = "The document name ${local.document_names[each.key]} is not allowed. Allowed: 3 to 128 characters of letters, digits, dots, hyphens and underscores. Shorten application, environment or the key."
    }
  }
}
