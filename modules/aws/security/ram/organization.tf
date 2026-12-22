# Account-wide singleton. Apply only from the organization's management account.
resource "aws_ram_sharing_with_organization" "this" {
  for_each = var.organization.enable_sharing ? toset(["enabled"]) : toset([])
}
