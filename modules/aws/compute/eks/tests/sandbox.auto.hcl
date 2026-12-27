run "setup_surroundings" {
  override_resource {
    target = aws_ec2_managed_prefix_list.this
    values = { id = "pl-0a1b2c3d4e5f60711" }
  }
}
