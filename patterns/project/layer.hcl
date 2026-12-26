include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "layer" {
  path = "${dirname(find_in_parent_folders("root.hcl"))}/layers/${basename(get_terragrunt_dir())}.hcl"
}
