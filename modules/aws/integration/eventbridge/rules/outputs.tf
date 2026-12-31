output "ids" {
  description = "Rule label to the ID of the rule, which is <bus>/<rule name>."
  type        = map(string)
  value       = { for label, rule in aws_cloudwatch_event_rule.this : label => rule.id }
}

output "arns" {
  description = "Rule label to the ARN of the rule. For producers of integration/sqs and publishers of integration/sns, for a target or a dead-letter queue."
  type        = map(string)
  value       = { for label, rule in aws_cloudwatch_event_rule.this : label => rule.arn }
}

output "bus_name" {
  description = "Name of the bus with the rules, for bus_name of another call of this module and for the settings of an app that sends events."
  type        = string
  value       = local.created_bus_name
}

output "bus_arn" {
  description = "ARN of the bus with the rules, for a target of type event-bus, or for secondary_bus_arn of the call in the first Region."
  type        = string
  value       = local.bus_arn
}

output "role_arn" {
  description = "Role that reaches the targets, for the policy of a target or of its key. null when no target needs a role."
  type        = string
  value       = local.needs_target_role ? local.role_arn : null
}

output "api_destination_arns" {
  description = "Label to the ARN of the API destination, for a target in another call or for integration/eventbridge/pipe."
  type        = map(string)
  value       = { for label, destination in aws_cloudwatch_event_api_destination.this : label => destination.arn }
}

output "global_endpoint_id" {
  description = "ID of the global endpoint, for EndpointId in the PutEvents calls of an app. null without global_endpoint."
  type        = string
  value       = one([for endpoint in aws_cloudwatch_event_endpoint.this : split(".endpoint.events.", trimprefix(endpoint.endpoint_url, "https://"))[0]])
}

output "publisher_policy_json" {
  description = "IAM policy that sends events to this bus, also through the global endpoint. For inline_policies of security/iam/role."
  type        = string
  value       = local.publisher_policy
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
