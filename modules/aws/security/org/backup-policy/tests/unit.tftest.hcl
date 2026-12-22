mock_provider "aws" {
  mock_resource "aws_organizations_policy" {
    defaults = {
      id  = "p-abcdefgh04"
      arn = "arn:aws:organizations::111122223333:policy/o-exampleorg/backup_policy/p-abcdefgh04"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "daily"
  targets = {
    workloads = "ou-abcd-11111111"
  }
  plans = {
    daily = {
      regions = ["us-east-1"]
      rules = {
        daily = {
          schedule_expression = "cron(0 5 ? * * *)"
        }
      }
      tag_selections = {
        backup-tagged = {
          tag_key    = "backup"
          tag_values = ["daily"]
        }
      }
    }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_organizations_policy.this.type == "BACKUP_POLICY"
    error_message = "The policy type must be BACKUP_POLICY."
  }

  assert {
    condition     = jsondecode(aws_organizations_policy.this.content).plans.daily.rules.daily.lifecycle.delete_after_days["@@assign"] == "35"
    error_message = "delete_after_days must default to 35 and render as a string."
  }

  assert {
    condition     = !contains(keys(jsondecode(aws_organizations_policy.this.content).plans.daily.rules.daily.lifecycle), "move_to_cold_storage_after_days")
    error_message = "Cold storage must be absent when not set."
  }
}

run "refuses_short_cold_storage" {
  command = plan

  variables {
    plans = {
      daily = {
        regions = ["us-east-1"]
        rules = {
          daily = {
            schedule_expression             = "cron(0 5 ? * * *)"
            move_to_cold_storage_after_days = 30
          }
        }
        tag_selections = {
          backup-tagged = { tag_key = "backup", tag_values = ["daily"] }
        }
      }
    }
  }

  expect_failures = [var.plans]
}

run "refuses_bad_schedule" {
  command = plan

  variables {
    plans = {
      daily = {
        regions = ["us-east-1"]
        rules = {
          daily = { schedule_expression = "every day" }
        }
        tag_selections = {
          backup-tagged = { tag_key = "backup", tag_values = ["daily"] }
        }
      }
    }
  }

  expect_failures = [var.plans]
}

run "refuses_plan_without_selection" {
  command = plan

  variables {
    plans = {
      daily = {
        regions = ["us-east-1"]
        rules = {
          daily = { schedule_expression = "rate(1 day)" }
        }
        tag_selections = {}
      }
    }
  }

  expect_failures = [var.plans]
}

run "refuses_short_completion_window" {
  command = plan

  variables {
    plans = {
      daily = {
        regions = ["us-east-1"]
        rules = {
          daily = {
            schedule_expression       = "rate(1 day)"
            start_window_minutes      = 120
            completion_window_minutes = 150
          }
        }
        tag_selections = {
          backup-tagged = { tag_key = "backup", tag_values = ["daily"] }
        }
      }
    }
  }

  expect_failures = [var.plans]
}
