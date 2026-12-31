override_data {
  target = data.aws_kms_key.signing
  values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", key_spec = "ECC_NIST_P256", key_usage = "SIGN_VERIFY", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", multi_region = false, aws_account_id = "111122223333" }
}

run "private_health_check" {
  override_data {
    target = data.aws_subnet.source["test/0"]
    values = { availability_zone_id = "euw1-az1", vpc_id = "vpc-0a1b2c3d" }
  }

  override_data {
    target = data.aws_subnet.source["test/1"]
    values = { availability_zone_id = "euw1-az2", vpc_id = "vpc-0a1b2c3d" }
  }

  override_data {
    target = data.aws_subnet.source["test/2"]
    values = { availability_zone_id = "euw1-az3", vpc_id = "vpc-0a1b2c3d" }
  }
}

run "setup_source_vpc" {
  override_resource {
    target = aws_subnet.this["data/eu-west-1a"]
    values = { id = "subnet-0a1b2c3d4e5f60001" }
  }

  override_resource {
    target = aws_subnet.this["data/eu-west-1b"]
    values = { id = "subnet-0a1b2c3d4e5f60002" }
  }

  override_resource {
    target = aws_subnet.this["data/eu-west-1c"]
    values = { id = "subnet-0a1b2c3d4e5f60003" }
  }
}
