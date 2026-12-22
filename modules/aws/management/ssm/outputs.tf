output "parameter_arns" {
  description = "Map of parameter path suffix to ARN, for plain and SecureString parameters together."
  value = merge(
    { for key, p in aws_ssm_parameter.this : key => p.arn },
    { for key, p in aws_ssm_parameter.secure : key => p.arn },
  )
}

output "parameter_names" {
  description = "Map of parameter path suffix to the full parameter path /<application>/<environment>/<key>."
  value       = local.parameter_names
}

output "document_arns" {
  description = "Map of document key to document ARN."
  value       = { for key, d in aws_ssm_document.this : key => d.arn }
}

output "document_names" {
  description = "Map of document key to the rendered document name."
  value       = local.document_names
}
