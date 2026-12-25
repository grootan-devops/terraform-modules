locals {
  shared_arns = length(var.shared_with) == 0 || local.is_harness ? {} : merge({ runtime = local.agent_arn }, { for name in concat(["DEFAULT"], keys(var.endpoints)) : "endpoint_${name}" => local.endpoint_arns[name] })

  memory_actions = {
    read = [
      "bedrock-agentcore:GetEvent", "bedrock-agentcore:GetMemoryRecord", "bedrock-agentcore:ListActors", "bedrock-agentcore:ListEvents",
      "bedrock-agentcore:ListMemoryRecords", "bedrock-agentcore:ListSessions", "bedrock-agentcore:RetrieveMemoryRecords",
    ]
    write = [
      "bedrock-agentcore:BatchCreateMemoryRecords", "bedrock-agentcore:BatchUpdateMemoryRecords", "bedrock-agentcore:CreateEvent", "bedrock-agentcore:DeleteEvent",
    ]
  }

  memory_readers = local.makes_memory ? var.memory.shared_with : {}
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
  count = length(local.memory_readers) > 0 ? 1 : 0

  resource_arn = aws_bedrockagentcore_memory.this[0].arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [for access, actions in local.memory_actions : {
      Sid       = access == "read" ? "ReadMemory" : "WriteMemory"
      Effect    = "Allow"
      Principal = { AWS = sort(distinct([for reader in values(local.memory_readers) : reader.role_arn if access == "read" || reader.write])) }
      Action    = actions
      Resource  = aws_bedrockagentcore_memory.this[0].arn
    } if access == "read" || anytrue(values(local.memory_readers)[*].write)]
  })
}
