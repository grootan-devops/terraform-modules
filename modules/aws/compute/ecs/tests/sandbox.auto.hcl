run "servers" {
  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = true }
  }
}
