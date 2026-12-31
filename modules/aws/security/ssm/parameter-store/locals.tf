locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  path          = "/${var.application}/${var.environment}/${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  webhook_path = "/d9d01087-4a3f-49e0-b0b4-d568d7826553/ssm/integrations/webhook"

  placeholders = {
    text                  = "placeholder: store the real value by hand"
    "aws:ssm:integration" = jsonencode({ description = "Placeholder: store the real webhook by hand", url = "https://example.com" })
  }

  provider_data_types = ["text", "aws:ec2:image"]

  names = merge(
    { for key in keys(var.parameters) : key => "${local.path}/${key}" },
    { for key, secret in var.secrets : key => secret.data_type == "aws:ssm:integration" ? "${local.webhook_path}/${local.rendered_name}-${key}" : "${local.path}/${key}" },
  )

  parameters = {
    for key, parameter in var.parameters : key => {
      type  = parameter.values == null ? "String" : "StringList"
      value = parameter.values == null ? parameter.value : join(",", parameter.values)

      policies = parameter.policies == null ? [] : concat(
        parameter.policies.expires_at == null ? [] : [
          { Type = "Expiration", Version = "1.0", Attributes = { Timestamp = parameter.policies.expires_at } }
        ],
        [
          for time in parameter.policies.notify_before_expiry :
          { Type = "ExpirationNotification", Version = "1.0", Attributes = { Before = split(" ", time)[0], Unit = title(split(" ", time)[1]) } }
        ],
        [
          for time in parameter.policies.notify_when_unchanged_for :
          { Type = "NoChangeNotification", Version = "1.0", Attributes = { After = split(" ", time)[0], Unit = title(split(" ", time)[1]) } }
        ],
      )
    }
  }

  cloud_control_keys = toset([
    for key, parameter in var.parameters : key
    if length(local.parameters[key].policies) > 0 || !contains(local.provider_data_types, parameter.data_type)
  ])

  arn_prefix = "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:parameter"

  arns = merge(
    { for key, parameter in aws_ssm_parameter.this : key => parameter.arn },
    { for key, parameter in aws_cloudcontrolapi_resource.this : key => "${local.arn_prefix}${parameter.id}" },
    { for key, parameter in aws_ssm_parameter.secret : key => parameter.arn },
  )

  secret_arns = [for key in sort(keys(var.secrets)) : "${local.arn_prefix}${local.names[key]}"]

  reader_policy = {
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid      = "ReadParameters"
        Effect   = "Allow"
        Action   = ["ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"]
        Resource = ["${local.arn_prefix}${local.path}", "${local.arn_prefix}${local.path}/*"]
      }],
      [
        for arn in var.kms_key_arn[*] : {
          Sid       = "KeyToRead"
          Effect    = "Allow"
          Action    = ["kms:Decrypt"]
          Resource  = [arn]
          Condition = { StringLike = { "kms:EncryptionContext:PARAMETER_ARN" = ["${local.arn_prefix}${local.path}/*"] } }
        } if length(var.secrets) > 0
      ],
    )
  }

  secret_writer_policy = {
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid      = "StoreSecrets"
        Effect   = "Allow"
        Action   = ["ssm:PutParameter"]
        Resource = local.secret_arns
      }],
      [
        for arn in var.kms_key_arn[*] : {
          Sid       = "KeyToStore"
          Effect    = "Allow"
          Action    = ["kms:Encrypt", "kms:GenerateDataKey"]
          Resource  = [arn]
          Condition = { StringEquals = { "kms:EncryptionContext:PARAMETER_ARN" = local.secret_arns } }
        }
      ],
    )
  }

  change_events = { created = "Create", changed = "Update", deleted = "Delete", labelled = "LabelParameterVersion" }
  policy_events = { expired = "Expiration", expires_soon = "ExpirationNotification", unchanged = "NoChangeNotification" }

  alert_names = {
    for label, alert in var.alerts : label => concat(
      [for prefix in ["${local.path}/"] : { prefix = prefix } if alert.keys == null],
      [for key in sort(keys(var.secrets)) : local.names[key] if alert.keys == null && var.secrets[key].data_type == "aws:ssm:integration"],
      [for key in sort(tolist(coalesce(alert.keys, []))) : local.names[key]],
    )
  }

  alert_patterns = {
    for label, alert in var.alerts : label => one([
      for patterns in [concat(
        [
          for operations in [[for event, operation in local.change_events : operation if contains(alert.events, event)]] : {
            "detail-type" = ["Parameter Store Change"]
            detail        = { name = local.alert_names[label], operation = operations }
          } if length(operations) > 0
        ],
        [
          for types in [[for event, type in local.policy_events : type if contains(alert.events, event)]] : {
            "detail-type" = ["Parameter Store Policy Action"]
            detail        = { "parameter-name" = local.alert_names[label], "policy-type" = types }
          } if length(types) > 0
        ],
        )] : jsonencode(merge(concat(
          [{ source = ["aws.ssm"] }],
          [for pattern in patterns : pattern if length(patterns) == 1],
          [for list in [patterns] : { "$or" = list } if length(list) != 1],
      )...))
    ])
  }
}
