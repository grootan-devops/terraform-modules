mock_provider "aws" {}

variables {
  application = "payments"
  environment = "dev"
  name        = "search"
}

# B1: one LOCAL index with the four mandatory tags.
run "defaults" {
  command = plan

  assert {
    condition     = aws_resourceexplorer2_index.this.type == "LOCAL" && length(aws_resourceexplorer2_view.this) == 0
    error_message = "Defaults plan one LOCAL index and no views."
  }

  assert {
    condition = aws_resourceexplorer2_index.this.tags == tomap({
      Application = "payments"
      Environment = "dev"
      Name        = "payments-dev-search"
      ManagedBy   = "Terraform"
    })
    error_message = "The index carries exactly the four mandatory tags by default."
  }

  assert {
    condition     = output.name == "payments-dev-search" && output.index_type == "LOCAL" && output.view_arns == {}
    error_message = "name, index_type and view_arns have their default values."
  }
}

run "local_index_only" {
  command = apply

  assert {
    condition     = output.id == output.arn && output.index_arn == output.arn
    error_message = "id, arn and index_arn are the index ARN."
  }
}

run "aggregator_with_view" {
  command = plan

  variables {
    index = { type = "AGGREGATOR" }
    views = {
      all-resources = { default_view = true }
    }
  }

  assert {
    condition     = aws_resourceexplorer2_index.this.type == "AGGREGATOR" && output.index_type == "AGGREGATOR"
    error_message = "The index type is AGGREGATOR."
  }

  assert {
    condition     = aws_resourceexplorer2_view.this["all-resources"].default_view == true && aws_resourceexplorer2_view.this["all-resources"].name == "all-resources"
    error_message = "The view is the default view and its name is the key."
  }

  assert {
    condition     = length(aws_resourceexplorer2_view.this["all-resources"].filters) == 0 && length(aws_resourceexplorer2_view.this["all-resources"].included_property) == 0
    error_message = "A view without filters or properties renders neither block."
  }
}

run "org_scoped_view" {
  command = plan

  variables {
    views = {
      org-tagged = {
        scope               = "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5"
        included_properties = ["tags"]
        filters             = "resourcetype:ec2:instance"
      }
    }
  }

  assert {
    condition     = aws_resourceexplorer2_view.this["org-tagged"].scope == "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5"
    error_message = "The organization scope ARN is passed through."
  }

  assert {
    condition     = aws_resourceexplorer2_view.this["org-tagged"].included_property[0].name == "tags" && aws_resourceexplorer2_view.this["org-tagged"].filters[0].filter_string == "resourcetype:ec2:instance"
    error_message = "included_property and filters are rendered."
  }

  assert {
    condition     = aws_resourceexplorer2_view.this["org-tagged"].default_view == false
    error_message = "default_view defaults to false."
  }
}

run "two_views" {
  command = apply

  variables {
    views = {
      all-resources = { default_view = true }
      ou-workloads = {
        scope = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-cdef3456"
      }
      account-root = {
        scope = "arn:aws:iam::111122223333:root"
      }
    }
  }

  assert {
    condition     = keys(output.view_arns) == ["account-root", "all-resources", "ou-workloads"]
    error_message = "view_arns is keyed by view name."
  }

  assert {
    condition     = length([for view in aws_resourceexplorer2_view.this : view if view.default_view]) == 1
    error_message = "Exactly one view is the default view."
  }
}

# B2: caller tags are kept.
run "caller_tags" {
  command = plan

  variables {
    tags  = { CostCentre = "cc-42" }
    views = { all-resources = { tags = { Team = "platform" } } }
  }

  assert {
    condition     = aws_resourceexplorer2_index.this.tags["CostCentre"] == "cc-42"
    error_message = "Index tags keep the caller tags."
  }

  assert {
    condition     = aws_resourceexplorer2_view.this["all-resources"].tags["CostCentre"] == "cc-42" && aws_resourceexplorer2_view.this["all-resources"].tags["Team"] == "platform"
    error_message = "View tags keep the caller and view tags."
  }
}

# B3: caller Name and ManagedBy lose on the index and on a view.
run "tag_precedence" {
  command = plan

  variables {
    tags  = { Name = "caller", ManagedBy = "caller" }
    views = { all-resources = { tags = { Name = "view", ManagedBy = "view", Application = "other" } } }
  }

  assert {
    condition     = aws_resourceexplorer2_index.this.tags["Name"] == "payments-dev-search" && aws_resourceexplorer2_index.this.tags["ManagedBy"] == "Terraform"
    error_message = "Mandatory tags win on the index."
  }

  assert {
    condition     = aws_resourceexplorer2_view.this["all-resources"].tags["Name"] == "payments-dev-search-all-resources" && aws_resourceexplorer2_view.this["all-resources"].tags["ManagedBy"] == "Terraform" && aws_resourceexplorer2_view.this["all-resources"].tags["Application"] == "payments"
    error_message = "Mandatory tags win on a view."
  }
}

# B4: environment is a label.
run "environment_label_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "environment_label_dev" {
  command = plan

  variables {
    environment = "dev"
    views       = { all-resources = { default_view = true } }
  }

  assert {
    condition     = aws_resourceexplorer2_index.this.type == "LOCAL" && aws_resourceexplorer2_view.this["all-resources"].default_view == true && aws_resourceexplorer2_index.this.tags["Environment"] == "dev"
    error_message = "dev plans the same index and view as prod apart from labels."
  }
}

run "environment_label_prod" {
  command = plan

  variables {
    environment = "prod"
    views       = { all-resources = { default_view = true } }
  }

  assert {
    condition     = aws_resourceexplorer2_index.this.type == "LOCAL" && aws_resourceexplorer2_view.this["all-resources"].default_view == true && aws_resourceexplorer2_index.this.tags["Environment"] == "prod"
    error_message = "prod plans the same index and view as dev apart from labels."
  }
}

# B5: a view name over 64 characters fails V2, it is not truncated.
run "long_name" {
  command = plan

  variables {
    views = {
      (join("", [for i in range(65) : "a"])) = {}
    }
  }

  expect_failures = [var.views]
}

# B6: not applicable. Resource Explorer has no KMS argument; the module has no kms_key_arn input.
# B8 and B9: not applicable (no alarms, no role).

# Governance inputs.
run "application_invalid" {
  command = plan

  variables {
    application = "pay ments"
  }

  expect_failures = [var.application]
}

run "name_invalid" {
  command = plan

  variables {
    name = "Search"
  }

  expect_failures = [var.name]
}

run "rendered_name_too_long" {
  command = plan

  variables {
    name = join("", [for i in range(60) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(43) : "key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

run "view_tags_too_many" {
  command = plan

  variables {
    views = { all-resources = { tags = { for i in range(43) : "key${i}" => "value" } } }
  }

  expect_failures = [var.views]
}

# V1
run "index_type_global" {
  command = plan

  variables {
    index = { type = "GLOBAL" }
  }

  expect_failures = [var.index]
}

# V2
run "view_name_underscore" {
  command = plan

  variables {
    views = { all_resources = {} }
  }

  expect_failures = [var.views]
}

# V3
run "view_empty_filter" {
  command = plan

  variables {
    views = { all-resources = { filters = "" } }
  }

  expect_failures = [var.views]
}

# V3: the filter string is at most 2048 characters.
run "view_filter_at_2048_allowed" {
  command = plan

  variables {
    views = { all-resources = { filters = "service:${format("%02040d", 0)}" } }
  }

  assert {
    condition     = length(aws_resourceexplorer2_view.this["all-resources"].filters[0].filter_string) == 2048
    error_message = "A 2048-character filter string must plan."
  }
}

run "view_filter_over_2048" {
  command = plan

  variables {
    views = { all-resources = { filters = "service:${format("%02041d", 0)}" } }
  }

  expect_failures = [var.views]
}

# V4
run "view_included_property_owner" {
  command = plan

  variables {
    views = { all-resources = { included_properties = ["owner"] } }
  }

  expect_failures = [var.views]
}

# V5 (B7)
run "view_scope_iam_user" {
  command = plan

  variables {
    views = { all-resources = { scope = "arn:aws:iam::111122223333:user/alice" } }
  }

  expect_failures = [var.views]
}

# V5: an OU ID needs both parts, ou-<root part 4 to 32>-<8 to 32>. "ou-ab12" has only the first.
run "view_scope_bad_ou" {
  command = plan

  variables {
    views = { ou-workloads = { scope = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12" } }
  }

  expect_failures = [var.views]
}

# V5: the longest OU ID AWS allows (32 + 32 characters after "ou-") is accepted.
run "view_scope_long_ou" {
  command = plan

  variables {
    views = {
      ou-workloads = {
        scope = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-abcdefghijklmnopqrstuvwxyz012345-abcdefghijklmnopqrstuvwxyz678901"
      }
    }
  }

  assert {
    condition     = aws_resourceexplorer2_view.this["ou-workloads"].scope == "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-abcdefghijklmnopqrstuvwxyz012345-abcdefghijklmnopqrstuvwxyz678901"
    error_message = "A 32-plus-32 character OU ID is a valid scope and is passed through."
  }
}

# V6
run "two_default_views" {
  command = plan

  variables {
    views = {
      all-resources = { default_view = true }
      ec2-only      = { default_view = true, filters = "service:ec2" }
    }
  }

  expect_failures = [var.views]
}
