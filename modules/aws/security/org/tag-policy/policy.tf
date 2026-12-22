resource "aws_organizations_policy" "this" {
  name        = local.rendered_name
  description = var.description
  type        = "TAG_POLICY"
  content     = local.policy_content
  tags        = local.tags

  lifecycle {
    precondition {
      condition     = length(local.policy_content) <= 10240
      error_message = "The rendered tag policy is ${length(local.policy_content)} characters. AWS allows at most 10240. Split the keys across more than one policy."
    }
  }
}
