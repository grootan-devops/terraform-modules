output "id" {
  description = "ID of the Client VPN endpoint. The AWS CLI needs it to export the client file."
  type        = string
  value       = aws_ec2_client_vpn_endpoint.this.id
}

output "arn" {
  description = "ARN of the Client VPN endpoint. Use it in IAM policies for who may export the client file or end connections."
  type        = string
  value       = aws_ec2_client_vpn_endpoint.this.arn
}

output "dns_name" {
  description = "DNS name that clients connect to. It is in the client file."
  type        = string
  value       = aws_ec2_client_vpn_endpoint.this.dns_name
}

output "self_service_portal_url" {
  description = "Web page where people download the client and their client file. Null when self_service_portal is off."
  type        = string
  value       = var.self_service_portal ? aws_ec2_client_vpn_endpoint.this.self_service_portal_url : null
}

output "transit_gateway_attachment_id" {
  description = "Attachment on the transit gateway. Pass it to attachments[*].id of network/transit-gateway/hub, with type client-vpn. Null with vpc."
  type        = string
  value       = var.transit_gateway == null ? null : aws_ec2_client_vpn_endpoint.this.transit_gateway_configuration[0].transit_gateway_attachment_id
}

output "alarm_arns" {
  description = "ARN of each alarm, by key. Pass one to a composite alarm."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
