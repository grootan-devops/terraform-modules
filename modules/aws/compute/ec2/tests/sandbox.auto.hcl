run "setup_snapshot" {
  override_resource {
    target = aws_ebs_snapshot.this
    values = { id = "snap-0a1b2c3d4e5f60711" }
  }
}

run "enclaves_and_license" {
  override_data {
    target = data.aws_ec2_instance_type.this
    values = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"], valid_cores = [1, 2], valid_threads_per_core = [1], supported_cpu_features = [], nitro_enclaves_support = "supported", bandwidth_weightings = ["default", "ebs-1", "vpc-1"] }
  }
}

run "nested_virtualization" {
  override_data {
    target = data.aws_ami.this
    values = { architecture = "x86_64", block_device_mappings = [], id = "ami-0123456789abcdef0", image_id = "ami-0123456789abcdef0", platform_details = "Linux/UNIX", root_device_name = "/dev/xvda", root_device_type = "ebs", state = "available" }
  }

  override_data {
    target = data.aws_ec2_instance_type.this
    values = { supported_architectures = ["x86_64"], supported_usages_classes = ["on-demand", "spot"], valid_cores = [1], valid_threads_per_core = [1, 2], supported_cpu_features = ["nested-virtualization"], nitro_enclaves_support = "unsupported", bandwidth_weightings = ["default", "ebs-1", "vpc-1"] }
  }
}
