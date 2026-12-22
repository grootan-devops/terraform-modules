# The map key is the grant name. Every argument is ForceNew: a changed grant is replaced.
resource "aws_kms_grant" "this" {
  for_each = var.grants

  name                  = each.key
  key_id                = each.value.replica == null ? aws_kms_key.this.key_id : aws_kms_replica_key.this[each.value.replica].key_id
  region                = each.value.replica == null ? null : var.replicas[each.value.replica].region
  grantee_principal     = each.value.grantee_principal
  operations            = each.value.operations
  retiring_principal    = each.value.retiring_principal
  retire_on_delete      = each.value.retire_on_delete
  grant_creation_tokens = each.value.grant_creation_tokens

  dynamic "constraints" {
    for_each = each.value.constraints == null ? [] : [each.value.constraints]

    content {
      encryption_context_equals = constraints.value.encryption_context_equals
      encryption_context_subset = constraints.value.encryption_context_subset
    }
  }
}
