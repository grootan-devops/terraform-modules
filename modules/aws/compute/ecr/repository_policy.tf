resource "aws_ecr_repository_policy" "this" {
  for_each = local.repository_policy_enabled ? { policy = true } : {}

  repository = aws_ecr_repository.this.name
  policy     = local.repository_policy_json

  lifecycle {
    precondition {
      condition     = length(local.repository_policy_json) <= 10240
      error_message = "The repository policy is ${length(local.repository_policy_json)} characters; SetRepositoryPolicy accepts at most 10,240. Grant access to fewer principals, for example an account root ARN instead of many roles in that account."
    }
  }
}
