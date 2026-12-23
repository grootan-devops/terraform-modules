resource "aws_vpc_endpoint_service" "this" {
  acceptance_required        = var.acceptance_required
  network_load_balancer_arns = local.network ? values(var.network_load_balancer_arns) : null
  gateway_load_balancer_arns = local.network ? null : values(var.gateway_load_balancer_arns)
  private_dns_name           = var.private_dns == null ? null : var.private_dns.name
  supported_ip_address_types = var.supported_ip_address_types
  supported_regions          = length(var.supported_regions) > 0 ? setunion(var.supported_regions, [data.aws_region.current.region]) : null

  tags = local.tags
}

resource "aws_vpc_endpoint_service_allowed_principal" "this" {
  for_each = local.principals

  vpc_endpoint_service_id = aws_vpc_endpoint_service.this.id
  principal_arn           = each.value
}

resource "aws_vpc_endpoint_connection_accepter" "this" {
  for_each = var.accept_connections

  vpc_endpoint_service_id = aws_vpc_endpoint_service.this.id
  vpc_endpoint_id         = each.value
}

resource "aws_vpc_endpoint_service_private_dns_verification" "this" {
  count = try(var.private_dns.verify, false) ? 1 : 0

  service_id            = aws_vpc_endpoint_service.this.id
  wait_for_verification = var.private_dns.wait_for_verification
}

resource "aws_vpc_endpoint_connection_notification" "this" {
  count = var.notifications == null ? 0 : 1

  vpc_endpoint_service_id     = aws_vpc_endpoint_service.this.id
  connection_notification_arn = var.notifications.sns_topic_arn
  connection_events           = var.notifications.events
}
