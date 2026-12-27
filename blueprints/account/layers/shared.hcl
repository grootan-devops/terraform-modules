locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//shared"
}

inputs = {
  domain_name              = local.env.main_region ? local.env.domain_name : null
  images                   = local.env.images
  image_reader_account_ids = local.env.image_reader_account_ids
  pipelines                = local.env.main_region ? local.env.pipelines : {}
  outside_programs         = local.env.main_region ? local.env.outside_programs : {}
  licenses                 = local.env.licenses
}
