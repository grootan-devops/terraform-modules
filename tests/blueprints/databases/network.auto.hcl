# Two prefix lists in one group: with the same invented ID, two rules would be the same.
override_data {
  target = data.aws_ec2_managed_prefix_list.gateway["s3"]
  values = { id = "pl-0123456789abcdef0" }
}

override_data {
  target = data.aws_ec2_managed_prefix_list.gateway["dynamodb"]
  values = { id = "pl-0123456789abcdef1" }
}
