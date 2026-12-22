resource "aws_vpc_peering_connection" "this" {
  vpc_id        = var.requester.vpc_id
  peer_vpc_id   = var.accepter.vpc_id
  peer_owner_id = local.cross_account ? local.accepter_account_id : null
  peer_region   = local.cross_region ? var.accepter.region : null
  auto_accept   = false

  tags = local.tags

  lifecycle {
    precondition {
      condition     = !local.cidr_overlap
      error_message = "requester.cidr_block ${var.requester.cidr_block} overlaps accepter.cidr_block ${var.accepter.cidr_block}. A peering needs non-overlapping CIDRs."
    }
  }
}
