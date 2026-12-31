locals {
  rendered_name  = "${var.application}-${var.environment}-${var.name}"
  role_name_hash = substr(md5(local.rendered_name), 0, 5)
  role_name      = var.role_name != null ? var.role_name : length(local.rendered_name) > 64 ? "${substr(local.rendered_name, 0, 58)}-${local.role_name_hash}" : local.rendered_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  ec2_service      = data.aws_partition.current.partition == "aws-cn" ? "ec2.amazonaws.com.cn" : "ec2.amazonaws.com"
  ec2_trusted      = length(setintersection(var.trusted_services, ["ec2.amazonaws.com", "ec2.amazonaws.com.cn"])) > 0
  trusted_services = setunion(var.trusted_services, var.create_instance_profile && !local.ec2_trusted ? [local.ec2_service] : [])

  pod_identity_service = "pods.eks.amazonaws.com"
  service_actions = {
    (local.pod_identity_service)        = ["sts:AssumeRole", "sts:TagSession"]
    "lakeformation.amazonaws.com"       = ["sts:AssumeRole", "sts:SetSourceIdentity", "sts:SetContext"]
    "access-grants.s3.amazonaws.com"    = ["sts:AssumeRole", "sts:SetSourceIdentity", "sts:SetContext"]
    "access-grants.s3.amazonaws.com.cn" = ["sts:AssumeRole", "sts:SetSourceIdentity", "sts:SetContext"]
  }

  conditioned_services   = sort([for service in local.trusted_services : service if contains(keys(var.trust_conditions), service)])
  unconditioned_services = sort([for service in local.trusted_services : service if !contains(keys(var.trust_conditions), service) && !contains(keys(local.service_actions), service)])

  service_trust_statements = concat(
    [
      for services in [local.unconditioned_services] : {
        Effect    = "Allow"
        Principal = { Service = services }
        Action    = "sts:AssumeRole"
      } if length(services) > 0
    ],
    [
      for service in local.trusted_services : {
        Effect    = "Allow"
        Principal = { Service = [service] }
        Action    = local.service_actions[service]
      } if contains(keys(local.service_actions), service) && !contains(keys(var.trust_conditions), service)
    ],
    [
      for service in local.conditioned_services : {
        Effect    = "Allow"
        Principal = { Service = [service] }
        Action    = lookup(local.service_actions, service, ["sts:AssumeRole"])
        Condition = {
          for operator, entry in {
            StringEquals = { for key, wanted in {
              "aws:SourceAccount" = var.trust_conditions[service].source_accounts
              "aws:SourceOrgID"   = var.trust_conditions[service].source_organization_ids
            } : key => wanted if length(wanted) > 0 }
            ArnLike = { for key, wanted in { "aws:SourceArn" = var.trust_conditions[service].source_arns } : key => wanted if length(wanted) > 0 }
          } : operator => entry if length(entry) > 0
        }
      }
    ],
  )

  principal_conditions = {
    for key, principal in var.trusted_principals : key => {
      for operator, entry in {
        StringEquals = merge(
          principal.external_id == null ? {} : { "sts:ExternalId" = principal.external_id },
          principal.organization_id == null ? {} : { "aws:PrincipalOrgID" = principal.organization_id },
        )
        Bool = principal.require_mfa ? { "aws:MultiFactorAuthPresent" = "true" } : {}
      } : operator => entry if length(entry) > 0
    }
  }

  principal_trust_statements = [
    for key, principal in var.trusted_principals : merge(
      {
        Effect = "Allow"
        Principal = {
          AWS = length(principal.account_ids) + length(principal.arns) == 0 ? ["*"] : concat(
            [for id in sort(principal.account_ids) : "arn:${data.aws_partition.current.partition}:iam::${id}:root"],
            sort(principal.arns),
          )
        }
        Action = "sts:AssumeRole"
      },
      length(local.principal_conditions[key]) > 0 ? { Condition = local.principal_conditions[key] } : {},
    )
  ]

  oidc_issuers = { for key, oidc in var.trusted_oidc : key => split(":oidc-provider/", oidc.provider_arn)[1] }

  oidc_trust_statements = [
    for key, oidc in var.trusted_oidc : {
      Effect    = "Allow"
      Principal = { Federated = oidc.provider_arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = { "${local.oidc_issuers[key]}:aud" = sort(oidc.audiences) }
        StringLike   = { "${local.oidc_issuers[key]}:sub" = sort(oidc.subjects) }
      }
    }
  ]

  saml_default_audiences = {
    aws        = ["https://signin.aws.amazon.com/saml"]
    aws-us-gov = ["https://signin.amazonaws-us-gov.com/saml"]
  }

  saml_audiences = {
    for key, saml in var.trusted_saml : key => length(saml.audiences) > 0 ? sort(saml.audiences) : lookup(local.saml_default_audiences, data.aws_partition.current.partition, [])
  }

  saml_trust_statements = [
    for key, saml in var.trusted_saml : {
      Effect    = "Allow"
      Principal = { Federated = saml.provider_arn }
      Action    = "sts:AssumeRoleWithSAML"
      Condition = { StringEquals = { "SAML:aud" = local.saml_audiences[key] } }
    }
  ]

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      local.service_trust_statements,
      local.principal_trust_statements,
      local.oidc_trust_statements,
      local.saml_trust_statements,
    )
  })

  trust_arns = concat(
    flatten([for condition in values(var.trust_conditions) : condition.source_arns]),
    flatten([for principal in values(var.trusted_principals) : tolist(principal.arns)]),
    [for oidc in values(var.trusted_oidc) : oidc.provider_arn],
    [for saml in values(var.trusted_saml) : saml.provider_arn],
  )

  foreign_trust_arns = [for arn in local.trust_arns : arn if split(":", arn)[1] != data.aws_partition.current.partition]

  policy_documents = {
    for kind, policies in {
      inline  = { for key, policy in var.inline_policies : key => { json = policy.json, statements = policy.statements } }
      managed = { for key, policy in var.managed_policies : key => { json = policy.json, statements = policy.statements } }
      } : kind => {
      for key, policy in policies : key => policy.json != null ? policy.json : jsonencode({
        Version = "2012-10-17"
        Statement = [
          for sid, statement in policy.statements : merge(
            {
              Sid      = sid
              Effect   = statement.effect
              Action   = statement.actions
              Resource = statement.resources
            },
            length(statement.conditions) > 0 ? {
              Condition = {
                for test in distinct(statement.conditions[*].test) : test => {
                  for condition in statement.conditions : condition.variable => condition.values if condition.test == test
                }
              }
            } : {},
          )
        ]
      })
    }
  }

  inline_policy_characters = sum(concat([0], [for document in values(local.policy_documents.inline) : length(replace(document, "/\\s/", ""))]))

  managed_policy_full_names = { for key in keys(var.managed_policies) : key => "${local.rendered_name}-${key}" }
  managed_policy_names = {
    for key, full in local.managed_policy_full_names : key => length(full) > 128 ? "${substr(full, 0, 122)}-${substr(md5(full), 0, 5)}" : full
  }
}
