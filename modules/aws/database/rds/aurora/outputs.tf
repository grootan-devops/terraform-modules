output "id" {
  description = "Cluster identifier (the rendered name, truncated with a hash above 63 characters)."
  value       = aws_rds_cluster.this.cluster_identifier
}

output "arn" {
  description = "Cluster ARN."
  value       = aws_rds_cluster.this.arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name>."
  value       = local.rendered_name
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back from the cluster."
  value       = aws_rds_cluster.this.kms_key_id
}

output "endpoint" {
  description = "Writer (cluster) endpoint. It always points to the current primary instance."
  value       = aws_rds_cluster.this.endpoint
}

output "reader_endpoint" {
  description = "Reader endpoint, load-balanced over the readers. With no readers it connects to the writer and allows writes."
  value       = aws_rds_cluster.this.reader_endpoint
}

output "port" {
  description = "Port the cluster listens on."
  value       = aws_rds_cluster.this.port
}

output "cluster_resource_id" {
  description = "Cluster resource ID (cluster-...), used in rds-db:connect resources and KMS encryption contexts."
  value       = aws_rds_cluster.this.cluster_resource_id
}

output "master_user_secret_arn" {
  description = "ARN of the Secrets Manager secret RDS manages for the master user. Null when master_user.manage_password = false."
  value       = var.master_user.manage_password ? one(aws_rds_cluster.this.master_user_secret[*].secret_arn) : null
}

output "role_arn" {
  description = "Enhanced Monitoring role ARN. Null when monitoring.enhanced.enabled = false."
  value       = local.monitoring_role_arn
}

output "instance_ids" {
  description = "Map of instance key (i1 writer, i2..iN readers) to instance identifier. Module-created instances only; instances added by Auto Scaling are not listed."
  value       = { for key, instance in aws_rds_cluster_instance.this : key => instance.identifier }
}

output "db_subnet_group_name" {
  description = "DB subnet group name."
  value       = aws_db_subnet_group.this.name
}

output "parameter_group_name" {
  description = "Cluster parameter group name (<cluster_identifier>-<family>)."
  value       = aws_rds_cluster_parameter_group.this.name
}

output "log_group_arns" {
  description = "Map of exported log type to log group ARN. Empty when nothing is exported."
  value       = { for type, log_group in module.log_group : type => log_group.arn }
}

output "consumer_policy_json" {
  description = "Identity policy JSON for consumer roles: read the managed master user secret (with kms:Decrypt through Secrets Manager) and rds-db:connect for each access.iam_db_users entry. The module never attaches it. Null when there is nothing to grant."
  value       = local.consumer_policy_json
}

output "reader_autoscaling_target" {
  description = "Scalable target for Aurora reader Auto Scaling (service_namespace, scalable_dimension, resource_id), for management/auto-scaling. Null with db.serverless, which Aurora Auto Scaling does not support."
  value = local.is_serverless ? null : {
    service_namespace  = "rds"
    scalable_dimension = "rds:cluster:ReadReplicaCount"
    resource_id        = "cluster:${aws_rds_cluster.this.cluster_identifier}"
  }

  # Auto Scaling needs at least one available instance in the cluster.
  depends_on = [aws_rds_cluster_instance.this]
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = var.alarms.create ? module.alarms[0].alarm_arns : {}
}

output "global_cluster_id" {
  description = "Global cluster identifier: <rendered_name>-global with global.cluster = create, global.identifier with existing, null with none."
  value       = local.global_cluster_id
}

output "global_cluster_arn" {
  description = "Global cluster ARN. Null with global.cluster = none."
  value       = var.global.cluster == "create" ? one(aws_rds_global_cluster.this[*].arn) : one(data.aws_rds_global_cluster.this[*].arn)
}

output "global_endpoint" {
  description = "Global writer endpoint; it follows the primary cluster across switchovers and failovers. Null with global.cluster = none."
  value       = var.global.cluster == "create" ? one(aws_rds_global_cluster.this[*].endpoint) : one(data.aws_rds_global_cluster.this[*].endpoint)
}

output "regional_endpoints" {
  description = "Map of Region to { cluster_id, cluster_arn, endpoint, reader_endpoint } for the primary cluster (the provider's Region) and every global secondary. The roles can change after a switchover or failover; the endpoints of each Region stay. Never null; one entry without secondaries."
  value = merge(
    {
      (data.aws_region.current.region) = {
        cluster_id      = aws_rds_cluster.this.cluster_identifier
        cluster_arn     = aws_rds_cluster.this.arn
        endpoint        = aws_rds_cluster.this.endpoint
        reader_endpoint = aws_rds_cluster.this.reader_endpoint
      }
    },
    {
      for region, cluster in aws_rds_cluster.secondary : region => {
        cluster_id      = cluster.cluster_identifier
        cluster_arn     = cluster.arn
        endpoint        = cluster.endpoint
        reader_endpoint = cluster.reader_endpoint
      }
    },
  )
}
