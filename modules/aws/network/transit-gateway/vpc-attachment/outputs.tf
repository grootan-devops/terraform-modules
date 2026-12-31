output "id" {
  description = "ID of the attachment. Pass it to attachments[*].id of network/transit-gateway/hub."
  type        = string
  value       = aws_ec2_transit_gateway_vpc_attachment.this.id
}

output "arn" {
  description = "ARN of the attachment."
  type        = string
  value       = aws_ec2_transit_gateway_vpc_attachment.this.arn
}
