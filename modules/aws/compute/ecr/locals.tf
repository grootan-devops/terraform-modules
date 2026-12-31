locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  repositories = {
    for key, value in var.repositories : key => {
      name                         = coalesce(value.repository_name, "${local.rendered_name}/${key}")
      kms_key_arn                  = var.encryption == "customer_key" ? coalesce(value.kms_key_arn, var.kms_key_arn) : null
      tags                         = value.tags
      immutable_tags               = value.immutable_tags != null ? value.immutable_tags : var.defaults.immutable_tags
      changeable_tags              = value.changeable_tags != null ? value.changeable_tags : var.defaults.changeable_tags
      delete_untagged_after_days   = value.delete_untagged_after_days != null ? value.delete_untagged_after_days : var.defaults.delete_untagged_after_days
      keep_last                    = value.keep_last != null ? value.keep_last : var.defaults.keep_last
      archive_unused_after_days    = value.archive_unused_after_days != null ? value.archive_unused_after_days : var.defaults.archive_unused_after_days
      delete_archived_after_days   = value.delete_archived_after_days != null ? value.delete_archived_after_days : var.defaults.delete_archived_after_days
      lifecycle_policy_json        = value.lifecycle_policy_json != null ? value.lifecycle_policy_json : var.defaults.lifecycle_policy_json
      pull_from                    = value.pull_from != null ? value.pull_from : var.defaults.pull_from
      push_from                    = value.push_from != null ? value.push_from : var.defaults.push_from
      pull_from_organization_ids   = value.pull_from_organization_ids != null ? value.pull_from_organization_ids : var.defaults.pull_from_organization_ids
      pull_from_lambda_in_accounts = value.pull_from_lambda_in_accounts != null ? value.pull_from_lambda_in_accounts : var.defaults.pull_from_lambda_in_accounts
      force_delete                 = value.force_delete != null ? value.force_delete : var.defaults.force_delete
    }
  }

  public_repositories = {
    for key, value in var.public_repositories : key => {
      name              = coalesce(value.repository_name, "${var.application}-${var.name}-${key}")
      tags              = value.tags
      description       = value.description != null ? value.description : var.public_defaults.description
      about             = value.about != null ? value.about : var.public_defaults.about
      usage             = value.usage != null ? value.usage : var.public_defaults.usage
      architectures     = value.architectures != null ? value.architectures : var.public_defaults.architectures
      operating_systems = value.operating_systems != null ? value.operating_systems : var.public_defaults.operating_systems
      logo_base64       = value.logo_base64 != null ? value.logo_base64 : var.public_defaults.logo_base64
      push_from         = value.push_from != null ? value.push_from : var.public_defaults.push_from
      force_delete      = value.force_delete != null ? value.force_delete : var.public_defaults.force_delete
    }
  }

  lifecycle_rules = {
    for key, repository in local.repositories : key => [
      for rule in [
        {
          days        = repository.delete_untagged_after_days
          description = "Delete images without a tag"
          selection   = { tagStatus = "untagged", countType = "sinceImagePushed", countUnit = "days", countNumber = repository.delete_untagged_after_days }
          action      = { type = "expire" }
        },
        {
          days        = repository.keep_last
          description = "Keep the newest images with a tag"
          selection   = { tagStatus = "tagged", tagPatternList = ["*"], countType = "imageCountMoreThan", countNumber = repository.keep_last }
          action      = { type = "expire" }
        },
        {
          days        = repository.archive_unused_after_days
          description = "Archive images that nobody pulls"
          selection   = { tagStatus = "any", countType = "sinceImagePulled", countUnit = "days", countNumber = repository.archive_unused_after_days }
          action      = { type = "transition", targetStorageClass = "archive" }
        },
        {
          days        = repository.delete_archived_after_days
          description = "Delete archived images"
          selection   = { tagStatus = "any", storageClass = "archive", countType = "sinceImageTransitioned", countUnit = "days", countNumber = repository.delete_archived_after_days }
          action      = { type = "expire" }
        },
      ] : rule if rule.days != null
    ]
  }

  lifecycle_policies = {
    for key, repository in local.repositories : key => repository.lifecycle_policy_json != null ? repository.lifecycle_policy_json : jsonencode({
      rules = [for index, rule in local.lifecycle_rules[key] : {
        rulePriority = index + 1
        description  = rule.description
        selection    = rule.selection
        action       = rule.action
      }]
    }) if repository.lifecycle_policy_json != null || length(local.lifecycle_rules[key]) > 0
  }

  pull_actions = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
  push_actions = ["ecr:BatchCheckLayerAvailability", "ecr:CompleteLayerUpload", "ecr:InitiateLayerUpload", "ecr:PutImage", "ecr:UploadLayerPart"]

  repository_statements = {
    for key, repository in local.repositories : key => concat(
      [for principals in [repository.pull_from] : {
        Sid       = "Pull"
        Effect    = "Allow"
        Principal = { AWS = [for principal in principals : startswith(principal, "arn:") ? principal : "arn:${data.aws_partition.current.partition}:iam::${principal}:root"] }
        Action    = local.pull_actions
      } if length(principals) > 0],
      [for principals in [repository.push_from] : {
        Sid       = "Push"
        Effect    = "Allow"
        Principal = { AWS = [for principal in principals : startswith(principal, "arn:") ? principal : "arn:${data.aws_partition.current.partition}:iam::${principal}:root"] }
        Action    = concat(local.push_actions, local.pull_actions)
      } if length(principals) > 0],
      [for ids in [sort(repository.pull_from_organization_ids)] : {
        Sid       = "PullFromOrganizations"
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action    = local.pull_actions
        Condition = { StringEquals = { "aws:PrincipalOrgID" = ids } }
      } if length(ids) > 0],
      [for accounts in [repository.pull_from_lambda_in_accounts] : {
        Sid       = "PullByLambda"
        Effect    = "Allow"
        Principal = { Service = "lambda.amazonaws.com" }
        Action    = local.pull_actions
        Condition = { ArnLike = { "aws:SourceArn" = [for account in accounts : "arn:${data.aws_partition.current.partition}:lambda:*:${account}:function:*"] } }
      } if length(accounts) > 0],
    )
  }

  upstreams = {
    docker-hub = "registry-1.docker.io"
    ecr-public = "public.ecr.aws"
    github     = "ghcr.io"
    gitlab     = "registry.gitlab.com"
    kubernetes = "registry.k8s.io"
    quay       = "quay.io"
    chainguard = "cgr.dev"
  }

  access_policy_json = {
    for access, actions in { pull = local.pull_actions, push = concat(local.push_actions, local.pull_actions) } : access => {
      for key, repository in aws_ecr_repository.this : key => jsonencode({
        Version = "2012-10-17"
        Statement = [
          { Sid = "LogIn", Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = "*" },
          { Sid = access == "pull" ? "PullImages" : "PushImages", Effect = "Allow", Action = actions, Resource = repository.arn },
        ]
      })
    }
  }

  repository_names = [for repository in values(local.repositories) : repository.name]

  alert_patterns = {
    image_pushed = {
      "detail-type" = ["ECR Image Action"]
      detail        = { "action-type" = ["PUSH"], result = ["SUCCESS"], "repository-name" = local.repository_names }
    }
    image_deleted = {
      "detail-type" = ["ECR Image Action"]
      detail        = { "action-type" = ["DELETE"], result = ["SUCCESS"], "repository-name" = local.repository_names }
    }
    scan_finished = {
      "detail-type" = ["ECR Image Scan"]
      detail        = { "repository-name" = local.repository_names }
    }
    critical_findings = {
      "detail-type" = ["ECR Image Scan"]
      detail        = { "repository-name" = local.repository_names, "finding-severity-counts" = { CRITICAL = [{ numeric = [">", 0] }] } }
    }
  }
}
