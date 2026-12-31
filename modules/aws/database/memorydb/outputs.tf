output "id" {
  description = "Name of the cluster, which is its ID in AWS."
  type        = string
  value       = local.cluster.id
}

output "arn" {
  description = "ARN of the cluster."
  type        = string
  value       = local.cluster.arn
}

output "endpoint" {
  description = "Address of the cluster, for a client in cluster mode with TLS. There is one for reads and writes. Pass it to the environment variables of the app, for example in compute/lambda or compute/ecs."
  type        = string
  value       = local.cluster.cluster_endpoint[0].address
}

output "port" {
  description = "Port of the cluster, 6379. Pass it to the rule of the cluster in network/security-group."
  type        = number
  value       = local.cluster.cluster_endpoint[0].port
}

output "connect_policy_json" {
  description = "IAM policy that may log in to this cluster as one user, by the label in users. For inline_policies of security/iam/role."
  type        = map(string)
  value       = local.connect_policies
}

output "user_names" {
  description = "Label in users to the name for the login. Pass it to the environment variables of the app."
  type        = map(string)
  value       = { for label, user in aws_memorydb_user.this : label => user.user_name }
}

output "global_id" {
  description = "Name of the multi-Region cluster in AWS, with the letters that AWS puts in front. Pass it to global.id of this module in another Region. Null without global."
  type        = string
  value       = local.global_id
  depends_on  = [aws_memorydb_cluster.member]
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
