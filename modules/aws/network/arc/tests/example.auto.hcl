override_data {
  target = module.recovery.data.aws_arcregionswitch_route53_health_checks.this
  values = { health_checks = [{ health_check_id = "0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f", record_name = "shop.example.com.", region = "eu-west-1" }, { health_check_id = "1a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f", record_name = "shop.example.com.", region = "us-east-1" }] }
}
