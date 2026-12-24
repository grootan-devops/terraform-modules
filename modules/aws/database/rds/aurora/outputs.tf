output "id" {
  description = "Name of the cluster, which is its ID in AWS. Pass it to database/rds/proxy."
  type        = string
  value       = aws_rds_cluster.this.id
  depends_on  = [aws_rds_cluster_instance.this, aws_rds_shard_group.this]
}

output "arn" {
  description = "ARN of the cluster. Pass it to a policy for the Data API, or to storage/backup."
  type        = string
  value       = aws_rds_cluster.this.arn
}

output "resource_id" {
  description = "ID that never changes, cluster-..., for IAM policies with rds-db:connect."
  type        = string
  value       = aws_rds_cluster.this.cluster_resource_id
}

output "endpoint" {
  description = "Address of the writer. It follows a failover in the Region. Pass it to the environment variables of the app, for example in compute/lambda or compute/ecs."
  type        = string
  value       = aws_rds_cluster.this.endpoint
  depends_on  = [aws_rds_cluster_instance.this, aws_rds_shard_group.this]
}

output "reader_endpoint" {
  description = "Address for reads, spread over all readers. With only one instance it reaches the writer. Null with limitless: use endpoint for everything. Pass it to the app."
  type        = string
  value       = var.limitless == null ? aws_rds_cluster.this.reader_endpoint : null
  depends_on  = [aws_rds_cluster_instance.this, aws_rds_shard_group.this]
}

output "custom_endpoints" {
  description = "Label in endpoints to its address. Pass one to the app."
  type        = map(string)
  value       = { for label, endpoint in aws_rds_cluster_endpoint.this : label => endpoint.endpoint }
}

output "port" {
  description = "Port of the database. Pass it to the rule of the database in network/security-group."
  type        = number
  value       = aws_rds_cluster.this.port
}

output "connect_policy_json" {
  description = "IAM policy to log in as one of iam_users, for inline_policies of security/iam/role. Null without iam_users."
  type        = string
  value       = length(var.iam_users) == 0 ? null : jsonencode(local.connect_policy)
}

output "proxy" {
  description = "The proxy, null when it is off. endpoint and endpoints go to the app, port to network/security-group, user_connect_policy_json[user] to inline_policies of security/iam/role. These policies are for the proxy; connect_policy_json of this module is for the cluster itself."
  type = object({
    id                       = string
    arn                      = string
    resource_id              = string
    endpoint                 = string
    endpoints                = map(string)
    port                     = number
    role_arn                 = string
    connect_policy_json      = string
    user_connect_policy_json = map(string)
    alarm_arns               = map(string)
  })
  value = var.proxy == null ? null : {
    id                       = module.proxy[0].id
    arn                      = module.proxy[0].arn
    resource_id              = module.proxy[0].resource_id
    endpoint                 = module.proxy[0].endpoint
    endpoints                = module.proxy[0].endpoints
    port                     = module.proxy[0].port
    role_arn                 = module.proxy[0].role_arn
    connect_policy_json      = module.proxy[0].connect_policy_json
    user_connect_policy_json = module.proxy[0].user_connect_policy_json
    alarm_arns               = module.proxy[0].alarm_arns
  }
}

output "global_id" {
  description = "Name of the global database, for global.id in the call of the next Region. Null without global."
  type        = string
  value       = local.joins ? var.global.id : one(aws_rds_global_cluster.this[*].id)
  depends_on  = [aws_rds_cluster_instance.this, aws_rds_shard_group.this]
}

output "global_endpoint" {
  description = "Address of the writer in whatever Region it is. Only in the call with global.create, and null or empty until the plan after the first apply."
  type        = string
  value       = one(aws_rds_global_cluster.this[*].endpoint)
}

output "activity_stream_name" {
  description = "Kinesis stream with the database activity, for integration/eventbridge/pipe or a function. Null when it is off."
  type        = string
  value       = one(aws_rds_cluster_activity_stream.this[*].kinesis_stream_name)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
