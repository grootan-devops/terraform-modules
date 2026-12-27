override_data {
  target = module.public_zone.data.aws_kms_key.signing
  values = { key_manager = "CUSTOMER", key_state = "Enabled", enabled = true, aws_account_id = "111122223333", key_spec = "ECC_NIST_P256", key_usage = "SIGN_VERIFY", multi_region = false, arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
}

override_data {
  target = module.private_zone.data.aws_subnet.source["main/0"]
  values = { availability_zone_id = "euw1-az1", vpc_id = "vpc-0a1b2c3d" }
}

override_data {
  target = module.private_zone.data.aws_subnet.source["main/1"]
  values = { availability_zone_id = "euw1-az2", vpc_id = "vpc-0a1b2c3d" }
}

override_data {
  target = module.private_zone.data.aws_subnet.source["main/2"]
  values = { availability_zone_id = "euw1-az3", vpc_id = "vpc-0a1b2c3d" }
}
