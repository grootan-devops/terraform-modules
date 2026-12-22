output "id" {
  description = "Project ARN. The provider sets the ID to the project ARN."
  value       = aws_evidently_project.this.id
}

output "arn" {
  description = "ARN of the Evidently project. Pass it to evaluation SDK clients and to launch or experiment tooling."
  value       = aws_evidently_project.this.arn
}

output "name" {
  description = "Rendered project name <application>-<environment>-<name>."
  value       = aws_evidently_project.this.name
}

output "feature_arns" {
  description = "Map of feature name to feature ARN. Empty when features is empty."
  value       = { for key, feature in aws_evidently_feature.this : key => feature.arn }
}

output "segment_arns" {
  description = "Map of segment name to segment ARN. Empty when segments is empty."
  value       = { for key, segment in aws_evidently_segment.this : key => segment.arn }
}
