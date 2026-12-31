run "copy" {
  override_resource {
    target = aws_cloudcontrolapi_resource.zero_etl
    values = { id = "arn:aws:glue:eu-west-1:111122223333:integration:0a1b2c3d|glue-sbx-dev-copy-raw-items", properties = "{\"Status\":\"ACTIVE\"}" }
  }
}
