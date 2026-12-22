resource "aws_vpc_peering_connection_accepter" "this" {
  provider = aws.accepter

  vpc_peering_connection_id = aws_vpc_peering_connection.this.id
  auto_accept               = true

  tags = local.tags

  lifecycle {
    # Alias checks: the aws.accepter provider must target accepter.region and the accepter account.
    # A wrong alias fails at plan, before the request is created.
    precondition {
      condition     = data.aws_region.accepter.region == var.accepter.region
      error_message = "The aws.accepter provider targets ${data.aws_region.accepter.region} but accepter.region is ${var.accepter.region}. Configure the aws.accepter alias for accepter.region."
    }
    precondition {
      condition     = data.aws_caller_identity.accepter.account_id == local.accepter_account_id
      error_message = "The aws.accepter provider authenticates to account ${data.aws_caller_identity.accepter.account_id} but the accepter VPC is in account ${local.accepter_account_id} (accepter.account_id, or the requester's account when null). Configure the aws.accepter alias with credentials for the accepter account."
    }
  }
}
