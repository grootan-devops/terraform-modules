provider "aws" {}

variables {
  application = "resilience-settings-sbx"
  environment = "dev"
  name        = "test"
}

run "stop" {
  variables {
    safety_lever = { stop_all = true, reason = "Sandbox test" }
  }

  assert {
    condition     = output.failure_tests_stopped && length(aws_arczonalshift_autoshift_observer_notification_status.this) == 1
    error_message = "AWS must stop the failure tests and turn the notifications on."
  }
}

run "allow_again" {
  variables {
    safety_lever = { stop_all = false, reason = "Sandbox test is over" }
  }

  assert {
    condition     = !output.failure_tests_stopped
    error_message = "AWS must allow failure tests again."
  }
}
