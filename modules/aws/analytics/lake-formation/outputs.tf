output "id" {
  description = "Catalog ID, the AWS account ID that owns the Lake Formation settings."
  value       = aws_lakeformation_data_lake_settings.this.catalog_id
}

output "arn" {
  description = "ARN of the Glue Data Catalog that Lake Formation governs."
  value       = local.catalog_arn
}

output "name" {
  description = "Rendered label <application>-<environment>-<name>. Lake Formation has no resource name."
  value       = local.rendered_name
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key that encrypts the Data Catalog, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "location_arns" {
  description = "Map of locations key to the registered S3 location ARN. Empty when no locations are registered."
  value       = { for key, resource in aws_lakeformation_resource.this : key => resource.arn }
}
