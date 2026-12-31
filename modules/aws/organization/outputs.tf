output "id" {
  description = "Organization ID (o-...). Pass it to organization_id in trusted_principals of security/iam/role."
  type        = string
  value       = local.organization_id
}

output "arn" {
  description = "Organization ARN. Pass it to security/ram to share with every account."
  type        = string
  value       = local.organization_arn
}

output "account_ids" {
  description = "ID of each account, by label. Pass one to security/iam/identity-center."
  type        = map(string)
  value       = { for key, account in aws_organizations_account.this : key => account.id }
}

output "organizational_unit_ids" {
  description = "ID of each OU, by path. For CloudFormation StackSets and policies in other stacks."
  type        = map(string)
  value       = { for path, unit in local.units : path => unit.id }
}

output "organizational_unit_arns" {
  description = "ARN of each OU, by path. Pass one to security/ram or management/resource-explorer."
  type        = map(string)
  value       = { for path, unit in local.units : path => unit.arn }
}

output "outbound_federation_issuer_url" {
  description = "Issuer URL of the management account for services outside AWS. Null unless management_account_settings turns outbound federation on."
  type        = string
  value       = one(module.management_account_settings[*].outbound_federation_issuer_url)
}
