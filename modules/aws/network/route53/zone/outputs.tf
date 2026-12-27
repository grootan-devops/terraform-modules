output "id" {
  description = "ID of the hosted zone. Pass it to validation.zone_id of security/acm and to route53 inputs of other modules."
  type        = string
  value       = local.zone_id
}

output "arn" {
  description = "ARN of the hosted zone, for a Route 53 Profile and IAM policies. Null with existing_zone."
  type        = string
  value       = one(aws_route53_zone.this[*].arn)
}

output "name_servers" {
  description = "Name servers of the zone. Put them at your registrar, or in an NS record of the parent zone. Empty with existing_zone."
  type        = list(string)
  value       = try(aws_route53_zone.this[0].name_servers, [])
}

output "delegation_set_id" {
  description = "ID of the reusable delegation set, for delegation_set.id of other zones. Null when this call makes none."
  type        = string
  value       = one(aws_route53_delegation_set.this[*].id)
}

output "health_check_ids" {
  description = "Key of health_checks to its ID, for records[*].health_check_id of another call and for health checks of other modules."
  type        = map(string)
  value       = local.health_check_ids
}

output "health_check_source_ids" {
  description = "Key of health_check_sources to its ID, for health_checks[*].endpoint.private.source_id of another call."
  type        = map(string)
  value       = local.health_check_source_ids
}

output "cidr_collection_ids" {
  description = "Key of cidr_collections to its ID, for records[*].routing.ip_based.collection_id of another call."
  type        = map(string)
  value       = { for key, collection in aws_route53_cidr_collection.this : key => collection.id }
  depends_on  = [aws_route53_cidr_location.this]
}

output "ds_records" {
  description = "Name of each signing key to its DS record. Put it at your registrar, or in a DS record of the parent zone. Empty without DNSSEC."
  type        = map(string)
  value       = { for key, signing_key in aws_route53_key_signing_key.this : key => signing_key.ds_record }
  depends_on  = [aws_route53_hosted_zone_dnssec.this]
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. The alarms are in us-east-1, those of private health checks in the Region of the provider. Empty when alarms are off."
  type        = map(string)
  value       = merge(module.alarms.alarm_arns, module.private_alarms.alarm_arns)
}
