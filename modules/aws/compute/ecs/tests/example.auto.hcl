override_resource {
  target = module.load_balancer.aws_lb_target_group.this["web_a"]
  values = { arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/web-a/0123456789abcdef" }
}

override_resource {
  target = module.load_balancer.aws_lb_target_group.this["web_b"]
  values = { arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/web-b/1123456789abcdef" }
}

override_resource {
  target = module.load_balancer.aws_lb_listener_rule.ecs_release["https/web"]
  values = { arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:listener-rule/app/web/0123456789abcdef/0123456789abcdef/0123456789abcdef" }
}

override_resource {
  target = module.load_balancer.aws_lb_listener_rule.ecs_release["https/test"]
  values = { arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:listener-rule/app/web/0123456789abcdef/0123456789abcdef/1123456789abcdef" }
}
