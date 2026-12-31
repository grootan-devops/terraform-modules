resource "aws_opensearchserverless_security_policy" "network" {
  name        = local.collection_name
  type        = "network"
  description = "Networks that reach ${local.rendered_name}."
  policy      = jsonencode(local.network_rules)

  lifecycle {
    ignore_changes = [name]
  }
}

resource "aws_opensearchserverless_access_policy" "data" {
  count = local.has_access ? 1 : 0

  name        = local.collection_name
  type        = "data"
  description = "Rights on the data of ${local.rendered_name}."
  policy      = jsonencode(local.access_rules)

  lifecycle {
    ignore_changes = [name]

    precondition {
      condition     = alltrue([for arn in local.role_arns : split(":", arn)[4] == local.account_id])
      error_message = "OpenSearch Serverless takes only roles of its own account, ${local.account_id}. Let the others assume a role here. Wrong: ${join(", ", [for arn in local.role_arns : arn if split(":", arn)[4] != local.account_id])}."
    }
  }
}
