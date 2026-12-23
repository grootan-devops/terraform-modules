output "id" {
  description = "ID of the transit gateway. Pass it to transit_gateway_id of network/transit-gateway/vpc-attachment, network/vpn and network/client-vpn."
  type        = string
  value       = aws_ec2_transit_gateway.this.id
}

output "arn" {
  description = "ARN of the transit gateway. Pass it to shares[*].resource_arns of security/ram."
  type        = string
  value       = aws_ec2_transit_gateway.this.arn
}

output "asn" {
  description = "BGP number of the AWS side."
  type        = number
  value       = aws_ec2_transit_gateway.this.amazon_side_asn
}

output "route_table_ids" {
  description = "ID of each route table, by name."
  type        = map(string)
  value       = { for key, route_table in aws_ec2_transit_gateway_route_table.this : key => route_table.id }
}

output "peering_attachment_ids" {
  description = "Attachment ID of each entry of peerings, by label. Pass it to attachments[*].id of the other hub."
  type        = map(string)
  value       = { for key, peering in aws_ec2_transit_gateway_peering_attachment.this : key => peering.id }
}

output "accepted_attachment_ids" {
  description = "Attachment ID of each entry of attachments with accept = true, by label, once it is accepted. Pass it to attachments[*].id of the hub that asked for the peering."
  type        = map(string)
  value       = { for key, attachment in var.attachments : key => local.attachment_ids[key] if attachment.accept }
}

output "alarm_arns" {
  description = "ARN of each alarm, by key. Pass one to a composite alarm."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
