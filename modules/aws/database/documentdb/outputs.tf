output "id" {
  description = "Name of the cluster, which is its ID in AWS."
  type        = string
  value       = aws_docdb_cluster.this.cluster_identifier
}

output "arn" {
  description = "ARN of the cluster, for plans of storage/backup, event sources of compute/lambda and policies."
  type        = string
  value       = aws_docdb_cluster.this.arn
}

output "endpoint" {
  description = "Host name of the writer, also after a failover. In a joined Region it takes no writes. Pass it to the environment variables of the app, for example in compute/lambda or compute/ecs."
  type        = string
  value       = aws_docdb_cluster.this.endpoint
  depends_on  = [aws_docdb_cluster_instance.this]
}

output "reader_endpoint" {
  description = "Host name that picks one of the readers, or the writer when there is no reader. For apps that only read."
  type        = string
  value       = aws_docdb_cluster.this.reader_endpoint
  depends_on  = [aws_docdb_cluster_instance.this]
}

output "connection_url" {
  description = "Address for the MongoDB driver, without user and password: the app sets these from the secret. Needs the certificate file of AWS, see the README."
  type        = string
  value       = "mongodb://${aws_docdb_cluster.this.endpoint}:${aws_docdb_cluster.this.port}/?tls=true&replicaSet=rs0&readPreference=secondaryPreferred&retryWrites=false"
  depends_on  = [aws_docdb_cluster_instance.this]
}

output "port" {
  description = "Port of the cluster. Pass it to the rule of the cluster in network/security-group."
  type        = number
  value       = aws_docdb_cluster.this.port
}

output "hosted_zone_id" {
  description = "Zone ID of the endpoints, for an alias record in network/route53/zone."
  type        = string
  value       = aws_docdb_cluster.this.hosted_zone_id
}

output "resource_id" {
  description = "ID of the cluster that never changes. CloudTrail shows it when the key is used."
  type        = string
  value       = aws_docdb_cluster.this.cluster_resource_id
}

output "instance_endpoints" {
  description = "Label to host name of each instance. Only to look at one instance: an app uses endpoint and reader_endpoint."
  type        = map(string)
  value       = { for label, instance in aws_docdb_cluster_instance.this : label => instance.endpoint }
}

output "global_id" {
  description = "ID of the global cluster, with global.create. Pass it to global.id of the call in the other Region. Ready when the instances of this cluster are. Null without a global cluster."
  type        = string
  value       = one(aws_docdb_global_cluster.this[*].global_cluster_identifier)
  depends_on  = [aws_docdb_cluster_instance.this]
}

output "snapshot_arns" {
  description = "Label of each snapshot to its ARN, for restore.snapshot_id of another call."
  type        = map(string)
  value       = { for label, snapshot in aws_docdb_cluster_snapshot.this : label => snapshot.db_cluster_snapshot_arn }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
