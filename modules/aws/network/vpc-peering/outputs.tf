output "id" {
  description = "VPC peering connection ID (the peering_connection_id)."
  value       = aws_vpc_peering_connection.this.id
}

output "name" {
  description = "Rendered name <application>-<environment>-<name> (the Name tag)."
  value       = local.rendered_name
}

output "accept_status" {
  description = "Acceptance status of the peering connection from the accepter side (for example active)."
  value       = aws_vpc_peering_connection_accepter.this.accept_status
}
