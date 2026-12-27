mock_provider "aws" {
  mock_resource "aws_resourcegroups_group" {
    defaults = { arn = "arn:aws:resource-groups:eu-west-1:111122223333:group/mocked" }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "grp"
}

run "defaults" {
  command = plan

  assert {
    condition     = length(aws_resourcegroups_group.this) + length(aws_resourcegroups_resource.this) == 0 && length(output.group_arns) == 0
    error_message = "Nothing may exist by default."
  }
}

run "null_input" {
  command = plan

  variables {
    groups = null
    tags   = null
  }

  assert {
    condition     = length(aws_resourcegroups_group.this) == 0
    error_message = "null must behave as not set."
  }
}

run "by_tags" {
  command = apply

  variables {
    tags   = { Team = "ops", Name = "x" }
    groups = { app = { match_tags = { Application = ["orders"], Environment = ["prod", "staging"] } } }
  }

  assert {
    condition     = aws_resourcegroups_group.this["app"].name == "shop-dev-grp-app" && aws_resourcegroups_group.this["app"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-grp-app", ManagedBy = "Terraform", Team = "ops" }) && length(aws_resourcegroups_group.this["app"].configuration) == 0
    error_message = "The group must have its name and tags."
  }

  assert {
    condition     = aws_resourcegroups_group.this["app"].resource_query[0].type == "TAG_FILTERS_1_0" && aws_resourcegroups_group.this["app"].resource_query[0].query == jsonencode({ ResourceTypeFilters = ["AWS::AllSupported"], TagFilters = [{ Key = "Application", Values = ["orders"] }, { Key = "Environment", Values = ["prod", "staging"] }] })
    error_message = "Every tag must be in the query, for all types."
  }

  assert {
    condition     = output.group_names["app"] == "shop-dev-grp-app" && output.group_arns["app"] == "arn:aws:resource-groups:eu-west-1:111122223333:group/mocked"
    error_message = "Outputs must fit."
  }
}

run "some_types" {
  command = plan

  variables {
    groups = { app = { description = "Servers of orders", match_tags = { A = [] }, resource_types = ["AWS::S3::Bucket", "AWS::EC2::Instance"] } }
  }

  assert {
    condition     = jsondecode(aws_resourcegroups_group.this["app"].resource_query[0].query).ResourceTypeFilters == ["AWS::EC2::Instance", "AWS::S3::Bucket"] && aws_resourcegroups_group.this["app"].description == "Servers of orders" && length(jsondecode(aws_resourcegroups_group.this["app"].resource_query[0].query).TagFilters[0].Values) == 0
    error_message = "Only these types may be found."
  }
}

run "hosts" {
  command = apply

  variables {
    groups = { app = { configuration = { "AWS::EC2::HostManagement" = { auto-allocate-host = ["true"] }, "AWS::ResourceGroups::Generic" = { allowed-resource-types = ["AWS::EC2::Host"], deletion-protection = ["UNLESS_EMPTY"] } }, resource_arns = { one = "arn:aws:ec2:eu-west-1:111122223333:dedicated-host/h-1" } } }
  }

  assert {
    condition     = length(aws_resourcegroups_group.this["app"].resource_query) == 0 && jsonencode({ for item in aws_resourcegroups_group.this["app"].configuration : item.type => { for parameter in item.parameters : parameter.name => parameter.values } }) == jsonencode({ "AWS::EC2::HostManagement" = { auto-allocate-host = ["true"] }, "AWS::ResourceGroups::Generic" = { allowed-resource-types = ["AWS::EC2::Host"], deletion-protection = ["UNLESS_EMPTY"] } })
    error_message = "The configuration must be passed."
  }

  assert {
    condition     = aws_resourcegroups_resource.this["app/one"].resource_arn == "arn:aws:ec2:eu-west-1:111122223333:dedicated-host/h-1" && aws_resourcegroups_resource.this["app/one"].group_arn == output.group_arns["app"]
    error_message = "The host must be in the group."
  }
}

run "firewall" {
  command = plan

  variables {
    groups = { app = { match_tags = { Application = ["orders"] }, resource_types = ["AWS::EC2::Instance"], configuration = { "AWS::NetworkFirewall::RuleGroup" = {} } } }
  }

  assert {
    condition     = length(aws_resourcegroups_group.this["app"].resource_query) == 1 && one(aws_resourcegroups_group.this["app"].configuration).type == "AWS::NetworkFirewall::RuleGroup"
    error_message = "A group for Network Firewall needs both the tags and the configuration."
  }
}

run "null_fields" {
  command = plan

  variables {
    groups = { app = { description = null, match_tags = { A = ["b"] }, resource_types = null, configuration = null, resource_arns = null } }
  }

  assert {
    condition     = length(aws_resourcegroups_group.this["app"].configuration) == 0 && jsondecode(aws_resourcegroups_group.this["app"].resource_query[0].query).ResourceTypeFilters == ["AWS::AllSupported"]
    error_message = "null must behave as not set."
  }
}

run "limits" {
  command = plan

  variables {
    name   = join("", [for n in range(287) : "a"])
    groups = { abc = { description = join("", [for n in range(1024) : "a"]), match_tags = { for n in range(50) : "t${n}" => [for m in range(20) : "v"] } } }
  }

  assert {
    condition     = length(aws_resourcegroups_group.this["abc"].name) == 300 && length(aws_resourcegroups_group.this["abc"].tags["Name"]) == 256
    error_message = "The highest accepted values must work."
  }
}

run "rejects_application" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "rejects_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "rejects_name" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "rejects_long_name" {
  command = plan

  variables {
    application = "shop"
    environment = "dev"
    name        = join("", [for n in range(292) : "a"])
  }

  expect_failures = [var.name]
}

run "rejects_many_tags" {
  command = plan

  variables {
    tags = { for n in range(47) : "k${n}" => "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_tag_key" {
  command = plan

  variables {
    tags = { "a*b" = "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_aws_tag" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_group_key" {
  command = plan

  variables {
    groups = { "a b" = { match_tags = { A = ["b"] } } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_null" {
  command = plan

  variables {
    groups = { app = null }
  }

  expect_failures = [var.groups]
}

run "rejects_group_long_name" {
  command = plan

  variables {
    name   = join("", [for n in range(288) : "a"])
    groups = { abc = { match_tags = { A = ["b"] } } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_aws_name" {
  command = plan

  variables {
    application = "AWS-x"
    groups      = { app = { match_tags = { A = ["b"] } } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_empty" {
  command = plan

  variables {
    groups = { app = {} }
  }

  expect_failures = [var.groups]
}

run "rejects_group_tags_and_configuration" {
  command = plan

  variables {
    groups = { app = { match_tags = { A = ["b"] }, configuration = { "AWS::EC2::HostManagement" = {} } } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_firewall_without_tags" {
  command = plan

  variables {
    groups = { app = { configuration = { "AWS::NetworkFirewall::RuleGroup" = {} } } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_description" {
  command = plan

  variables {
    groups = { app = { match_tags = { A = ["b"] }, description = "a, b" } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_many_values" {
  command = plan

  variables {
    groups = { app = { match_tags = { A = [for n in range(21) : "v"] } } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_many_tags" {
  command = plan

  variables {
    groups = { app = { match_tags = { for n in range(51) : "t${n}" => [] } } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_type" {
  command = plan

  variables {
    groups = { app = { match_tags = { A = ["b"] }, resource_types = ["ec2"] } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_no_type" {
  command = plan

  variables {
    groups = { app = { match_tags = { A = ["b"] }, resource_types = [] } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_configuration" {
  command = plan

  variables {
    groups = { app = { configuration = { hosts = {} } } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_three_configurations" {
  command = plan

  variables {
    groups = { app = { configuration = { "AWS::A::B" = {}, "AWS::A::C" = {}, "AWS::A::D" = {} } } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_arns_with_tags" {
  command = plan

  variables {
    groups = { app = { match_tags = { A = ["b"] }, resource_arns = { a = "arn:aws:s3:::b" } } }
  }

  expect_failures = [var.groups]
}

run "rejects_group_arn" {
  command = plan

  variables {
    groups = { app = { configuration = { "AWS::EC2::HostManagement" = {} }, resource_arns = { a = "h-1" } } }
  }

  expect_failures = [var.groups]
}
