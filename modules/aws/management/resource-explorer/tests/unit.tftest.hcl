mock_provider "aws" {
  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_resource "aws_resourceexplorer2_index" {
    defaults = { arn = "arn:aws:resource-explorer-2:eu-west-1:111122223333:index/1" }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "search"
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_resourceexplorer2_index.this[0].type == "LOCAL" && aws_resourceexplorer2_index.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-search", ManagedBy = "Terraform" }) && length(aws_resourceexplorer2_index.other_region) + length(aws_resourceexplorer2_view.this) == 0
    error_message = "Only a local index may exist."
  }

  assert {
    condition     = output.index_arn == "arn:aws:resource-explorer-2:eu-west-1:111122223333:index/1" && length(output.view_arns) + length(output.other_index_arns) == 0
    error_message = "Outputs must fit."
  }
}

run "all_regions" {
  command = apply

  variables {
    tags          = { Team = "ops", Name = "x" }
    index_type    = "AGGREGATOR"
    other_regions = ["us-east-1", "eu-central-1"]
  }

  assert {
    condition     = aws_resourceexplorer2_index.this[0].type == "AGGREGATOR" && aws_resourceexplorer2_index.this[0].tags["Team"] == "ops" && aws_resourceexplorer2_index.this[0].tags["Name"] == "shop-dev-search"
    error_message = "This Region must collect."
  }

  assert {
    condition     = alltrue([for region in ["us-east-1", "eu-central-1"] : aws_resourceexplorer2_index.other_region[region].region == region && aws_resourceexplorer2_index.other_region[region].type == "LOCAL" && aws_resourceexplorer2_index.other_region[region].tags["Team"] == "ops"]) && length(output.other_index_arns) == 2
    error_message = "Each other Region must get its own local index."
  }
}

run "views" {
  command = apply

  variables {
    views = { a = {}, prod = { filter = "service:ec2 region:eu-west-1", include_tags = false, scope = "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5", default = true } }
  }

  assert {
    condition     = aws_resourceexplorer2_view.this["a"].name == "shop-dev-search-a" && !aws_resourceexplorer2_view.this["a"].default_view && length(aws_resourceexplorer2_view.this["a"].filters) == 0 && aws_resourceexplorer2_view.this["a"].included_property[0].name == "tags" && aws_resourceexplorer2_view.this["a"].tags["Name"] == "shop-dev-search-a"
    error_message = "A view must find everything, with tags."
  }

  assert {
    condition     = aws_resourceexplorer2_view.this["prod"].filters[0].filter_string == "service:ec2 region:eu-west-1" && aws_resourceexplorer2_view.this["prod"].default_view && aws_resourceexplorer2_view.this["prod"].scope == "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5" && length(aws_resourceexplorer2_view.this["prod"].included_property) == 0 && length(output.view_arns) == 2
    error_message = "Every field must be passed."
  }
}

run "scope_account" {
  state_key = "scope"
  command   = apply

  variables {
    views = { a = {} }
  }

  assert {
    condition     = length(terraform_data.scope) == 1 && aws_resourceexplorer2_view.this["a"].name == "shop-dev-search-a"
    error_message = "The view must exist."
  }
}

run "scope_other_field" {
  state_key = "scope"
  command   = apply

  variables {
    views = { a = { filter = "tag:Environment=prod" } }
  }

  assert {
    condition     = output.view_arns["a"] == run.scope_account.view_arns["a"]
    error_message = "Another filter must keep the view."
  }
}

run "scope_organization" {
  state_key = "scope"
  command   = apply

  variables {
    views = { a = { filter = "tag:Environment=prod", scope = "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5" } }
  }

  assert {
    condition     = output.view_arns["a"] != run.scope_account.view_arns["a"]
    error_message = "Another scope must make a new view, because AWS cannot change it."
  }
}

run "views_only" {
  command = plan

  variables {
    index_type = null
    views      = { a = {} }
  }

  assert {
    condition     = length(aws_resourceexplorer2_index.this) == 0 && length(aws_resourceexplorer2_view.this) == 1 && output.index_arn == null
    error_message = "Views must work with an index from elsewhere."
  }
}

run "on" {
  state_key = "onoff"
  command   = apply

  variables {
    index_type    = "AGGREGATOR"
    other_regions = ["us-east-1"]
    views         = { a = {} }
  }

  assert {
    condition     = length(aws_resourceexplorer2_view.this) == 1
    error_message = "Everything must exist."
  }
}

run "off" {
  state_key = "onoff"
  command   = apply

  variables {
    index_type = "LOCAL"
  }

  assert {
    condition     = length(aws_resourceexplorer2_index.other_region) + length(aws_resourceexplorer2_view.this) == 0 && aws_resourceexplorer2_index.this[0].type == "LOCAL"
    error_message = "The extra parts must go."
  }
}

run "nulls" {
  command = plan

  variables {
    other_regions = null
    views         = { a = { filter = null, include_tags = null, scope = null, default = null } }
    tags          = null
  }

  assert {
    condition     = length(aws_resourceexplorer2_view.this["a"].included_property) == 1 && !aws_resourceexplorer2_view.this["a"].default_view
    error_message = "null must behave as not set."
  }
}

run "limits" {
  command = plan

  variables {
    name  = join("", [for n in range(53) : "a"])
    views = { for n in range(10) : "${n}" => { filter = join("", [for n in range(1024) : "a"]) } }
  }

  assert {
    condition     = length(aws_resourceexplorer2_view.this) == 10 && alltrue([for view in values(aws_resourceexplorer2_view.this) : length(view.name) == 64])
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
    name        = join("", [for n in range(54) : "a"])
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

run "rejects_index_type" {
  command = plan

  variables {
    index_type = "GLOBAL"
  }

  expect_failures = [var.index_type]
}

run "rejects_region_name" {
  command = plan

  variables {
    other_regions = ["Ireland"]
  }

  expect_failures = [var.other_regions]
}

run "rejects_own_region" {
  command = plan

  variables {
    other_regions = ["eu-west-1"]
  }

  expect_failures = [aws_resourceexplorer2_index.other_region["eu-west-1"]]
}

run "rejects_view_key" {
  command = plan

  variables {
    views = { "A" = {} }
  }

  expect_failures = [var.views]
}

run "rejects_view_null" {
  command = plan

  variables {
    views = { a = null }
  }

  expect_failures = [var.views]
}

run "rejects_view_eleven" {
  command = plan

  variables {
    views = { for n in range(11) : "v${n}" => {} }
  }

  expect_failures = [var.views]
}

run "rejects_view_long_name" {
  command = plan

  variables {
    name  = join("", [for n in range(53) : "a"])
    views = { ab = {} }
  }

  expect_failures = [var.views]
}

run "rejects_view_empty_filter" {
  command = plan

  variables {
    views = { a = { filter = " " } }
  }

  expect_failures = [var.views]
}

run "rejects_view_long_filter" {
  command = plan

  variables {
    views = { a = { filter = "${join("", [for n in range(1024) : "a"])}${join("", [for n in range(1024) : "a"])}a" } }
  }

  expect_failures = [var.views]
}

run "rejects_view_tag_filter_without_tags" {
  command = plan

  variables {
    views = { a = { filter = "service:ec2 -tag.key:Application", include_tags = false } }
  }

  expect_failures = [var.views]
}

run "view_filter_without_tags" {
  command = plan

  variables {
    views = { a = { filter = "service:ec2 my-tag:x", include_tags = false } }
  }

  assert {
    condition     = length(aws_resourceexplorer2_view.this["a"].included_property) == 0
    error_message = "A filter without tags must work without them."
  }
}

run "rejects_view_scope" {
  command = plan

  variables {
    views = { a = { scope = "o-a1b2c3d4e5" } }
  }

  expect_failures = [var.views]
}

run "rejects_view_two_defaults" {
  command = plan

  variables {
    views = { a = { default = true }, b = { default = true } }
  }

  expect_failures = [var.views]
}
