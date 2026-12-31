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

  profile_types = {
    freeform      = "AWS.Freeform"
    feature_flags = "AWS.AppConfig.FeatureFlags"
  }

  location_uris = {
    for name, profile in var.profiles : name => join("", concat(
      [for hosted in [profile.hosted] : "hosted" if hosted != null],
      [for s3 in [profile.s3] : "s3://${element(split(":", s3.bucket_arn), 5)}/${s3.key}" if s3 != null],
      [for parameter in [profile.parameter] : parameter.arn if parameter != null],
      [for secret in [profile.secret] : "secretsmanager://${try(regex(":secret:(.+)-[A-Za-z0-9]{6}$", secret.arn)[0], "")}" if secret != null],
    ))
  }

  hosted_by_terraform = { for name, profile in var.profiles : name => profile if try(!profile.hosted.changed_by_hand, false) }
  hosted_by_hand      = { for name, profile in var.profiles : name => profile if try(profile.hosted.changed_by_hand, false) }
  validator_functions = { for name, profile in var.profiles : name => profile.validator_function.arn if profile.validator_function != null }

  validator_statement_ids = {
    for name in keys(local.validator_functions) : name => length("${local.rendered_name}-${name}") <= 100 ? "${local.rendered_name}-${replace(name, ".", "-")}" : "${substr("${local.rendered_name}-${replace(name, ".", "-")}", 0, 91)}-${substr(sha1(name), 0, 8)}"
  }

  buckets    = [for profile in values(var.profiles) : profile.s3 if profile.s3 != null]
  parameters = [for profile in values(var.profiles) : profile.parameter if profile.parameter != null]
  secrets    = [for profile in values(var.profiles) : profile.secret if profile.secret != null]

  retrieval_needed = length(local.buckets) + length(local.parameters) + length(local.secrets) > 0
  monitors_needed  = anytrue([for environment in values(var.environments) : length(environment.rollback_alarm_arns) > 0])
  extension_needed = anytrue([for extension in values(var.extensions) : length(extension.functions) > 0])

  role_arns = {
    retrieval = var.roles.retrieval.role == null ? one(module.retrieval_role[*].arn) : var.roles.retrieval.role.arn
    monitor   = var.roles.monitor.role == null ? one(module.monitor_role[*].arn) : var.roles.monitor.role.arn
    extension = var.roles.extension.role == null ? one(module.extension_role[*].arn) : var.roles.extension.role.arn
  }

  retrieval_keys = concat(var.encryption == "customer_key" ? [var.kms_key_arn] : [], var.roles.retrieval.kms_key_arns)

  retrieval_candidates = {
    ReadFiles = {
      enabled   = length(local.buckets) > 0
      actions   = ["s3:GetObject", "s3:GetObjectVersion"]
      resources = [for s3 in local.buckets : "${s3.bucket_arn}/${s3.key}"]
    }

    ReadBuckets = {
      enabled   = length(local.buckets) > 0
      actions   = ["s3:GetBucketLocation", "s3:GetBucketVersioning", "s3:ListBucket", "s3:ListBucketVersions"]
      resources = distinct([for s3 in local.buckets : s3.bucket_arn])
    }

    ListBuckets = {
      enabled   = length(local.buckets) > 0
      actions   = ["s3:ListAllMyBuckets"]
      resources = ["*"]
    }

    ReadParameters = {
      enabled   = length(local.parameters) > 0
      actions   = ["ssm:GetParameter"]
      resources = [for parameter in local.parameters : parameter.arn]
    }

    ReadSecrets = {
      enabled   = length(local.secrets) > 0
      actions   = ["secretsmanager:GetSecretValue"]
      resources = [for secret in local.secrets : secret.arn]
    }

    DecryptSources = {
      enabled   = length(local.retrieval_keys) > 0
      actions   = ["kms:Decrypt"]
      resources = local.retrieval_keys
    }
  }

  retrieval_statements = {
    for sid, statement in local.retrieval_candidates : sid => { actions = statement.actions, resources = statement.resources } if statement.enabled
  }

  deployments = merge([
    for name, profile in var.profiles : {
      for environment, deployment in profile.deploy_to :
      "${name}/${environment}" => merge(deployment, { profile = name, environment = environment, hosted = profile.hosted != null, by_hand = try(profile.hosted.changed_by_hand, false) })
    }
  ]...)

  deployments_by_terraform = { for key, deployment in local.deployments : key => deployment if !deployment.by_hand }
  deployments_by_hand      = { for key, deployment in local.deployments : key => deployment if deployment.by_hand }

  own_extensions = { for label, extension in var.extensions : label => extension if length(extension.functions) + length(extension.notify) > 0 }

  extension_names = {
    for label, extension in local.own_extensions :
    label => "${local.rendered_name}-${label}-${substr(sha1(jsonencode([extension.description, extension.functions, extension.notify, sort(keys(extension.parameters))])), 0, 6)}"
  }

  attachment_arns = merge(
    { application = aws_appconfig_application.this.arn },
    { for name, environment in aws_appconfig_environment.this : "environment/${name}" => environment.arn },
    { for name, profile in aws_appconfig_configuration_profile.this : "profile/${name}" => profile.arn },
  )

  attachments = merge([
    for label, extension in var.extensions : {
      for target in extension.attach_to : "${label}/${target}" => { label = label, target = target, parameters = extension.parameters }
    }
  ]...)

  event_types = {
    started     = ["On Deployment Start"]
    completed   = ["On Deployment Complete"]
    rolled_back = ["On Deployment Rollback", "On Deployment Rolled Back"]
  }

  reader_keys = concat(var.encryption == "customer_key" ? [var.kms_key_arn] : [], var.old_kms_key_arns)

  reader_policies = {
    for name, environment in aws_appconfig_environment.this : name => {
      Version = "2012-10-17"
      Statement = concat(
        [{
          Sid      = "ReadConfiguration"
          Effect   = "Allow"
          Action   = ["appconfig:GetLatestConfiguration", "appconfig:StartConfigurationSession"]
          Resource = ["${environment.arn}/configuration/*"]
        }],
        [
          for key_arns in [local.reader_keys] : {
            Sid       = "DecryptConfiguration"
            Effect    = "Allow"
            Action    = ["kms:Decrypt"]
            Resource  = key_arns
            Condition = { StringLike = { "kms:EncryptionContext:aws:appconfig:deployment:arn" = ["${environment.arn}/deployment/*"] } }
          } if length(key_arns) > 0
        ],
      )
    }
  }
}
