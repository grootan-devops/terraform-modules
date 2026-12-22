locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  user_name     = length(local.rendered_name) > 64 ? "${substr(local.rendered_name, 0, 58)}-${substr(md5(local.rendered_name), 0, 5)}" : local.rendered_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  policy_documents = {
    for key, policy in var.inline_policies : key => policy.json != null ? policy.json : jsonencode({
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

  inline_policy_characters = sum(concat([0], [for document in values(local.policy_documents) : length(replace(document, "/\\s/", ""))]))
}
