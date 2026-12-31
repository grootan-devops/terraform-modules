override_resource {
  target = module.orders_ireland.aws_cloudwatch_event_bus.this
  values = { arn = "arn:aws:events:eu-west-1:111122223333:event-bus/shop-prod-orders", name = "shop-prod-orders" }
}
