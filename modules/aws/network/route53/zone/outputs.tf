output "id" {
  description = "Hosted zone ID (for example Z0123456789ABCDEFGHIJ). Feed it to security/acm validation.zone_id and to record-owning stacks."
  value       = aws_route53_zone.this.zone_id
}

output "arn" {
  description = "Hosted zone ARN."
  value       = aws_route53_zone.this.arn
}

output "name" {
  description = "DNS name of the hosted zone (zone.domain_name as Route 53 stores it). The rendered name <application>-<environment>-<name> is only the Name tag."
  value       = aws_route53_zone.this.name
}

output "kms_key_arn" {
  description = "ARN of the caller's query log key, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "name_servers" {
  description = "Name servers of the zone. Put them in the parent zone's NS record or at the registrar to delegate a public zone."
  value       = aws_route53_zone.this.name_servers
}

output "query_log_group_arn" {
  description = "Query log group ARN in us-east-1 (without :*). Null when query logging is off."
  value       = try(module.query_log_group["this"].arn, null)
}

output "query_log_group_name" {
  description = "Query log group name /aws/route53/<domain_name>. Null when query logging is off."
  value       = try(module.query_log_group["this"].name, null)
}

output "dnssec_signing_status" {
  description = "DNSSEC signing status (SIGNING or NOT_SIGNING). Null when dnssec.create = false."
  value       = one([for dnssec in aws_route53_hosted_zone_dnssec.this : dnssec.signing_status])
}

output "dnssec_ds_records" {
  description = "Map of KSK name to its DS record, to publish in the parent zone or at the registrar. Public data. Empty when dnssec.create = false."
  value       = { for key, ksk in aws_route53_key_signing_key.this : key => ksk.ds_record }
}

output "dnssec_dnskey_records" {
  description = "Map of KSK name to its DNSKEY record. Public data. Empty when dnssec.create = false."
  value       = { for key, ksk in aws_route53_key_signing_key.this : key => ksk.dnskey_record }
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty unless both alarms.create and dnssec.create are true."
  value       = try(module.alarms["this"].alarm_arns, {})
}
