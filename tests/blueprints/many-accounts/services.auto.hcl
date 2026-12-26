override_resource {
  target = module.endpoints.aws_vpc_endpoint.this["ecr-api"]
  values = {
    id  = "vpce-1123456789abcdef0"
    arn = "arn:aws:ec2:eu-west-1:222233334444:vpc-endpoint/vpce-1123456789abcdef0"
  }
}

override_resource {
  target = module.endpoints.aws_vpc_endpoint.this["ecr-dkr"]
  values = {
    id  = "vpce-2123456789abcdef0"
    arn = "arn:aws:ec2:eu-west-1:222233334444:vpc-endpoint/vpce-2123456789abcdef0"
  }
}

override_resource {
  target = module.endpoints.aws_vpc_endpoint.this["logs"]
  values = {
    id  = "vpce-3123456789abcdef0"
    arn = "arn:aws:ec2:eu-west-1:222233334444:vpc-endpoint/vpce-3123456789abcdef0"
  }
}

override_resource {
  target = module.endpoints.aws_vpc_endpoint.this["secretsmanager"]
  values = {
    id  = "vpce-4123456789abcdef0"
    arn = "arn:aws:ec2:eu-west-1:222233334444:vpc-endpoint/vpce-4123456789abcdef0"
  }
}

override_resource {
  target = module.endpoints.aws_vpc_endpoint.this["sts"]
  values = {
    id  = "vpce-5123456789abcdef0"
    arn = "arn:aws:ec2:eu-west-1:222233334444:vpc-endpoint/vpce-5123456789abcdef0"
  }
}
