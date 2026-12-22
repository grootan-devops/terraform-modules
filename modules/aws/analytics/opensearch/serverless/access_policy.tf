resource "aws_opensearchserverless_access_policy" "data" {
  # Map sizes stay known when a role ARN is unknown at plan.
  for_each = length(var.reader_arns) + length(var.writer_arns) + length(var.admin_arns) > 0 ? { this = local.access_policy_name } : {}

  name        = each.value
  type        = "data"
  description = "Data access for collection ${local.rendered_name}."
  policy      = local.access_policy

  lifecycle {
    # L2: AWS requires principals in the current account.
    precondition {
      condition     = alltrue([for arn in local.principal_arns : split(":", arn)[4] == data.aws_caller_identity.current.account_id])
      error_message = "Principals outside account ${data.aws_caller_identity.current.account_id}: ${jsonencode([for arn in local.principal_arns : arn if split(":", arn)[4] != data.aws_caller_identity.current.account_id])}. Allowed: IAM roles in the caller's account."
    }
    # L3: AWS quota for a data access policy document.
    precondition {
      condition     = length(local.access_policy) <= 10240
      error_message = "The data access policy for ${local.rendered_name} is ${length(local.access_policy)} characters. Allowed: at most 10,240 (AOSS quota). Reduce reader_arns, writer_arns or admin_arns."
    }
  }
}
