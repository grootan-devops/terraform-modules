output "id" {
  description = "Name of the pipeline, for the AWS CLI commands that stop and start it."
  type        = string
  value       = aws_osis_pipeline.this.pipeline_name
}

output "arn" {
  description = "ARN of the pipeline, for opensearch_endpoints of network/vpc-endpoint in another account and for policies."
  type        = string
  value       = aws_osis_pipeline.this.pipeline_arn
  depends_on  = [aws_osis_resource_policy.this]
}

output "ingest_urls" {
  description = "Addresses with their path, https://..., to which apps send records with http and otel. With definition without a path. Empty for sources that the pipeline reads."
  type        = list(string)
  value       = local.receives ? [for url in sort(aws_osis_pipeline.this.ingest_endpoint_urls) : "https://${trimprefix(url, "https://")}${coalesce(local.http_path, local.otel_path, "/") == "/" ? "" : coalesce(local.http_path, local.otel_path, "/")}"] : []
}

output "role_arn" {
  description = "ARN of the role of the pipeline, for writer_arns of analytics/opensearch/serverless, the policy of a domain or a cluster, and key policies. It is known before the pipeline is ready."
  type        = string
  value       = local.role_arn
}

output "producer_policy_json" {
  description = "IAM policy for a role that sends records to the pipeline. Attach it with inline_policies of security/iam/role. Null for sources that the pipeline reads."
  type        = string
  value = local.receives ? jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "SendRecords"
      Effect   = "Allow"
      Action   = ["osis:Ingest"]
      Resource = [aws_osis_pipeline.this.pipeline_arn, "${aws_osis_pipeline.this.pipeline_arn}/*"]
    }]
  }) : null
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
