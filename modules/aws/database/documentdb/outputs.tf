output "id" {
  description = "Cluster identifier (the rendered name, truncated with a hash above 63 characters)."
  value       = aws_docdb_cluster.this.cluster_identifier
}

output "arn" {
  description = "Cluster ARN. storage/backup can select the cluster by this ARN."
  value       = aws_docdb_cluster.this.arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name>."
  value       = local.rendered_name
}

output "endpoint" {
  description = "Cluster (writer) endpoint. It always points to the current primary instance."
  value       = aws_docdb_cluster.this.endpoint
}

output "reader_endpoint" {
  description = "Reader endpoint, load-balanced over the replicas. With one instance it connects to the primary."
  value       = aws_docdb_cluster.this.reader_endpoint
}

output "port" {
  description = "Port the cluster listens on."
  value       = aws_docdb_cluster.this.port
}

output "security_group_id" {
  description = "ID of the module security group attached to the cluster. It allows TCP on port from network.ingress_security_group_ids only."
  value       = aws_security_group.this.id
}

output "instance_arns" {
  description = "Map of instance number (1 to ha.instance_count) to instance ARN."
  value       = { for number, instance in aws_docdb_cluster_instance.this : number => instance.arn }
}

output "log_group_arns" {
  description = "Map of exported log type (audit, profiler) to log group ARN. Empty when nothing is exported."
  value       = { for type, log_group in module.log_group : type => log_group.arn }
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back from the cluster."
  value       = aws_docdb_cluster.this.kms_key_id
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN (instance alarms are keyed <key>_<instance number>). Empty when alarms are off."
  value       = var.alarms.create ? module.alarms[0].alarm_arns : {}
}
