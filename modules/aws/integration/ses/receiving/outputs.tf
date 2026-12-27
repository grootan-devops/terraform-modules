output "id" {
  description = "ID of the ingress endpoint. With connection.type password it is also the user name for SMTP."
  type        = string
  value       = aws_mailmanager_ingress_point.this.id
}

output "arn" {
  description = "ARN of the ingress endpoint, for the policy of a secret or key."
  type        = string
  value       = aws_mailmanager_ingress_point.this.arn
}

output "hostname" {
  description = "Host name that mail servers connect to. null with a vpc_endpoint: use the DNS name of the VPC endpoint."
  type        = string
  value       = local.public ? aws_mailmanager_ingress_point.this.a_record : null
}

output "dns_records" {
  description = "One MX record for each domain in allowed_recipients, by the key mx_<domain with _>. Each one is { name, type, ttl, records }, for records of network/route53/zone. Create them last: from then on mail arrives here. Empty for a password, certificate or VPC endpoint."
  type        = map(object({ name = string, type = string, ttl = number, records = list(string) }))
  value       = local.dns_records
}

output "rule_set_arn" {
  description = "ARN of the rule set, to send its log to another place with observability/cloudwatch/export."
  type        = string
  value       = aws_mailmanager_rule_set.this.arn
}

output "archive_arn" {
  description = "ARN of the archive, to archive also the mail that you send. null without archive."
  type        = string
  value       = one(aws_mailmanager_archive.this[*].arn)
}

output "address_list_arns" {
  description = "Label of address_lists to the ARN of the list, for allowed_recipients and rules of another call. The end of the ARN is the ID that the commands for filling the list need."
  type        = map(string)
  value       = local.address_list_arns
}

output "role_arn" {
  description = "ARN of the role that runs the rules, for the policy of a bucket or key in another account. null when the module makes none."
  type        = string
  value       = one(module.role[*].arn)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty while alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
