override_resource {
  target = aws_instance.app
  values = { id = "i-1123456789abcdef0", primary_network_interface_id = "eni-1123456789abcdef0" }
}
