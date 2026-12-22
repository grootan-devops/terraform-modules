# Rules for every module. The gate (tests/verify_modules.py) runs tflint with this file.
# The reason for each disabled rule is written next to it (docs/module-standard/07-verification-and-rollout.md).

config {
  # Each module is linted in its own directory, so a caller does not repeat its findings.
  call_module_type = "none"
}

plugin "terraform" {
  enabled = true
  preset  = "all"
}

plugin "aws" {
  enabled = true
  version = "0.50.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}

# Wants main.tf in every module. The standard names files after the service (file 08 section 8.8).
rule "terraform_standard_module_structure" {
  enabled = false
}
