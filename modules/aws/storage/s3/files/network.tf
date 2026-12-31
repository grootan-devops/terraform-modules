resource "terraform_data" "ip_type" {
  input = var.ip_type
}

resource "aws_s3files_mount_target" "this" {
  for_each = var.subnets

  file_system_id  = aws_s3files_file_system.this.id
  subnet_id       = each.value
  security_groups = var.security_group_ids
  ip_address_type = { ipv4 = "IPV4_ONLY", ipv6 = "IPV6_ONLY", dualstack = "DUAL_STACK" }[var.ip_type]

  lifecycle {
    replace_triggered_by = [terraform_data.ip_type]
  }
}
