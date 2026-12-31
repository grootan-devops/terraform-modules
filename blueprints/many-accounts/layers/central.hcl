locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  root    = dirname(find_in_parent_folders("root.hcl"))
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//central"
}

dependency "watch" {
  # Another account: the files go to the security account.
  config_path = "${local.root}/envs/security/watch"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    archive = { bucket_name = "trail", trail_key_arn = "arn:aws:kms:${local.env.region}:${local.project.account_ids.security}:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  }
}

inputs = {
  archive            = dependency.watch.outputs.archive
  network_account_id = local.project.account_ids.network
}
