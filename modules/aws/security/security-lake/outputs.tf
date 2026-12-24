output "arn" {
  description = "ARN of the data lake in the main Region."
  type        = string
  value       = aws_securitylake_data_lake.this.arn
}

output "bucket_arns" {
  description = "Region to the ARN of the bucket with the logs, for the policy of a role that reads the files itself."
  type        = map(string)
  value       = local.bucket_arns
}

output "metastore_role_arn" {
  description = "Role that adds new files to the Glue tables. With copies between Regions, make it a data lake administrator in Lake Formation."
  type        = string
  value       = local.role_arns.metastore
}

output "custom_sources" {
  description = "Name and Region of a custom source, such as OKTA-us-east-1, to role_arn, which the writer takes on with its external ID, and location, the folder where it writes."
  type        = map(object({ role_arn = string, location = string }))
  value       = { for key, source in aws_securitylake_custom_log_source.this : key => { role_arn = source.provider_details[0].role_arn, location = source.provider_details[0].location } }
}

output "subscribers" {
  description = "What each subscriber needs: role_arn to read files, resource_share_arn and resource_share_name to accept in RAM for queries, and endpoint, the SQS queue or HTTPS address of its messages. Fields that do not apply are null."
  type        = map(object({ role_arn = string, resource_share_arn = string, resource_share_name = string, endpoint = string }))
  value = {
    for label, subscriber in aws_securitylake_subscriber.this : label => {
      role_arn            = subscriber.role_arn
      resource_share_arn  = subscriber.resource_share_arn
      resource_share_name = subscriber.resource_share_name
      endpoint            = try(aws_securitylake_subscriber_notification.this[label].subscriber_endpoint, null)
    }
  }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
