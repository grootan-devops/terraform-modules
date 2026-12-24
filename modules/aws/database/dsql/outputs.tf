output "id" {
  description = "ID of the cluster, 26 characters, which AWS chooses."
  type        = string
  value       = aws_dsql_cluster.this.identifier
}

output "arn" {
  description = "ARN of the cluster. Pass it to peer of the call for the other Region, or to observability/cloudwatch/export for audit logs. It is known before both clusters are connected."
  type        = string
  value       = aws_dsql_cluster.this.arn
}

output "endpoint" {
  description = "Public host name, for apps outside of a VPC, with public_access = true. Pass it to the environment variables of the app."
  type        = string
  value       = "${aws_dsql_cluster.this.identifier}.dsql.${data.aws_region.current.region}.on.aws"
  depends_on  = [aws_dsql_cluster_peering.this, aws_dsql_cluster_policy.this]
}

output "private_endpoint" {
  description = "Host name for apps in a VPC that has a VPC endpoint with private DNS for this cluster. Pass it to the environment variables of the app."
  type        = string
  value       = "${aws_dsql_cluster.this.identifier}.${element(split(".", aws_dsql_cluster.this.vpc_endpoint_service_name), length(split(".", aws_dsql_cluster.this.vpc_endpoint_service_name)) - 1)}.${data.aws_region.current.region}.on.aws"
  depends_on  = [aws_dsql_cluster_peering.this, aws_dsql_cluster_policy.this]
}

output "port" {
  description = "Port of the cluster, always 5432. Pass it to the rules in network/security-group."
  type        = number
  value       = 5432
}

output "vpc_endpoint_service_name" {
  description = "Name of the service for the VPC endpoint of this cluster. Pass it to service_name in network/vpc-endpoint."
  type        = string
  value       = aws_dsql_cluster.this.vpc_endpoint_service_name
}

output "connect_policy_json" {
  description = "IAM policy to connect as a normal database user, never as admin. For inline_policies of security/iam/role."
  type        = string
  value       = local.connect_policy_json["user"]
}

output "admin_connect_policy_json" {
  description = "IAM policy to connect as admin, who may do everything in the database. Only for the role that makes tables and users. For inline_policies of security/iam/role."
  type        = string
  value       = local.connect_policy_json["admin"]
}

output "role_arn" {
  description = "Role that writes the changes to Kinesis. Pass it to the policy of the Kinesis stream or of its key, when that policy names each writer. Null without streams."
  type        = string
  value       = length(var.streams) > 0 ? local.role_arn : null
}

output "stream_arns" {
  description = "Label to ARN of each entry in streams."
  type        = map(string)
  value       = { for label, stream in aws_dsql_stream.this : label => stream.arn }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
