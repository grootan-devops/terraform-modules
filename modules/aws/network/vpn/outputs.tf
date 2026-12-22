output "id" {
  description = "VPN connection ID (the vpn_connection_id)."
  value       = aws_vpn_connection.this.id
}

output "arn" {
  description = "VPN connection ARN."
  value       = aws_vpn_connection.this.arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name> (the Name tag)."
  value       = local.rendered_name
}

output "customer_gateway_id" {
  description = "Customer gateway ID."
  value       = aws_customer_gateway.this.id
}

output "transit_gateway_attachment_id" {
  description = "Transit gateway attachment ID of the VPN, or null when the target is a VPC."
  value       = aws_vpn_connection.this.transit_gateway_attachment_id
}

output "vpn_gateway_id" {
  description = "Virtual private gateway ID created for a VPC target, or null for a transit gateway target."
  value       = one([for gateway in aws_vpn_gateway.this : gateway.id])
}

output "tunnel_outside_ips" {
  description = "Public IP addresses of the two AWS VPN endpoints (tunnel 1, tunnel 2)."
  value       = [aws_vpn_connection.this.tunnel1_address, aws_vpn_connection.this.tunnel2_address]
}
