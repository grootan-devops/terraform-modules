locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  permissions = merge(flatten([
    for share in values(var.shares) : [
      for key in share.permissions : { "${key}/${coalesce(share.region, "default")}" = { key = key, region = share.region } } if contains(keys(var.permissions), key)
    ]
  ])...)

  permission_policies = {
    for key, permission in var.permissions : key => jsonencode(merge(
      { Effect = "Allow", Action = sort(permission.actions) },
      length(permission.conditions) > 0 ? {
        Condition = {
          for test in distinct(permission.conditions[*].test) : test => {
            for condition in permission.conditions : condition.variable => condition.values if condition.test == test
          }
        }
      } : {},
    ))
  }

  permission_names = {
    for key in keys(var.permissions) : key => "${substr("${local.rendered_name}-${key}", 0, 30)}-${substr(md5("${local.rendered_name}-${key}${local.permission_policies[key]}"), 0, 5)}"
  }

  permission_arns = {
    for share_key, share in var.shares : share_key => [
      for key in share.permissions :
      contains(keys(var.permissions), key) ? aws_ram_permission.this["${key}/${coalesce(share.region, "default")}"].arn :
      startswith(key, "arn:") ? key : "arn:${data.aws_partition.current.partition}:ram::aws:permission/${key}"
    ]
  }

  resource_types = {
    for share_key, share in var.shares : share_key => distinct([
      for arn in share.resource_arns : "${split(":", arn)[2]}:${split("/", split(":", arn)[5])[0]}"
    ])
  }
}
