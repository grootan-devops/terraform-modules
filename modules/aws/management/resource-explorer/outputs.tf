output "id" {
  description = "ARN of the Resource Explorer index. The provider's id attribute is deprecated, so the ARN is the identifier."
  value       = aws_resourceexplorer2_index.this.arn
}

output "arn" {
  description = "ARN of the Resource Explorer index."
  value       = aws_resourceexplorer2_index.this.arn
}

output "name" {
  description = "Rendered base name application-environment-name, used in the Name tag."
  value       = local.rendered_name
}

output "index_arn" {
  description = "ARN of the Resource Explorer index."
  value       = aws_resourceexplorer2_index.this.arn
}

output "index_type" {
  description = "Type of the index: LOCAL or AGGREGATOR."
  value       = aws_resourceexplorer2_index.this.type
}

output "view_arns" {
  description = "Map of view name to view ARN. Empty when no views are set."
  value       = { for key, view in aws_resourceexplorer2_view.this : key => view.arn }
}
