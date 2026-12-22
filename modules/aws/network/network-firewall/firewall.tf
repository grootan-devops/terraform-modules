resource "aws_networkfirewall_firewall" "this" {
  name                              = local.rendered_name
  description                       = var.firewall.description
  vpc_id                            = var.firewall.vpc_id
  firewall_policy_arn               = aws_networkfirewall_firewall_policy.this.arn
  delete_protection                 = var.firewall.delete_protection
  subnet_change_protection          = var.firewall.subnet_change_protection
  firewall_policy_change_protection = var.firewall.firewall_policy_change_protection
  enabled_analysis_types            = var.firewall.enabled_analysis_types

  encryption_configuration {
    type   = "CUSTOMER_KMS"
    key_id = data.aws_kms_key.this.arn
  }

  dynamic "subnet_mapping" {
    for_each = var.firewall.subnet_mappings

    content {
      subnet_id       = subnet_mapping.value.subnet_id
      ip_address_type = subnet_mapping.value.ip_address_type
    }
  }

  tags = local.tags

  lifecycle {
    precondition {
      condition     = length(distinct([for s in values(data.aws_subnet.this) : s.availability_zone])) == length(data.aws_subnet.this)
      error_message = "firewall.subnet_mappings must use one subnet per Availability Zone. Got AZs: ${join(", ", [for k, s in data.aws_subnet.this : "${k}=${s.availability_zone}"])}."
    }
  }
}
