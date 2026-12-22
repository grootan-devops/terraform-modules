resource "aws_verifiedpermissions_policy_template" "this" {
  for_each = var.policy_templates

  policy_store_id = aws_verifiedpermissions_policy_store.this.id
  description     = each.value.description
  statement       = each.value.statement
}

resource "aws_verifiedpermissions_policy" "static" {
  for_each = var.policies

  policy_store_id = aws_verifiedpermissions_policy_store.this.id

  definition {
    static {
      statement   = each.value.statement
      description = each.value.description
    }
  }

  depends_on = [aws_verifiedpermissions_schema.this]
}

resource "aws_verifiedpermissions_policy" "template_linked" {
  for_each = var.template_linked_policies

  policy_store_id = aws_verifiedpermissions_policy_store.this.id

  definition {
    template_linked {
      policy_template_id = aws_verifiedpermissions_policy_template.this[each.value.policy_template_key].policy_template_id

      dynamic "principal" {
        for_each = each.value.principal != null ? [each.value.principal] : []
        content {
          entity_type = principal.value.entity_type
          entity_id   = principal.value.entity_id
        }
      }

      dynamic "resource" {
        for_each = each.value.resource != null ? [each.value.resource] : []
        content {
          entity_type = resource.value.entity_type
          entity_id   = resource.value.entity_id
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = contains(keys(var.policy_templates), each.value.policy_template_key)
      error_message = "template_linked_policies[\"${each.key}\"].policy_template_key \"${each.value.policy_template_key}\" is not a key of policy_templates."
    }
  }

  depends_on = [aws_verifiedpermissions_schema.this]
}
