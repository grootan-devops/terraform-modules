run "setup_sensor" {
  override_resource {
    target = aws_instance.this
    values = { id = "i-0123456789abcdef1", primary_network_interface_id = "eni-0123456789abcdef1" }
  }
}
