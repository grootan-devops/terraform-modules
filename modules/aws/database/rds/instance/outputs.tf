output "id" {
  description = "Name of the database instance, which is its ID in AWS. For database/rds/proxy."
  type        = string
  value       = aws_db_instance.this.identifier
}

output "arn" {
  description = "ARN of the database instance, for replica_of in another Region, backups, and the policy of a Redshift target."
  type        = string
  value       = aws_db_instance.this.arn
}

output "resource_id" {
  description = "ID that never changes, db-..., for restore.source_resource_id and IAM policies."
  type        = string
  value       = aws_db_instance.this.resource_id
}

output "endpoint" {
  description = "Host name for reads and writes, without the port. Pass it to the environment variables of the app, for example in compute/lambda or compute/ecs."
  type        = string
  value       = aws_db_instance.this.address
}

output "port" {
  description = "Port of the database and its replicas. Pass it to the rules in network/security-group. For Db2, and for Oracle with the option SSL, use tls_port."
  type        = number
  value       = aws_db_instance.this.port
}

output "tls_port" {
  description = "Port for connections with TLS. The same as port for most engines, db2.tls_port for Db2, and the port of the option SSL for Oracle, null without it. Allow this port in network/security-group."
  type        = number
  value       = local.tls_port
}

output "replica_endpoints" {
  description = "Label of a replica to its host name, only for reads. AWS has no common address for all replicas. A mounted replica takes no connections."
  type        = map(string)
  value       = { for label, replica in aws_db_instance.replica : label => replica.address }
}

output "tenant_database_ids" {
  description = "Label of an Oracle tenant database to its ID, tdb-..., which never changes. Empty for other engines."
  type        = map(string)
  value       = { for label, database in aws_rds_tenant_database.this : label => database.tenant_database_resource_id }
}

output "proxy" {
  description = "The proxy, null when it is off. endpoint goes to the app, port to network/security-group, user_connect_policy_json[user] to inline_policies of security/iam/role. These policies are for the proxy; connect_policy_json of this module is for the database itself."
  type = object({
    id                       = string
    arn                      = string
    resource_id              = string
    endpoint                 = string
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
    port                     = module.proxy[0].port
    role_arn                 = module.proxy[0].role_arn
    connect_policy_json      = module.proxy[0].connect_policy_json
    user_connect_policy_json = module.proxy[0].user_connect_policy_json
    alarm_arns               = module.proxy[0].alarm_arns
  }
}

output "connect_policy_json" {
  description = "IAM policy to log in as one of iam_users, on the database and its replicas. For inline_policies of security/iam/role. null without iam_users or iam_login."
  type        = string
  value       = local.connect_policy_json
}

output "backup_copy_arn" {
  description = "ARN of the backups in the other Region, for restore.automated_backup_arn of this module there. null without backup_copy."
  type        = string
  value       = one(aws_db_instance_automated_backups_replication.this[*].id)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
