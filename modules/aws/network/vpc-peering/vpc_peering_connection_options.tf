# Each account sets its own side's options once the peering is active (AWS requires this when the
# accounts differ). Both resources are always created so the setting is explicit and a change from
# true to false is applied: destroying this resource does not reset the option in AWS.
resource "aws_vpc_peering_connection_options" "requester" {
  vpc_peering_connection_id = aws_vpc_peering_connection_accepter.this.id

  requester {
    allow_remote_vpc_dns_resolution = var.dns_resolution.requester
  }
}

resource "aws_vpc_peering_connection_options" "accepter" {
  provider = aws.accepter

  vpc_peering_connection_id = aws_vpc_peering_connection_accepter.this.id

  accepter {
    allow_remote_vpc_dns_resolution = var.dns_resolution.accepter
  }
}
