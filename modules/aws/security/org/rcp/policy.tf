resource "aws_organizations_policy" "this" {
  name        = local.rendered_name
  description = var.description
  type        = "RESOURCE_CONTROL_POLICY"
  content     = local.policy_content
  tags        = local.tags

  lifecycle {
    precondition {
      condition     = length(local.policy_content) <= 5120
      error_message = "The rendered RCP is ${length(local.policy_content)} characters. AWS allows at most 5120. Split the statements across more than one policy or shorten them."
    }
  }
}
