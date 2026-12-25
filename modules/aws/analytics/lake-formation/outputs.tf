output "location_arns" {
  description = "Label of each location to the ARN that is registered with Lake Formation."
  type        = map(string)
  value       = { for label, location in aws_lakeformation_resource.this : label => location.arn }
}

output "location_role_arn" {
  description = "ARN of the role with which Lake Formation uses the locations. A bucket policy or key policy that names single roles must allow it. Null without locations."
  type        = string
  value       = length(var.locations) > 0 ? local.location_role_arn : null
}

output "user_policy_json" {
  description = "IAM policy that every role with a grant needs, next to its rights on the Glue Data Catalog: it lets it ask Lake Formation for data. What it gets is decided by the grants. Attach it with inline_policies of security/iam/role."
  type        = string
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "AskLakeFormation"
      Effect   = "Allow"
      Action   = ["lakeformation:GetDataAccess"]
      Resource = ["*"]
    }]
  })
}
