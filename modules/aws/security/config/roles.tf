module "role" {
  source = "../iam/role"
  count  = var.create_recorder && var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-config-${terraform_data.region.output}"
  description              = "Lets AWS Config read the settings of all resources and store them for ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["config.amazonaws.com"]
  trust_conditions         = { "config.amazonaws.com" = { source_accounts = [local.account_id] } }
  managed_policy_arns      = concat(["arn:${local.partition}:iam::aws:policy/service-role/AWS_ConfigRole"], var.managed_policy_arns)
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    deliver = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = concat(
          [
            {
              Sid       = "StoreHistory"
              Effect    = "Allow"
              Action    = ["s3:PutObject", "s3:PutObjectAcl"]
              Resource  = ["${local.recorder_bucket_arn}/${local.recorder_folder}AWSLogs/${local.account_id}/*"]
              Condition = { StringLike = { "s3:x-amz-acl" = "bucket-owner-full-control" } }
            },
            {
              Sid      = "CheckBucket"
              Effect   = "Allow"
              Action   = ["s3:GetBucketAcl", "s3:ListBucket"]
              Resource = [local.recorder_bucket_arn]
            },
          ],
          [for enabled in [var.encryption == "customer_key"] : { Sid = "UseKey", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = [var.kms_key_arn] } if enabled],
          [for topic in var.changes_topic_arn[*] : { Sid = "SendChanges", Effect = "Allow", Action = ["sns:Publish"], Resource = [topic] }],
        )
      })
    }
  }
}

module "aggregator_role" {
  source = "../iam/role"
  count  = try(var.aggregator.organization, false) ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-config-view-${terraform_data.region.output}"
  description              = "Lets AWS Config list the accounts of the organization for ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["config.amazonaws.com"]
  managed_policy_arns      = ["arn:${local.partition}:iam::aws:policy/service-role/AWSConfigRoleForOrganizations"]
  permissions_boundary_arn = var.permissions_boundary_arn
}
