locals {
  shared_arns = length(var.shared_with) == 0 || local.is_harness ? {} : merge({ runtime = local.agent_arn }, { for name in concat(["DEFAULT"], keys(var.endpoints)) : "endpoint_${name}" => local.endpoint_arns[name] })
}

resource "aws_bedrockagentcore_resource_policy" "agent" {
  for_each = local.shared_arns

  resource_arn = each.value

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "CallTheAgent"
      Effect    = "Allow"
      Principal = { AWS = sort(distinct([for caller in values(var.shared_with) : caller.role_arn])) }
      Action    = local.invoke_actions
      Resource  = each.value
    }]
  })
}

module "caller_role" {
  source = "../../../security/iam/role"
  count  = local.is_harness && length(var.shared_with) > 0 ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-agent-caller-${terraform_data.region.output}"
  description              = "Lets roles of other accounts call the agent ${local.rendered_name}."
  tags                     = var.tags
  trusted_principals       = { for label, caller in var.shared_with : label => { arns = [caller.role_arn] } }
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    call-agent = { json = local.invoke_policy_json }
  }
}

resource "aws_bedrockagentcore_resource_policy" "memory" {
  count = length(local.memory_users) > 0 ? 1 : 0

  resource_arn = aws_bedrockagentcore_memory.this[0].arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [for access, roles in {
        read  = sort(distinct([for user in values(local.unlimited_users) : user.role_arn]))
        write = sort(distinct([for user in values(local.unlimited_users) : user.role_arn if user.write]))
        } : {
        Sid       = access == "read" ? "ReadMemory" : "WriteMemory"
        Effect    = "Allow"
        Principal = { AWS = roles }
        Action    = local.memory_actions[access]
        Resource  = aws_bedrockagentcore_memory.this[0].arn
      } if length(roles) > 0],
      flatten([for index, label in sort([for label in keys(local.memory_users) : label if !contains(keys(local.unlimited_users), label)]) : [
        for statement in local.memory_rights["shared:${label}"] : merge(statement, {
          Sid       = "Limited${index}${statement.Sid}"
          Principal = { AWS = [local.memory_users[label].role_arn] }
          Resource  = aws_bedrockagentcore_memory.this[0].arn
        })
      ]]),
    )
  })
}
