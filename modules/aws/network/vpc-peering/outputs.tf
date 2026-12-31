output "id" {
  description = "ID of the peering connection, pcx-... Give it to the owner of the other side when accept is false."
  type        = string
  value       = local.connection_id
}

output "arn" {
  description = "ARN of the peering connection in the account and Region of the requester, for IAM policies."
  type        = string
  value       = "arn:${data.aws_partition.current.partition}:ec2:${data.aws_region.requester.region}:${data.aws_caller_identity.requester.account_id}:vpc-peering-connection/${local.connection_id}"
}
