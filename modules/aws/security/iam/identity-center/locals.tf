locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  instance_arn      = tolist(data.aws_ssoadmin_instances.current.arns)[0]
  identity_store_id = tolist(data.aws_ssoadmin_instances.current.identity_store_ids)[0]

  existing_groups = setsubtract(
    flatten([
      [for user in values(var.users) : tolist(user.groups)],
      [for access in values(var.account_access) : tolist(access.groups)],
      [for application in values(var.applications) : tolist(application.groups)],
    ]),
    keys(var.groups),
  )

  existing_users = setsubtract(
    flatten([
      [for access in values(var.account_access) : tolist(access.users)],
      [for application in values(var.applications) : tolist(application.users)],
    ]),
    keys(var.users),
  )

  existing_permission_sets = setsubtract(
    flatten([for access in values(var.account_access) : tolist(access.permission_sets)]),
    keys(var.permission_sets),
  )

  principal_ids = {
    GROUP = merge(
      { for name, group in data.aws_identitystore_group.existing : name => group.group_id },
      { for name, group in aws_identitystore_group.this : name => group.group_id },
    )
    USER = merge(
      { for name, user in data.aws_identitystore_user.existing : name => user.user_id },
      { for name, user in aws_identitystore_user.this : name => user.user_id },
    )
  }

  permission_set_arns = merge(
    { for name, set in data.aws_ssoadmin_permission_set.existing : name => set.arn },
    { for name, set in aws_ssoadmin_permission_set.this : name => set.arn },
  )

  memberships = {
    for pair in flatten([for user_name, user in var.users : [for group in user.groups : { user = user_name, group = group }]]) : "${pair.group}/${pair.user}" => pair
  }

  managed_policies = {
    for pair in flatten([for name, set in var.permission_sets : [for arn in set.managed_policy_arns : { set = name, arn = arn }]]) : "${pair.set}/${pair.arn}" => pair
  }

  customer_managed_policies = {
    for pair in flatten([for name, set in var.permission_sets : [for policy in set.customer_managed_policies : { set = name, name = policy.name, path = policy.path }]]) : "${pair.set}/${pair.name}" => pair
  }

  inline_policies = {
    for name, set in var.permission_sets : name => set.json != null ? set.json : jsonencode({
      Version = "2012-10-17"
      Statement = [
        for sid, statement in set.statements : merge(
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
    }) if set.json != null || length(set.statements) > 0
  }

  account_assignments = {
    for assignment in distinct(flatten([
      for access in values(var.account_access) : [
        for principal in concat([for name in access.groups : { type = "GROUP", name = name }], [for name in access.users : { type = "USER", name = name }]) : [
          for set in access.permission_sets : [
            for account in access.accounts : { type = principal.type, name = principal.name, set = set, account = account }
          ]
        ]
      ]
    ])) : "${assignment.account}/${assignment.set}/${lower(assignment.type)}/${assignment.name}" => assignment
  }

  application_assignments = {
    for assignment in flatten([
      for key, application in var.applications : concat(
        [for name in application.groups : { application = key, type = "GROUP", name = name }],
        [for name in application.users : { application = key, type = "USER", name = name }],
      )
    ]) : "${assignment.application}/${lower(assignment.type)}/${assignment.name}" => assignment
  }

  application_access_scopes = {
    for pair in flatten([for key, application in var.applications : [for scope, targets in application.access_scopes : { application = key, scope = scope, targets = sort(targets) }]]) : "${pair.application}/${pair.scope}" => pair
  }
}
