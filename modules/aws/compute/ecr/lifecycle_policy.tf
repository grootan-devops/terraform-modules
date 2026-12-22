resource "aws_ecr_lifecycle_policy" "this" {
  for_each = var.lifecycle_policy.create ? { policy = true } : {}

  repository = aws_ecr_repository.this.name
  policy     = local.lifecycle_policy_json

  lifecycle {
    precondition {
      condition     = length(local.lifecycle_policy_json) <= 30720
      error_message = "The lifecycle policy is ${length(local.lifecycle_policy_json)} characters; ECR accepts at most 30,720. Shorten rule descriptions or merge rules."
    }
  }
}
