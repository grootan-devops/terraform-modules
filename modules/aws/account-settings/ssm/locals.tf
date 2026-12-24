locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  account_id    = data.aws_caller_identity.current.account_id
  partition     = data.aws_partition.current.partition
  region        = data.aws_region.current.region

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  key_in_use = var.encryption == "customer_key" && (var.session_manager != null || var.automation_logs.create)

  settings = {
    for id, value in {
      "/ssm/documents/console/public-sharing-permission" = var.public_document_sharing == null ? null : { block = "Disable", allow = "Enable" }[var.public_document_sharing]
      "/ssm/parameter-store/default-parameter-tier"      = var.parameter_store_default_tier
      "/ssm/parameter-store/high-throughput-enabled"     = var.parameter_store_higher_throughput == null ? null : tostring(var.parameter_store_higher_throughput)
      "/ssm/automation/enable-adaptive-concurrency"      = var.automation_adaptive_concurrency == null ? null : title(tostring(var.automation_adaptive_concurrency))
    } : id => value if value != null
  }

  create_host_role = var.default_host_management == null ? false : var.default_host_management.role == null
  host_role_arn    = local.create_host_role ? one(module.host_role[*].arn) : try(var.default_host_management.role.arn, null)

  session_output    = try(var.session_manager.output, null)
  session_log_group = one(module.session_log_group[*])

  node_statements = concat(
    [
      for arn in var.kms_key_arn[*] : {
        Sid      = "DecryptSessions"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = [arn]
      } if var.session_manager != null
    ],
    [
      for arn in module.session_log_group[*].arn : {
        Sid      = "WriteLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"]
        Resource = [arn, "${arn}:*"]
      }
    ],
    [
      for resource in ["*"] : {
        Sid      = "FindLogGroups"
        Effect   = "Allow"
        Action   = ["logs:DescribeLogGroups"]
        Resource = [resource]
      } if var.session_logs.create
    ],
    [
      for place in local.session_output[*] : {
        Sid      = "WriteOutput"
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = ["arn:${local.partition}:s3:::${place.bucket_name}/${place.prefix == null ? "" : place.prefix}*"]
      }
    ],
    [
      for place in local.session_output[*] : {
        Sid      = "CheckBucket"
        Effect   = "Allow"
        Action   = ["s3:GetEncryptionConfiguration"]
        Resource = ["arn:${local.partition}:s3:::${place.bucket_name}"]
      }
    ],
    [
      for arn in local.session_output[*].kms_key_arn : {
        Sid       = "KeyOfOutput"
        Effect    = "Allow"
        Action    = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource  = [arn]
        Condition = { StringLike = { "kms:ViaService" = ["s3.*.${data.aws_partition.current.dns_suffix}"] } }
      } if arn != null
    ],
  )

  node_policy_needed = var.session_manager != null && (var.kms_key_arn != null || var.session_logs.create || local.session_output != null)

  session_user_policies_json = {
    for label, tags in var.session_access : label => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [
          {
            Sid    = "StartOnNodes"
            Effect = "Allow"
            Action = ["ssm:StartSession"]
            Resource = [
              "arn:${local.partition}:ec2:${local.region}:${local.account_id}:instance/*",
              "arn:${local.partition}:ssm:${local.region}:${local.account_id}:managed-instance/*",
            ]
            Condition = {
              StringEquals = { for tag, value in tags : "ssm:resourceTag/${tag}" => [value] }
              BoolIfExists = { "ssm:SessionDocumentAccessCheck" = ["true"] }
            }
          },
          {
            Sid      = "UseSettings"
            Effect   = "Allow"
            Action   = ["ssm:GetDocument", "ssm:StartSession"]
            Resource = [aws_ssm_document.session_manager[0].arn]
          },
          {
            Sid       = "OwnSessions"
            Effect    = "Allow"
            Action    = ["ssm:ResumeSession", "ssm:TerminateSession", "ssmmessages:OpenDataChannel"]
            Resource  = ["arn:${local.partition}:ssm:${local.region}:${local.account_id}:session/*"]
            Condition = { StringEquals = { "ssm:resourceTag/aws:ssmmessages:session-id" = ["$${aws:userid}"] } }
          },
          {
            Sid      = "FindNodes"
            Effect   = "Allow"
            Action   = ["ec2:DescribeInstances", "ssm:DescribeInstanceProperties", "ssm:DescribeSessions", "ssm:GetConnectionStatus"]
            Resource = ["*"]
          },
        ],
        [
          for arn in var.kms_key_arn[*] : {
            Sid      = "EncryptSessions"
            Effect   = "Allow"
            Action   = ["kms:GenerateDataKey"]
            Resource = [arn]
          }
        ],
      )
    })
  }
}
