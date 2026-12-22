resource "aws_vpc_endpoint_service" "this" {
  count = var.endpoint_service.create ? 1 : 0

  acceptance_required        = var.endpoint_service.acceptance_required
  gateway_load_balancer_arns = [aws_lb.this.arn]
  supported_ip_address_types = var.endpoint_service.supported_ip_address_types

  tags = local.tags
}
