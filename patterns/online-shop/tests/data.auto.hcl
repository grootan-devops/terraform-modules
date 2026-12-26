override_resource {
  target = module.events.aws_cloudcontrolapi_resource.subscriber["invoices"]
  values = { id = "arn:aws:events:eu-west-1:111122223333:event-busv2/gate/0123456789abcdef/subscriber/1123456789abcdef" }
}

override_resource {
  target = module.events.aws_cloudcontrolapi_resource.subscriber["lake"]
  values = { id = "arn:aws:events:eu-west-1:111122223333:event-busv2/gate/0123456789abcdef/subscriber/2123456789abcdef" }
}
