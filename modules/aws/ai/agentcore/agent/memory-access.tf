locals {
  memory_actions = {
    read = [
      "bedrock-agentcore:GetEvent", "bedrock-agentcore:GetMemoryRecord", "bedrock-agentcore:ListActors", "bedrock-agentcore:ListEvents",
      "bedrock-agentcore:ListMemoryRecords", "bedrock-agentcore:ListSessions", "bedrock-agentcore:RetrieveMemoryRecords",
    ]
    write = [
      "bedrock-agentcore:BatchCreateMemoryRecords", "bedrock-agentcore:BatchUpdateMemoryRecords", "bedrock-agentcore:CreateEvent", "bedrock-agentcore:DeleteEvent",
    ]
  }

  harness_memory_actions = [
    "bedrock-agentcore:CreateEvent", "bedrock-agentcore:DeleteEvent", "bedrock-agentcore:GetEvent", "bedrock-agentcore:ListEvents", "bedrock-agentcore:RetrieveMemoryRecords",
  ]

  limited_memory_actions = {
    events  = ["bedrock-agentcore:CreateEvent", "bedrock-agentcore:DeleteEvent", "bedrock-agentcore:GetEvent", "bedrock-agentcore:ListEvents", "bedrock-agentcore:ListSessions"]
    records = ["bedrock-agentcore:BatchCreateMemoryRecords", "bedrock-agentcore:GetMemoryRecord", "bedrock-agentcore:ListMemoryRecords", "bedrock-agentcore:RetrieveMemoryRecords"]
    paths   = ["bedrock-agentcore:ListMemoryRecords", "bedrock-agentcore:RetrieveMemoryRecords"]
  }

  memory_users    = local.makes_memory ? var.memory.shared_with : {}
  unlimited_users = { for label, user in local.memory_users : label => user if length(user.actor_ids) + length(user.namespaces) == 0 }

  memory_grants = merge(
    var.memory == null ? {} : { agent = {
      actions    = local.is_harness ? local.harness_memory_actions : concat(local.memory_actions.read, var.memory.access.write ? local.memory_actions.write : [])
      actor_ids  = sort(var.memory.access.actor_ids)
      namespaces = sort(var.memory.access.namespaces)
    } },
    { for label, memory in var.memories : "more:${label}" => {
      actions    = concat(local.memory_actions.read, memory.write ? local.memory_actions.write : [])
      actor_ids  = sort(memory.actor_ids)
      namespaces = sort(memory.namespaces)
    } },
    { for label, user in local.memory_users : "shared:${label}" => {
      actions    = concat(local.memory_actions.read, user.write ? local.memory_actions.write : [])
      actor_ids  = sort(user.actor_ids)
      namespaces = sort(user.namespaces)
    } },
  )

  memory_rights = {
    for key, grant in local.memory_grants : key => [for statement in [
      { on = length(grant.actor_ids) + length(grant.namespaces) == 0, name = "", actions = grant.actions, condition = null },
      { on = length(grant.actor_ids) == 0 && length(grant.namespaces) > 0, name = "Events", actions = setintersection(grant.actions, concat(local.limited_memory_actions.events, ["bedrock-agentcore:ListActors"])), condition = null },
      { on = length(grant.actor_ids) > 0, name = "Events", actions = setintersection(grant.actions, local.limited_memory_actions.events), condition = { StringLike = { "bedrock-agentcore:actorId" = grant.actor_ids } } },
      { on = length(grant.actor_ids) > 0 && length(grant.namespaces) == 0, name = "Records", actions = setsubtract(grant.actions, concat(local.limited_memory_actions.events, ["bedrock-agentcore:ListActors"])), condition = null },
      {
        on      = length(grant.namespaces) > 0
        name    = "Records"
        actions = setintersection(grant.actions, local.limited_memory_actions.records)
        condition = {
          "ForAllValues:StringLike" = { "bedrock-agentcore:namespace" = grant.namespaces }
          Null                      = { "bedrock-agentcore:namespace" = "false", "bedrock-agentcore:namespacePath" = "true" }
        }
      },
      {
        on      = length(grant.namespaces) > 0
        name    = "Paths"
        actions = setintersection(grant.actions, local.limited_memory_actions.paths)
        condition = {
          StringLike = { "bedrock-agentcore:namespacePath" = grant.namespaces }
          Null       = { "bedrock-agentcore:namespace" = "true" }
        }
      },
    ] : { for field, value in { Sid = statement.name, Effect = "Allow", Action = tolist(statement.actions), Condition = statement.condition } : field => value if value != null } if statement.on]
  }

  memory_statements = flatten([
    [for statement in lookup(local.memory_rights, "agent", []) : merge(statement, { Sid = "UseMemory${statement.Sid}", Resource = [local.memory_arn] })],
    [for label, memory in var.memories : [for statement in local.memory_rights["more:${label}"] : merge(statement, { Sid = "UseMemory${title(label)}${statement.Sid}", Resource = [memory.arn] })]],
  ])

  memory_keys = distinct([for key in concat(
    [var.memory == null ? null : var.memory.existing == null ? null : var.memory.existing.kms_key_arn],
    values(var.memories)[*].kms_key_arn,
  ) : key if key != null])
}
