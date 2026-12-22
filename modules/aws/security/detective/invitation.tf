resource "aws_detective_invitation_accepter" "this" {
  count = var.invitation.accept ? 1 : 0

  graph_arn = var.invitation.graph_arn
}
