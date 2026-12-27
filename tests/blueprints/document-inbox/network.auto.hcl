# The two lists of AWS have different IDs. One answer for both would look like the same rule twice.
override_data {
  target = data.aws_ec2_managed_prefix_list.storage["s3"]
  values = { id = "pl-0123456789abcdef1" }
}

override_data {
  target = data.aws_ec2_managed_prefix_list.storage["s3express"]
  values = { id = "pl-0123456789abcdef2" }
}
