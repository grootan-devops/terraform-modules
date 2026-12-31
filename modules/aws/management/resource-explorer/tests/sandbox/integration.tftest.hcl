provider "aws" {}

variables {
  application = "search-sbx"
  environment = "dev"
  name        = "test"
}

run "local" {
  assert {
    condition     = can(regex(":resource-explorer-2:.*:index/", output.index_arn))
    error_message = "AWS must create the index."
  }
}

run "views" {
  variables {
    views = {
      all  = { default = true }
      prod = { filter = "service:ec2 tag:Environment=prod", include_tags = true }
    }
  }

  assert {
    condition     = output.index_arn == run.local.index_arn && alltrue([for arn in values(output.view_arns) : can(regex(":view/search-sbx-dev-test-", arn))])
    error_message = "AWS must accept both views and the filter."
  }
}
