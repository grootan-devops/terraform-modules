locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  organization_id  = one(concat(aws_organizations_organization.this[*].id, data.aws_organizations_organization.existing[*].id))
  organization_arn = one(concat(aws_organizations_organization.this[*].arn, data.aws_organizations_organization.existing[*].arn))
  management_email = one(concat(aws_organizations_organization.this[*].master_account_email, data.aws_organizations_organization.existing[*].master_account_email))
  root_id          = one(concat(aws_organizations_organization.this[*].roots[0].id, data.aws_organizations_organization.existing[*].roots[0].id))

  policy_types = setunion(var.additional_policy_types, [for policy in values(var.policies) : policy.type])

  existing_policy_types = flatten([for organization in data.aws_organizations_organization.existing : [for type in organization.roots[0].policy_types : type.type if type.status == "ENABLED"]])

  services_for_policy_types = {
    GUARDDUTY_POLICY   = "guardduty.amazonaws.com"
    INSPECTOR_POLICY   = "inspector2.amazonaws.com"
    SECURITYHUB_POLICY = "securityhub.amazonaws.com"
  }

  trusted_services = setunion(
    var.trusted_services,
    flatten([for services in values(var.delegated_administrators) : tolist(services)]),
    [for type, service in local.services_for_policy_types : service if contains(local.policy_types, type)],
    length(var.root_access_features) > 0 ? ["iam.amazonaws.com"] : [],
  )

  units_by_level = { for level in range(1, 6) : level => toset([for path in var.organizational_units : path if length(split("/", path)) == level]) }

  units = merge(
    aws_organizations_organizational_unit.level_1,
    aws_organizations_organizational_unit.level_2,
    aws_organizations_organizational_unit.level_3,
    aws_organizations_organizational_unit.level_4,
    aws_organizations_organizational_unit.level_5,
  )

  policy_documents = {
    for key, policy in var.policies : key => policy.json != null ? jsonencode(jsondecode(policy.json)) : jsonencode({
      Version = "2012-10-17"
      Statement = [
        for sid, statement in policy.statements : merge(
          {
            Sid      = sid
            Effect   = statement.effect
            Resource = statement.resources
          },
          length(statement.actions) > 0 ? { Action = statement.actions } : { NotAction = statement.not_actions },
          policy.type == "RESOURCE_CONTROL_POLICY" ? { Principal = "*" } : {},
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

  policy_size_limits = {
    AISERVICES_OPT_OUT_POLICY = 2500
    RESOURCE_CONTROL_POLICY   = 5120
    SERVICE_CONTROL_POLICY    = 10240
  }

  policy_attachment_limits = {
    AISERVICES_OPT_OUT_POLICY = 5
    CHATBOT_POLICY            = 5
    RESOURCE_CONTROL_POLICY   = 4
    SERVICE_CONTROL_POLICY    = 9
  }

  policy_attachments = merge(
    { for key, policy in var.policies : "${key}/root" => { policy = key, target = "root" } if policy.root },
    { for pair in flatten([for key, policy in var.policies : [for ou in policy.ous : { policy = key, ou = ou }]]) : "${pair.policy}/ou/${pair.ou}" => { policy = pair.policy, target = "ou/${pair.ou}" } },
    { for pair in flatten([for key, policy in var.policies : [for account in policy.accounts : { policy = key, account = account }]]) : "${pair.policy}/account/${pair.account}" => { policy = pair.policy, target = "account/${pair.account}" } },
  )

  attachment_counts = { for name, attachments in { for attachment in values(local.policy_attachments) : "${var.policies[attachment.policy].type}/${attachment.target}" => attachment.policy... } : name => length(attachments) }

  delegations = {
    for pair in flatten([for account, services in var.delegated_administrators : [for service in services : { account = account, service = service }]]) : "${pair.account}/${pair.service}" => pair
  }
}
