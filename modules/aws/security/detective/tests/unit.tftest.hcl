variables {
  application = "shop"
  environment = "dev"
  name        = "graph"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }
  mock_resource "aws_detective_graph" {
    defaults = { graph_arn = "arn:aws:detective:us-east-1:111122223333:graph:0123456789abcdef0123456789abcdef" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = length(aws_detective_graph.this) == 1 && aws_detective_graph.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-graph", ManagedBy = "Terraform" }) && length(aws_detective_member.this) + length(aws_detective_organization_configuration.this) + length(aws_detective_organization_admin_account.this) == 0
    error_message = "Only the graph must exist, with its tags."
  }

  assert {
    condition     = output.arn == "arn:aws:detective:us-east-1:111122223333:graph:0123456789abcdef0123456789abcdef"
    error_message = "The output must be the ARN of the graph."
  }
}

run "environment_staging" {
  command = plan

  variables {
    environment = "staging"
  }

  assert {
    condition     = aws_detective_graph.this[0].tags["Name"] == "shop-staging-graph" && length(aws_detective_member.this) + length(aws_detective_organization_configuration.this) + length(aws_detective_organization_admin_account.this) == 0
    error_message = "The environment must only change the name."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_detective_graph.this[0].tags["Name"] == "shop-prod-graph" && length(aws_detective_member.this) + length(aws_detective_organization_configuration.this) + length(aws_detective_organization_admin_account.this) == 0
    error_message = "The environment must only change the name."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "application_space" {
  command = plan

  variables {
    application = "my shop"
  }

  expect_failures = [var.application]
}

run "name_empty" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "name_space" {
  command = plan

  variables {
    name = "my shop"
  }

  expect_failures = [var.name]
}

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%247s", ""), " ", "x")
  }

  assert {
    condition     = length(local.rendered_name) == 256
    error_message = "256 characters must be accepted."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%248s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "tags_merge" {
  command = plan

  variables {
    tags = { Team = "sec", Name = "other" }
  }

  assert {
    condition     = aws_detective_graph.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-graph", ManagedBy = "Terraform", Team = "sec" })
    error_message = "Caller tags must be kept and governance tags must win."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    tags = { for i in range(46) : "key${i}" => replace(format("%256s", ""), " ", "v") }
  }

  assert {
    condition     = length(aws_detective_graph.this[0].tags) == 50
    error_message = "46 caller tags must be accepted."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "bad key" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_key" {
  command = plan

  variables {
    tags = { (replace(format("%129s", ""), " ", "k")) = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    tags = { a = replace(format("%257s", ""), " ", "v") }
  }

  expect_failures = [var.tags]
}

run "tags_null_value" {
  command = plan

  variables {
    tags = { a = null }
  }

  expect_failures = [var.tags]
}

run "management_account" {
  command = plan

  variables {
    enabled                    = false
    delegated_admin_account_id = "444455556666"
  }

  assert {
    condition     = length(aws_detective_graph.this) == 0 && aws_detective_organization_admin_account.this[0].account_id == "444455556666" && output.arn == null
    error_message = "Only the administrator must be named."
  }
}

run "delegated_admin_account_id_bad" {
  command = plan

  variables {
    delegated_admin_account_id = "123"
  }

  expect_failures = [var.delegated_admin_account_id]
}

run "members" {
  command = apply

  variables {
    members = {
      "444455556666" = { email = "a@example.com" }
      "777788889999" = { email = "b@example.com", message = "Please accept", send_email = false }
    }
  }

  assert {
    condition     = aws_detective_member.this["444455556666"].account_id == "444455556666" && aws_detective_member.this["444455556666"].email_address == "a@example.com" && aws_detective_member.this["444455556666"].message == null && !aws_detective_member.this["444455556666"].disable_email_notification && aws_detective_member.this["444455556666"].graph_arn == "arn:aws:detective:us-east-1:111122223333:graph:0123456789abcdef0123456789abcdef"
    error_message = "A member must join this graph with the defaults."
  }

  assert {
    condition     = aws_detective_member.this["777788889999"].message == "Please accept" && aws_detective_member.this["777788889999"].disable_email_notification
    error_message = "Every field must reach the member."
  }
}

run "members_bad_id" {
  command = plan

  variables {
    members = { "123" = { email = "a@example.com" } }
  }

  expect_failures = [var.members]
}

run "members_null_entry" {
  command = plan

  variables {
    members = { "444455556666" = null }
  }

  expect_failures = [var.members]
}

run "members_null_email" {
  command = plan

  variables {
    members = { "444455556666" = { email = null } }
  }

  expect_failures = [var.members]
}

run "members_bad_email" {
  command = plan

  variables {
    members = { "444455556666" = { email = "a.example.com" } }
  }

  expect_failures = [var.members]
}

run "members_long_email" {
  command = plan

  variables {
    members = { "444455556666" = { email = "${replace(format("%53s", ""), " ", "a")}@example.com" } }
  }

  expect_failures = [var.members]
}

run "members_empty_message" {
  command = plan

  variables {
    members = { "444455556666" = { email = "a@example.com", message = "" } }
  }

  expect_failures = [var.members]
}

run "members_long_message" {
  command = plan

  variables {
    members = { "444455556666" = { email = "a@example.com", message = replace(format("%1001s", ""), " ", "m") } }
  }

  expect_failures = [var.members]
}

run "members_too_many" {
  command = plan

  variables {
    members = { for i in setproduct(range(3), range(401)) : format("%06d%06d", i[0], i[1]) => { email = "a@example.com" } }
  }

  expect_failures = [var.members]
}

run "members_at_limits" {
  command = plan

  variables {
    members = { "444455556666" = { email = "${replace(format("%52s", ""), " ", "a")}@example.com", message = replace(format("%1000s", ""), " ", "m") } }
  }

  assert {
    condition     = length(aws_detective_member.this["444455556666"].email_address) == 64 && length(aws_detective_member.this["444455556666"].message) == 1000
    error_message = "Values at the limits must be accepted."
  }
}

run "members_1200" {
  command = plan

  variables {
    members = { for i in setproduct(range(3), range(400)) : format("%06d%06d", i[0], i[1]) => { email = "a@example.com" } }
  }

  assert {
    condition     = length(aws_detective_member.this) == 1200
    error_message = "1,200 members must be accepted."
  }
}

run "members_disabled" {
  command = plan

  variables {
    enabled = false
    members = { "444455556666" = { email = "a@example.com" } }
  }

  expect_failures = [var.members]
}

run "members_this_account" {
  command = plan

  variables {
    members = { "111122223333" = { email = "a@example.com" } }
  }

  expect_failures = [aws_detective_member.this["111122223333"]]
}

run "new_accounts_true" {
  command = apply

  variables {
    auto_enable_new_accounts = true
  }

  assert {
    condition     = aws_detective_organization_configuration.this[0].auto_enable == true && aws_detective_organization_configuration.this[0].graph_arn == "arn:aws:detective:us-east-1:111122223333:graph:0123456789abcdef0123456789abcdef"
    error_message = "The setting must be managed."
  }
}

run "new_accounts_false" {
  command = apply

  variables {
    auto_enable_new_accounts = false
  }

  assert {
    condition     = aws_detective_organization_configuration.this[0].auto_enable == false && aws_detective_organization_configuration.this[0].graph_arn == "arn:aws:detective:us-east-1:111122223333:graph:0123456789abcdef0123456789abcdef"
    error_message = "The setting must be managed."
  }
}

run "auto_enable_new_accounts_disabled" {
  command = plan

  variables {
    enabled                  = false
    auto_enable_new_accounts = true
  }

  expect_failures = [var.auto_enable_new_accounts]
}

run "all_on" {
  state_key = "toggle"
  command   = apply

  variables {
    members                    = { "444455556666" = { email = "a@example.com" } }
    auto_enable_new_accounts   = true
    delegated_admin_account_id = "444455556666"
  }

  assert {
    condition     = length(aws_detective_member.this) + length(aws_detective_organization_configuration.this) + length(aws_detective_organization_admin_account.this) == 3
    error_message = "Every resource must exist."
  }
}

run "all_off" {
  state_key = "toggle"
  command   = apply

  assert {
    condition     = length(aws_detective_member.this) + length(aws_detective_organization_configuration.this) + length(aws_detective_organization_admin_account.this) == 0 && length(aws_detective_graph.this) == 1
    error_message = "Everything optional must go away, and the graph must stay."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                       = null
    delegated_admin_account_id = null
    enabled                    = null
    members                    = null
    auto_enable_new_accounts   = null
  }

  assert {
    condition     = length(aws_detective_member.this) + length(aws_detective_organization_configuration.this) + length(aws_detective_organization_admin_account.this) == 0 && length(aws_detective_graph.this) == 1
    error_message = "Null must behave like not set."
  }
}

run "null_fields" {
  command = plan

  variables {
    members = { "444455556666" = { email = "a@example.com", message = null, send_email = null } }
  }

  assert {
    condition     = !aws_detective_member.this["444455556666"].disable_email_notification
    error_message = "Null fields must behave like not set."
  }
}

run "accepts_an_invitation" {
  command   = apply
  state_key = "member"

  variables {
    enabled                = false
    accept_invitation_from = { graph_arn = "arn:aws:detective:us-east-1:444455556666:graph:0123456789abcdef0123456789abcdef" }
  }

  assert {
    condition     = aws_detective_invitation_accepter.this[0].graph_arn == "arn:aws:detective:us-east-1:444455556666:graph:0123456789abcdef0123456789abcdef" && length(aws_detective_graph.this) == 0
    error_message = "A member accepts the invitation and needs no graph of its own."
  }
}

run "no_longer_a_member" {
  command   = apply
  state_key = "member"

  variables {
    enabled = false
  }

  assert {
    condition     = length(aws_detective_invitation_accepter.this) == 0
    error_message = "Without the input the account leaves the graph."
  }
}

run "rejects_an_invitation_from_an_account" {
  command = plan

  variables {
    accept_invitation_from = { graph_arn = "444455556666" }
  }

  expect_failures = [var.accept_invitation_from]
}
