override_data {
  target = module.simulation.data.aws_ec2_instance_type.this
  values = { supported_architectures = ["arm64", "x86_64"], supported_usages_classes = ["on-demand", "spot"], valid_cores = [2, 4, 6, 8], valid_threads_per_core = [1, 2], supported_cpu_features = ["nested-virtualization"], nitro_enclaves_support = "supported", bandwidth_weightings = ["default", "ebs-1", "vpc-1"] }
}

override_data {
  target = module.signing.data.aws_ec2_instance_type.this
  values = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"], nitro_enclaves_support = "supported" }
}

override_resource {
  target = module.simulation.aws_placement_group.this
  values = { arn = "arn:aws:ec2:eu-west-1:111122223333:placement-group/shop-prod-simulation" }
}
