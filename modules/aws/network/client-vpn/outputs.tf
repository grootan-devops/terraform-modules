output "id" {
  description = "Client VPN endpoint ID (the endpoint_id)."
  value       = aws_ec2_client_vpn_endpoint.this.id
}

output "arn" {
  description = "Client VPN endpoint ARN."
  value       = aws_ec2_client_vpn_endpoint.this.arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name> (the Name tag)."
  value       = local.rendered_name
}

output "dns_name" {
  description = "DNS name clients connect to."
  value       = aws_ec2_client_vpn_endpoint.this.dns_name
}

output "log_group_name" {
  description = "CloudWatch log group that receives the connection logs."
  value       = aws_cloudwatch_log_group.this.name
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}
