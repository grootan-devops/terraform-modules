# Unit tests with a mocked AWS provider. No AWS call is made.
#
# Baseline items with nothing to assert in this module (spec section 10):
#   B6 kms_key: the module has no kms_key_arn input (no Detective resource takes a key).
#   B8 alarms: the module creates no alarm.
#   B9 role: the module creates no role (Detective uses service-linked roles).
# Terraform test cannot assert that a variable or resource type is absent, so these are stated
# in the README and checked by review, not here.

mock_provider "aws" {
  mock_resource "aws_detective_graph" {
    defaults = {
      graph_arn = "arn:aws:detective:eu-west-1:111122223333:graph:0123456789abcdef0123456789abcdef"
    }
  }

  mock_resource "aws_detective_member" {
    defaults = {
      status = "INVITED"
    }
  }
}

variables {
  application = "security"
  environment = "dev"
  name        = "detective"
}

# B1: nothing is created by default.
run "defaults" {
  command = plan

  assert {
    condition     = length(aws_detective_graph.this) == 0 && length(aws_detective_member.this) == 0 && length(aws_detective_invitation_accepter.this) == 0
    error_message = "No graph, member or invitation may be planned by default."
  }

  assert {
    condition     = length(aws_detective_organization_admin_account.this) == 0 && length(aws_detective_organization_configuration.this) == 0
    error_message = "No organization resource may be planned by default."
  }

  assert {
    condition     = output.id == null && output.arn == null && output.graph_arn == null
    error_message = "Graph outputs must be null by default."
  }

  assert {
    condition     = output.name == "security-dev-detective" && output.member_statuses == {} && output.invitation_accepted == false
    error_message = "name must be the rendered name; member_statuses empty; invitation_accepted false."
  }

  assert {
    condition     = output.organization_admin_account_id == null && output.organization_auto_enable == null
    error_message = "Organization outputs must be null by default."
  }
}

# B1: the graph carries the four mandatory tags.
run "defaults_graph_tags" {
  command = plan

  variables {
    graph = { create = true }
  }

  assert {
    condition = aws_detective_graph.this[0].tags == tomap({
      Application = "security"
      Environment = "dev"
      Name        = "security-dev-detective"
      ManagedBy   = "Terraform"
    })
    error_message = "The graph must carry exactly the four mandatory tags."
  }
}

# B2: caller tags are kept.
run "caller_tags" {
  command = plan

  variables {
    graph = { create = true }
    tags  = { CostCentre = "cc-100" }
  }

  assert {
    condition     = aws_detective_graph.this[0].tags["CostCentre"] == "cc-100"
    error_message = "Caller tags must be kept."
  }
}

# B3: caller tags cannot overwrite mandatory tags.
run "tag_precedence" {
  command = plan

  variables {
    graph = { create = true }
    tags  = { Name = "caller-name", ManagedBy = "caller" }
  }

  assert {
    condition     = aws_detective_graph.this[0].tags["Name"] == "security-dev-detective" && aws_detective_graph.this[0].tags["ManagedBy"] == "Terraform"
    error_message = "Name and ManagedBy must not be overwritable."
  }
}

# B4: environment is a label from a fixed list.
run "environment_label_invalid" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

# B4: prod plans the same resources as dev; only labels change.
run "environment_label_prod" {
  command = plan

  variables {
    environment = "prod"
    graph       = { create = true }
  }

  assert {
    condition     = length(aws_detective_graph.this) == 1 && length(aws_detective_organization_configuration.this) == 0
    error_message = "prod must plan the same resources as dev."
  }

  assert {
    condition     = aws_detective_graph.this[0].tags["Environment"] == "prod" && aws_detective_graph.this[0].tags["Name"] == "security-prod-detective"
    error_message = "prod must differ from dev only in labels."
  }
}

# B5: no Detective resource has a name; a long name only changes the Name tag.
run "long_name" {
  command = plan

  variables {
    graph = { create = true }
    name  = "a-long-instance-name-that-is-only-used-as-a-tag-value-and-never-as-a-resource-name-in-detective"
  }

  assert {
    condition     = aws_detective_graph.this[0].tags["Name"] == "security-dev-a-long-instance-name-that-is-only-used-as-a-tag-value-and-never-as-a-resource-name-in-detective"
    error_message = "A long name must be used unchanged in the Name tag."
  }
}

# The rendered name is a tag value: at most 256 characters.
run "name_over_tag_value_limit" {
  command = plan

  variables {
    name = join("", [for i in range(250) : "n"])
  }

  expect_failures = [var.name]
}

# Standard 12: at most 46 module tags.
run "tags_over_limit" {
  command = plan

  variables {
    tags = { for i in range(43) : "Key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

run "graph_and_members" {
  variables {
    graph = { create = true }
    members = {
      "444455556666" = { email_address = "aws-root+member1@example.com", message = "Join the security graph." }
      "777788889999" = { email_address = "aws-root+member2@example.com", disable_email_notification = true }
    }
  }

  assert {
    condition     = output.id == "arn:aws:detective:eu-west-1:111122223333:graph:0123456789abcdef0123456789abcdef" && output.arn == output.id && output.graph_arn == output.id
    error_message = "id, arn and graph_arn must be the created graph's ARN."
  }

  assert {
    condition     = aws_detective_member.this["444455556666"].graph_arn == output.graph_arn && aws_detective_member.this["777788889999"].graph_arn == output.graph_arn
    error_message = "Members must be invited to the created graph."
  }

  assert {
    condition     = aws_detective_member.this["444455556666"].account_id == "444455556666" && aws_detective_member.this["444455556666"].email_address == "aws-root+member1@example.com"
    error_message = "account_id and email_address must be passed through."
  }

  assert {
    condition     = aws_detective_member.this["444455556666"].disable_email_notification == false && aws_detective_member.this["777788889999"].disable_email_notification == true
    error_message = "disable_email_notification must default to false and pass through."
  }

  assert {
    condition     = output.member_statuses == { "444455556666" = "INVITED", "777788889999" = "INVITED" }
    error_message = "member_statuses must map each member to its status."
  }
}

run "members_on_existing_graph" {
  command = plan

  variables {
    graph_arn = "arn:aws:detective:eu-west-1:111122223333:graph:fedcba9876543210fedcba9876543210"
    members = {
      "444455556666" = { email_address = "aws-root+member1@example.com" }
    }
  }

  assert {
    condition     = length(aws_detective_graph.this) == 0 && aws_detective_member.this["444455556666"].graph_arn == "arn:aws:detective:eu-west-1:111122223333:graph:fedcba9876543210fedcba9876543210"
    error_message = "Members must be invited to graph_arn when no graph is created."
  }
}

run "member_side" {
  variables {
    invitation = {
      accept    = true
      graph_arn = "arn:aws:detective:eu-west-1:111122223333:graph:0123456789abcdef0123456789abcdef"
    }
  }

  assert {
    condition     = aws_detective_invitation_accepter.this[0].graph_arn == "arn:aws:detective:eu-west-1:111122223333:graph:0123456789abcdef0123456789abcdef"
    error_message = "The accepter must accept the given graph."
  }

  assert {
    condition     = output.invitation_accepted && output.id == null && output.graph_arn == null && length(aws_detective_graph.this) == 0
    error_message = "A member-side instance must accept the invitation and create no graph."
  }
}

run "org_admin" {
  variables {
    organization = { admin_account_id = "999988887777" }
  }

  assert {
    condition     = output.organization_admin_account_id == "999988887777"
    error_message = "The organization administrator must be the given account."
  }

  assert {
    condition     = length(aws_detective_organization_configuration.this) == 0 && length(aws_detective_graph.this) == 0
    error_message = "Designation alone must plan no graph and no organization configuration."
  }
}

run "org_auto_enable" {
  variables {
    graph        = { create = true }
    organization = { auto_enable = true }
  }

  assert {
    condition     = aws_detective_organization_configuration.this[0].auto_enable && aws_detective_organization_configuration.this[0].graph_arn == output.graph_arn
    error_message = "Auto-enable must be set on the created graph."
  }

  assert {
    condition     = output.organization_auto_enable == true
    error_message = "organization_auto_enable must be true."
  }
}

# The provider's delete does not reset auto-enable, so false is managed explicitly.
run "org_auto_enable_off" {
  command = plan

  variables {
    graph        = { create = true }
    organization = { auto_enable = false }
  }

  assert {
    condition     = length(aws_detective_organization_configuration.this) == 1 && aws_detective_organization_configuration.this[0].auto_enable == false
    error_message = "auto_enable = false must be managed, not dropped."
  }
}

# V1
run "v1_member_key_not_account_id" {
  command = plan

  variables {
    graph   = { create = true }
    members = { "44445555666" = { email_address = "aws-root@example.com" } }
  }

  expect_failures = [var.members]
}

# V2
run "v2_email_empty" {
  command = plan

  variables {
    graph   = { create = true }
    members = { "444455556666" = { email_address = "" } }
  }

  expect_failures = [var.members]
}

# V2
run "v2_email_malformed" {
  command = plan

  variables {
    graph   = { create = true }
    members = { "444455556666" = { email_address = "aws-root.example.com" } }
  }

  expect_failures = [var.members]
}

# V2: at most 64 characters.
run "v2_email_too_long" {
  command = plan

  variables {
    graph   = { create = true }
    members = { "444455556666" = { email_address = "${join("", [for i in range(60) : "a"])}@example.com" } }
  }

  expect_failures = [var.members]
}

# CreateMembers: message is 1 to 1000 characters.
run "member_message_too_long" {
  command = plan

  variables {
    graph   = { create = true }
    members = { "444455556666" = { email_address = "aws-root@example.com", message = join("", [for i in range(1001) : "m"]) } }
  }

  expect_failures = [var.members]
}

# V3 and B7: malformed graph_arn.
run "v3_graph_arn_malformed" {
  command = plan

  variables {
    graph_arn = "arn:aws:detective:eu-west-1:111122223333:graph:not-a-graph-id"
  }

  expect_failures = [var.graph_arn]
}

# V4
run "v4_invitation_graph_arn_malformed" {
  command = plan

  variables {
    invitation = { accept = true, graph_arn = "arn:aws:guardduty:eu-west-1:111122223333:detector/0123456789abcdef0123456789abcdef" }
  }

  expect_failures = [var.invitation]
}

# V5
run "v5_members_without_graph" {
  command = plan

  variables {
    members = { "444455556666" = { email_address = "aws-root@example.com" } }
  }

  expect_failures = [var.members]
}

# V6
run "v6_accept_without_graph_arn" {
  command = plan

  variables {
    invitation = { accept = true }
  }

  expect_failures = [var.invitation]
}

# V7
run "v7_admin_account_id_malformed" {
  command = plan

  variables {
    organization = { admin_account_id = "9999888877" }
  }

  expect_failures = [var.organization]
}

# V8: false also needs a graph, because it is managed.
run "v8_auto_enable_false_without_graph" {
  command = plan

  variables {
    organization = { auto_enable = false }
  }

  expect_failures = [var.organization]
}

# V8
run "v8_auto_enable_without_graph" {
  command = plan

  variables {
    organization = { auto_enable = true }
  }

  expect_failures = [var.organization]
}

# V9
run "v9_graph_create_and_graph_arn" {
  command = plan

  variables {
    graph     = { create = true }
    graph_arn = "arn:aws:detective:eu-west-1:111122223333:graph:0123456789abcdef0123456789abcdef"
  }

  expect_failures = [var.graph_arn]
}
