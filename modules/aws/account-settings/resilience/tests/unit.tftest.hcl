variables {
  application = "shop"
  environment = "dev"
  name        = "account"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_arczonalshift_autoshift_observer_notification_status.this[0].status == "ENABLED" && output.id == "111122223333"
    error_message = "You must hear about every autoshift."
  }

  assert {
    condition     = length(aws_fis_safety_lever_state.this) == 0 && output.failure_tests_stopped == null
    error_message = "The safety lever must stay as it is."
  }
}

run "stop" {
  command   = apply
  state_key = "all"

  variables {
    autoshift_notifications = false
    safety_lever            = { stop_all = true, reason = "Sale" }
  }

  assert {
    condition     = aws_arczonalshift_autoshift_observer_notification_status.this[0].status == "DISABLED"
    error_message = "Off must be sent to AWS."
  }

  assert {
    condition     = aws_fis_safety_lever_state.this[0].state[0].status == "engaged" && aws_fis_safety_lever_state.this[0].state[0].reason == "Sale" && output.failure_tests_stopped
    error_message = "Every test must stop."
  }
}

run "allow_again" {
  command   = apply
  state_key = "all"

  variables {
    safety_lever = { stop_all = false, reason = "Over" }
  }

  assert {
    condition     = aws_fis_safety_lever_state.this[0].state[0].status == "disengaged" && !output.failure_tests_stopped
    error_message = "Tests must be allowed again."
  }
}

run "nothing" {
  command   = apply
  state_key = "nothing"

  variables {
    autoshift_notifications = null
  }

  assert {
    condition     = length(aws_arczonalshift_autoshift_observer_notification_status.this) + length(aws_fis_safety_lever_state.this) == 0
    error_message = "Null must leave both alone."
  }
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(200) : "a"])
  }

  expect_failures = [var.name]
}

run "safety_lever_reason_empty_fails" {
  command = plan

  variables {
    safety_lever = { stop_all = true, reason = " " }
  }

  expect_failures = [var.safety_lever]
}

run "safety_lever_reason_long_fails" {
  command = plan

  variables {
    safety_lever = { stop_all = true, reason = join("", [for index in range(257) : "a"]) }
  }

  expect_failures = [var.safety_lever]
}
