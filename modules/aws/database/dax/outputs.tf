output "id" {
  description = "Name of the cluster, which is its ID in AWS."
  type        = string
  value       = aws_dax_cluster.this.id
}

output "arn" {
  description = "ARN of the cluster."
  type        = string
  value       = aws_dax_cluster.this.arn
}

output "endpoint" {
  description = "Address for the DAX client, with TLS: daxs://<host>. Pass it to the environment variables of the app, for example in compute/lambda or compute/ecs."
  type        = string
  value       = "daxs://${aws_dax_cluster.this.cluster_address}"
}

output "port" {
  description = "Port of the cluster, 9111 with TLS. Pass it to the rule of the cluster in network/security-group."
  type        = number
  value       = aws_dax_cluster.this.port
}

output "role_arn" {
  description = "Role that the cluster uses for DynamoDB. Pass it to the key policy of a table key in security/kms, or to a table policy that names each caller."
  type        = string
  value       = local.role_arn
}

output "reader_policy_json" {
  description = "IAM policy that reads through the cluster, from all its tables. For inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json["reader"]
}

output "writer_policy_json" {
  description = "IAM policy that writes through the cluster, to all its tables with read_write. It cannot read: use both policies for that. For inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json["writer"]
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
