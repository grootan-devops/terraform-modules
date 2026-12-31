resource "aws_security_group" "this" {
  name_prefix = "${local.rendered_name}-"
  description = coalesce(var.description, local.rendered_name)
  vpc_id      = var.vpc_id
  tags        = local.tags

  lifecycle {
    create_before_destroy = true
  }
}
