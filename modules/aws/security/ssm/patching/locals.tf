locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  partition     = data.aws_partition.current.partition

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  targets = var.patching == null ? [] : concat(
    [for all in [var.patching.targets.all_nodes] : { key = "InstanceIds", values = ["*"] } if all],
    [for ids in [var.patching.targets.node_ids] : { key = "InstanceIds", values = ids } if length(ids) > 0],
    [for tag, values in var.patching.targets.tags : { key = "tag:${tag}", values = values }],
    [for group in var.patching.targets.resource_group[*] : { key = "resource-groups:Name", values = [group] }],
  )

  override = try(var.patching.baseline_override, null)
  output   = try(var.patching.output, null)

  override_parameters = { for file in local.override[*].file : "BaselineOverride" => file }

  associations = var.patching == null ? {} : {
    for operation, settings in {
      scan = {
        schedule   = var.patching.scan_schedule
        document   = "AWS-RunPatchBaseline"
        parameters = merge({ Operation = "Scan" }, local.override_parameters)
      }

      install = {
        schedule = var.patching.install_schedule
        document = var.patching.hooks == null ? "AWS-RunPatchBaseline" : "AWS-RunPatchBaselineWithHooks"
        parameters = merge(
          { Operation = "Install", RebootOption = var.patching.reboot ? "RebootIfNeeded" : "NoReboot" },
          local.override_parameters,
          var.patching.hooks == null ? {} : {
            for parameter, ref in {
              PreInstallHookDocName  = var.patching.hooks.before_install
              PostInstallHookDocName = var.patching.hooks.after_install
              OnExitHookDocName      = var.patching.hooks.at_the_end
            } : parameter => ref if ref != null
          },
        )
      }
    } : operation => settings if settings.schedule != null
  }

  bucket_keys = concat(
    [for arn in local.output[*].kms_key_arn : { sid = "KeyOfOutput", arn = arn, actions = ["kms:Decrypt", "kms:GenerateDataKey"] } if arn != null],
    [for arn in local.override[*].kms_key_arn : { sid = "KeyOfPatchRules", arn = arn, actions = ["kms:Decrypt"] } if arn != null],
  )

  node_statements = concat(
    [
      for place in local.output[*] : {
        Sid      = "WriteOutput"
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = ["arn:${local.partition}:s3:::${place.bucket_name}/${place.prefix == null ? "" : place.prefix}*"]
      }
    ],
    [
      for place in local.output[*] : {
        Sid      = "CheckBucket"
        Effect   = "Allow"
        Action   = ["s3:GetEncryptionConfiguration"]
        Resource = ["arn:${local.partition}:s3:::${place.bucket_name}"]
      }
    ],
    [
      for file in local.override[*].file : {
        Sid      = "ReadPatchRules"
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["arn:${local.partition}:s3:::${trimprefix(file, "s3://")}"]
      }
    ],
    [
      for key in local.bucket_keys : {
        Sid       = key.sid
        Effect    = "Allow"
        Action    = key.actions
        Resource  = [key.arn]
        Condition = { StringLike = { "kms:ViaService" = ["s3.*.${data.aws_partition.current.dns_suffix}"] } }
      }
    ],
  )
}
