resource "aws_verifiedpermissions_policy" "this" {
  for_each = var.policies

  policy_store_id = local.store_id

  definition {
    static {
      statement   = each.value.statement
      description = each.value.description
    }
  }

  depends_on = [aws_verifiedpermissions_schema.this]
}

resource "aws_verifiedpermissions_policy_template" "this" {
  for_each = var.policy_templates

  policy_store_id = local.store_id
  statement       = each.value.statement
  description     = each.value.description

  depends_on = [aws_verifiedpermissions_schema.this]
}

resource "aws_verifiedpermissions_policy" "grant" {
  for_each = local.grants

  policy_store_id = local.store_id

  definition {
    template_linked {
      policy_template_id = aws_verifiedpermissions_policy_template.this[each.value.template].policy_template_id

      dynamic "principal" {
        for_each = each.value.principal == null ? [] : [each.value.principal]

        content {
          entity_type = principal.value.type
          entity_id   = principal.value.id
        }
      }

      dynamic "resource" {
        for_each = each.value.resource == null ? [] : [each.value.resource]

        content {
          entity_type = resource.value.type
          entity_id   = resource.value.id
        }
      }
    }
  }
}
