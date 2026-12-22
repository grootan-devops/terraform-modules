mock_provider "aws" {}

variables {
  application = "orders"
  environment = "dev"
  name        = "web"
}

run "project_and_feature" {
  command = plan

  variables {
    features = {
      new-checkout = {
        default_variation = "off"
        variations = {
          off = { bool_value = false }
          on  = { bool_value = true }
        }
      }
    }
  }

  assert {
    condition     = aws_evidently_project.this.name == "orders-dev-web"
    error_message = "Project name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_evidently_feature.this["new-checkout"].default_variation == "off"
    error_message = "Feature default variation must be passed through."
  }

  assert {
    condition     = aws_evidently_feature.this["new-checkout"].evaluation_strategy == "ALL_RULES"
    error_message = "evaluation_strategy must default to ALL_RULES."
  }
}

run "no_data_delivery_by_default" {
  command = plan

  assert {
    condition     = length(aws_evidently_project.this.data_delivery) == 0
    error_message = "data_delivery must be omitted when the caller sets none."
  }
}

run "cloudwatch_logs_delivery" {
  command = plan

  variables {
    data_delivery = {
      cloudwatch_logs_log_group = "/aws/evidently/orders-dev-web"
    }
  }

  assert {
    condition     = aws_evidently_project.this.data_delivery[0].cloudwatch_logs[0].log_group == "/aws/evidently/orders-dev-web"
    error_message = "Evaluation events must go to the given log group."
  }
}

run "segment_pattern" {
  command = plan

  variables {
    segments = {
      staff = {
        pattern = "{\"account\":[\"111122223333\"]}"
      }
    }
  }

  assert {
    condition     = aws_evidently_segment.this["staff"].pattern == "{\"account\":[\"111122223333\"]}"
    error_message = "Segment pattern must be passed through."
  }
}

run "rejects_two_destinations" {
  command = plan

  variables {
    data_delivery = {
      cloudwatch_logs_log_group = "/aws/evidently/x"
      s3_bucket                 = "orders-evidently-events"
    }
  }

  expect_failures = [var.data_delivery]
}

run "rejects_prefix_without_bucket" {
  command = plan

  variables {
    data_delivery = {
      cloudwatch_logs_log_group = "/aws/evidently/x"
      s3_prefix                 = "events/"
    }
  }

  expect_failures = [var.data_delivery]
}

run "rejects_mixed_variation_types" {
  command = plan

  variables {
    features = {
      mixed = {
        variations = {
          a = { bool_value = true }
          b = { string_value = "x" }
        }
      }
    }
  }

  expect_failures = [var.features]
}

run "rejects_two_values_in_one_variation" {
  command = plan

  variables {
    features = {
      twice = {
        variations = {
          a = { bool_value = true, string_value = "x" }
        }
      }
    }
  }

  expect_failures = [var.features]
}

run "rejects_unknown_default_variation" {
  command = plan

  variables {
    features = {
      flag = {
        default_variation = "missing"
        variations = {
          on = { bool_value = true }
        }
      }
    }
  }

  expect_failures = [var.features]
}

run "rejects_bad_segment_pattern" {
  command = plan

  variables {
    segments = {
      bad = {
        pattern = "{not json"
      }
    }
  }

  expect_failures = [var.segments]
}

run "rejects_long_project_name" {
  command = plan

  variables {
    application = "a-very-long-application-name-that-goes-on-and-on-for-testing-purposes-only-x"
    environment = "staging"
    name        = "a-very-long-component-name-that-also-goes-on-and-on-for-testing-purposes-only"
  }

  expect_failures = [var.name]
}
