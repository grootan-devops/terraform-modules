resource "aws_ram_sharing_with_organization" "this" {
  count = var.enable_organization_sharing ? 1 : 0
}
