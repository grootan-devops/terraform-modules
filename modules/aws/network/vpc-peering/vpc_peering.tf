resource "aws_vpc_peering_connection" "this" {
  region        = var.requester.region
  vpc_id        = var.requester.vpc_id
  peer_vpc_id   = var.accepter.vpc_id
  peer_owner_id = local.accepter_account_id
  peer_region   = local.accepter_region
  tags          = local.tags
}

resource "aws_vpc_peering_connection_accepter" "this" {
  count = var.accepter.accept ? 1 : 0

  provider = aws.accepter

  region                    = var.accepter.region
  vpc_peering_connection_id = aws_vpc_peering_connection.this.id
  auto_accept               = true
  tags                      = local.tags
}

resource "aws_vpc_peering_connection_options" "requester" {
  count = var.accepter.accept || var.dns_resolution ? 1 : 0

  region                    = var.requester.region
  vpc_peering_connection_id = local.connection_id

  requester {
    allow_remote_vpc_dns_resolution = var.dns_resolution
  }

  lifecycle {
    precondition {
      condition     = var.accepter.accept || aws_vpc_peering_connection.this.accept_status == "active"
      error_message = "dns_resolution needs an accepted connection. The connection ${aws_vpc_peering_connection.this.id} is not active yet: its owner accepts it, then apply again."
    }
  }
}

resource "aws_vpc_peering_connection_options" "accepter" {
  count = var.accepter.accept ? 1 : 0

  provider = aws.accepter

  region                    = var.accepter.region
  vpc_peering_connection_id = local.connection_id

  accepter {
    allow_remote_vpc_dns_resolution = var.dns_resolution
  }
}
