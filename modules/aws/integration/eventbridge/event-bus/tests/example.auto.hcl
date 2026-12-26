override_resource {
  target = module.orders_bus.aws_cloudcontrolapi_resource.subscriber["billing"]
  values = { id = "arn:aws:events:us-east-1:111122223333:subscriber/shop-prod-orders/billing" }
}

override_resource {
  target = module.partner_subscribers.aws_cloudcontrolapi_resource.subscriber
  values = { id = "arn:aws:events:us-east-1:444455556666:subscriber/shop-prod-orders/partner" }
}
