locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Module default when lifecycle_policy.rules is null. The same in every environment.
  default_lifecycle_rules = {
    expire_untagged = {
      priority     = 1
      description  = "Expire untagged images 14 days after push."
      tag_status   = "untagged"
      tag_prefixes = []
      tag_patterns = []
      count_type   = "sinceImagePushed"
      count_number = 14
      action       = "expire"
    }
  }

  lifecycle_rules = var.lifecycle_policy.rules == null ? local.default_lifecycle_rules : var.lifecycle_policy.rules

  # Rule keys in ascending rulePriority. The ECR API returns rules in priority order, and the
  # provider re-plans forever when the configured order differs.
  lifecycle_rule_order = [for entry in sort([for key, rule in local.lifecycle_rules : format("%010d:%s", try(floor(rule.priority), 0), key)]) : split(":", entry)[1]]

  # countUnit applies to the since* count types only; storageClass is set for rules that select
  # archived images (sinceImageTransitioned) and omitted otherwise (standard is the API default).
  # Optional keys are omitted, never null.
  lifecycle_policy_json = jsonencode({
    rules = [for key in local.lifecycle_rule_order : merge(
      {
        rulePriority = local.lifecycle_rules[key].priority
        selection = merge(
          {
            tagStatus   = local.lifecycle_rules[key].tag_status
            countType   = local.lifecycle_rules[key].count_type
            countNumber = local.lifecycle_rules[key].count_number
          },
          length(local.lifecycle_rules[key].tag_prefixes) > 0 ? { tagPrefixList = local.lifecycle_rules[key].tag_prefixes } : {},
          length(local.lifecycle_rules[key].tag_patterns) > 0 ? { tagPatternList = local.lifecycle_rules[key].tag_patterns } : {},
          local.lifecycle_rules[key].count_type == "imageCountMoreThan" ? {} : { countUnit = "days" },
          local.lifecycle_rules[key].count_type == "sinceImageTransitioned" ? { storageClass = "archive" } : {},
        )
        action = local.lifecycle_rules[key].action == "archive" ? { type = "transition", targetStorageClass = "archive" } : { type = "expire" }
      },
      local.lifecycle_rules[key].description == null ? {} : { description = local.lifecycle_rules[key].description },
    )]
  })

  repository_policy_enabled = length(var.pull_principal_arns) + length(var.push_principal_arns) > 0

  # Authoritative repository policy: one Allow statement per non-empty principal list, no Resource
  # (the policy is attached to the repository), no Condition, no Deny.
  repository_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      length(var.pull_principal_arns) == 0 ? [] : [{
        Sid       = "PullPrincipals"
        Effect    = "Allow"
        Principal = { AWS = sort(var.pull_principal_arns) }
        Action    = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
      }],
      length(var.push_principal_arns) == 0 ? [] : [{
        Sid       = "PushPrincipals"
        Effect    = "Allow"
        Principal = { AWS = sort(var.push_principal_arns) }
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:CompleteLayerUpload",
          "ecr:InitiateLayerUpload",
          "ecr:PutImage",
          "ecr:UploadLayerPart",
        ]
      }],
    )
  })

  # Identity policies for the caller to attach to pull and push roles. ecr:GetAuthorizationToken
  # is account-wide and accepts no resource ARN, so it is the one statement on "*".
  pull_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "GetAuthorizationToken"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Sid      = "PullImages"
        Effect   = "Allow"
        Action   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
        Resource = aws_ecr_repository.this.arn
      },
    ]
  })

  push_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "GetAuthorizationToken"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Sid    = "PushImages"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:CompleteLayerUpload",
          "ecr:InitiateLayerUpload",
          "ecr:PutImage",
          "ecr:UploadLayerPart",
        ]
        Resource = aws_ecr_repository.this.arn
      },
    ]
  })
}
