resource "aws_organizations_policy" "this" {
  name        = local.rendered_name
  description = var.description
  type        = "BACKUP_POLICY"
  content     = local.policy_content
  tags        = local.tags

  lifecycle {
    precondition {
      condition     = length(local.policy_content) <= 10000
      error_message = "The rendered backup policy is ${length(local.policy_content)} characters. AWS allows at most 10000 (verify against the quota page). Split the plans across more than one policy."
    }
  }
}
