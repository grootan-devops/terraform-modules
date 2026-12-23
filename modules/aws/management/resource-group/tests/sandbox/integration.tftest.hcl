provider "aws" {}

variables {
  application = "group-sbx"
  environment = "dev"
  name        = "test"
}

run "groups" {
  variables {
    groups = {
      app     = { description = "Sandbox test", match_tags = { Application = ["group-sbx"], Environment = ["dev", "staging"] } }
      servers = { match_tags = { Application = [] }, resource_types = ["AWS::EC2::Instance", "AWS::RDS::DBInstance"] }

      hosts = {
        configuration = {
          "AWS::EC2::HostManagement"     = { any-host-based-license-configuration = ["true"] }
          "AWS::ResourceGroups::Generic" = { allowed-resource-types = ["AWS::EC2::Host"], deletion-protection = ["UNLESS_EMPTY"] }
        }
      }
    }
  }

  assert {
    condition     = alltrue([for key in ["app", "servers", "hosts"] : can(regex(":resource-groups:.*:group/group-sbx-dev-test-${key}", output.group_arns[key]))])
    error_message = "AWS must accept the queries and the configuration."
  }
}
