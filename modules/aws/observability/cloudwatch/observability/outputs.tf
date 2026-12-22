output "rule_names" {
  description = "Map of rule key to telemetry rule name. Empty when rules is empty."
  value       = { for key, rule in aws_observabilityadmin_telemetry_rule.this : key => rule.rule_name }
}

output "evaluation_status" {
  description = "Onboarding status of telemetry evaluation when this module creates it (for example RUNNING). Null when evaluation.create is false."
  value       = try(aws_observabilityadmin_telemetry_evaluation.this["this"].status, null)
}
