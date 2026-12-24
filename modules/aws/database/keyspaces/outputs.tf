output "id" {
  description = "Name of the keyspace, for your app, and for keyspace_name of another call that adds tables."
  type        = string
  value       = var.create_keyspace ? aws_keyspaces_keyspace.this[0].name : local.keyspace_name
}

output "arn" {
  description = "ARN of the keyspace, also when another call owns it."
  type        = string
  value       = var.create_keyspace ? aws_keyspaces_keyspace.this[0].arn : "${local.arn_prefixes[data.aws_region.current.region]}/${local.keyspace_name}/"
}

output "table_arns" {
  description = "Table name to ARN, for own IAM policies. Empty without tables."
  type        = map(string)
  value       = local.table_arns
}

output "replica_arns" {
  description = "Region to the ARN of the keyspace there. Empty without replica_regions."
  type        = map(string)
  value       = { for region in var.replica_regions : region => "${local.arn_prefixes[region]}/${local.keyspace_name}/" }
}

output "replica_table_arns" {
  description = "Region to table name to the ARN of the table there. Empty without replica_regions."
  type        = map(map(string))
  value       = local.replica_table_arns
}

output "reader_policy_json" {
  description = "IAM policy that reads the tables of this call, here and in the replica Regions, and the system tables that every client needs, with kms:Decrypt on your key. For inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json["reader"]
}

output "writer_policy_json" {
  description = "IAM policy that reads, writes and deletes rows in the tables of this call, otherwise the same as reader_policy_json. It cannot change or delete a table. For inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json["writer"]
}

output "alarm_arns" {
  description = "Alarm key <table>_<alarm> to ARN, for a composite alarm. Empty without alarms."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
