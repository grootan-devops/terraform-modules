output "id" {
  description = "Cluster identifier (the rendered name, truncated with a hash above 63 characters)."
  value       = aws_neptune_cluster.this.cluster_identifier
}

output "arn" {
  description = "Cluster ARN. Use it to select the cluster in storage/backup."
  value       = aws_neptune_cluster.this.arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name>."
  value       = local.rendered_name
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key that encrypts the cluster and its log groups."
  value       = aws_neptune_cluster.this.kms_key_arn
}

output "endpoint" {
  description = "Writer (cluster) endpoint. It always points to the current primary instance."
  value       = aws_neptune_cluster.this.endpoint
}

output "reader_endpoint" {
  description = "Reader endpoint, load-balanced over the readers. With no readers it connects to the writer."
  value       = aws_neptune_cluster.this.reader_endpoint
}

output "port" {
  description = "Port the cluster listens on."
  value       = aws_neptune_cluster.this.port
}

output "cluster_resource_id" {
  description = "Cluster resource ID (cluster-...), used in neptune-db IAM policy resources."
  value       = aws_neptune_cluster.this.cluster_resource_id
}

output "instance_ids" {
  description = "Map of instance key (i1 writer, i2..iN readers) to instance identifier."
  value       = { for key, instance in aws_neptune_cluster_instance.this : key => instance.identifier }
}

output "db_subnet_group_name" {
  description = "Neptune subnet group name."
  value       = aws_neptune_subnet_group.this.name
}

output "parameter_group_name" {
  description = "Cluster parameter group name (<cluster_identifier>-<family>)."
  value       = aws_neptune_cluster_parameter_group.this.name
}

output "log_group_arns" {
  description = "Map of exported log type to log group ARN. Empty when nothing is exported."
  value       = { for type, log_group in module.log_group : type => log_group.arn }
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = var.alarms.create ? module.alarms[0].alarm_arns : {}
}

output "consumer_policy_json" {
  description = "Map with read and write identity policy JSON for the cluster's data plane (neptune-db actions on <cluster_resource_id>/*). The module never attaches them. Null when access.iam_database_authentication = false."
  value       = local.consumer_policy_json
}
