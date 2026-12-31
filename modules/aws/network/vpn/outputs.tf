output "ids" {
  description = "ID of each VPN connection, by label."
  type        = map(string)
  value       = local.connection_ids
}

output "arns" {
  description = "ARN of each VPN connection, by label."
  type        = map(string)
  value       = local.connection_arns
}

output "attachment_ids" {
  description = "Attachment of each connection, by label. With a transit gateway, pass it to attachments[*].id of network/transit-gateway/hub, with type = vpn. With Cloud WAN, it is the attachment that the core network accepts. Empty with the other targets."
  type        = map(string)
  value = merge(
    { for key, attachment in data.aws_ec2_transit_gateway_vpn_attachment.this : key => attachment.id },
    { for key, attachment in aws_networkmanager_site_to_site_vpn_attachment.this : key => attachment.id },
  )
}

output "concentrator_attachment_id" {
  description = "The one attachment that all offices of a concentrator share. Pass it to attachments[*].id of network/transit-gateway/hub, with type = vpn-concentrator. Null with the other targets."
  type        = string
  value       = one(aws_vpn_concentrator.this[*].transit_gateway_attachment_id)
}

output "vpn_gateway_id" {
  description = "ID of the virtual private gateway, for a Direct Connect gateway that uses the same VPC. Null with the other targets."
  type        = string
  value       = one(aws_vpn_gateway_attachment.this[*].vpn_gateway_id)
}

output "alarm_arns" {
  description = "ARN of each alarm, by key. Pass one to a composite alarm."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
