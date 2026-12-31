override_resource {
  target = module.firewall_load_balancer.aws_lb.this
  values = { arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/gwy/firewall/0123456789abcdef" }
}

override_resource {
  target = module.certificate.aws_acm_certificate.this
  values = { arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f", domain_validation_options = [{ domain_name = "shop.example.com", resource_record_name = "_a.shop.example.com", resource_record_type = "CNAME", resource_record_value = "_b.acm-validations.aws" }] }
}

override_resource {
  target = module.staff.aws_cloudformation_stack.client
  values = { outputs = { Id = "0123456789abcdefghijklmnop" } }
}
