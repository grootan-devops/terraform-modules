override_resource {
  target = aws_cloudcontrolapi_resource.subscriber["queue"]
  values = { id = "arn:aws:events:us-east-1:111122223333:subscriber/sandbox/queue" }
}

override_resource {
  target = aws_cloudcontrolapi_resource.subscriber["call"]
  values = { id = "arn:aws:events:us-east-1:111122223333:subscriber/sandbox/call" }
}
