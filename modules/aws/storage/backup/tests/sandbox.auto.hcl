run "legal_hold" {
  override_resource {
    target = aws_cloudcontrolapi_resource.legal_hold
    values = { id = "arn:aws:backup:eu-west-1:111122223333:legal-hold:0a1b2c3d", properties = "{\"Status\":\"ACTIVE\"}" }
  }
}
