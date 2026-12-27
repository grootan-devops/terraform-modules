override_resource {
  target = module.alarms.aws_cloudcontrolapi_resource.log_alarm
  values = { properties = "{\"Arn\":\"arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-prod-api-log\"}" }
}
