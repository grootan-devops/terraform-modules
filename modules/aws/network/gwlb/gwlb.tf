# Subnets can never be removed from a GWLB. The provider plans a removal as an in-place update,
# and AWS rejects it at apply. A removal needs a planned replacement (see the README).
resource "aws_lb" "this" {
  name               = local.lb_name
  load_balancer_type = "gateway"
  subnets            = var.network.subnet_ids
  ip_address_type    = var.network.ip_address_type

  enable_cross_zone_load_balancing = var.ha.cross_zone_enabled
  enable_deletion_protection       = var.load_balancer.deletion_protection_enabled

  tags = local.tags

  # With one subnet per zone, the var.ha rule (at least 2 subnets when multi_az) also means at
  # least 2 zones, so no separate multi-AZ zone check is needed.
  lifecycle {
    precondition {
      condition     = length(distinct(data.aws_subnet.this[*].availability_zone)) == length(data.aws_subnet.this)
      error_message = "network.subnet_ids ${jsonencode(var.network.subnet_ids)} are in Availability Zones ${jsonencode(data.aws_subnet.this[*].availability_zone)}. Allowed: at most one subnet per Availability Zone."
    }
  }
}

# A warning, not a postcondition: the GWLB itself uses addresses, so a hard rule would fail every
# plan after creation in a small subnet.
check "subnet_free_ips" {
  assert {
    condition     = alltrue([for subnet in data.aws_subnet.this : subnet.available_ip_address_count >= 8])
    error_message = "Subnets ${jsonencode([for subnet in data.aws_subnet.this : subnet.id if subnet.available_ip_address_count < 8])} have fewer than 8 free IP addresses. AWS needs at least 8 free addresses per GWLB subnet when the load balancer is created; an existing GWLB uses one of them."
  }
}
