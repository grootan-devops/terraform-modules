# Sandbox account only (standard 07, gate step 7). Creates real alarms and composite alarms.
# It sits outside the top level of tests/, so a plain `terraform test` (and CI) never runs it.
# Run from the module directory with sandbox credentials: terraform test -test-directory=tests/sandbox
# The child alarms watch a queue that does not exist and no alarm has a reachable action, so nothing notifies.

provider "aws" {}

variables {
  application = "itest"
  environment = "dev"
  name        = "cwcomp"

  child_alarm = {
    description         = "Integration test child alarm. No action needed."
    namespace           = "AWS/SQS"
    metric_name         = "ApproximateNumberOfMessagesVisible"
    statistic           = "Maximum"
    period              = 300
    evaluation_periods  = 1
    comparison_operator = "GreaterThanOrEqualToThreshold"
    threshold           = 1
    alarm_actions       = []
    ok_actions          = []
    dimensions = {
      QueueName = "itest-dev-cwcomp-absent"
    }
  }
}

run "children" {
  command = apply

  module {
    source = "../alarm"
  }

  variables {
    name = "cwcompchild"
    alarms = {
      a    = var.child_alarm
      b    = var.child_alarm
      gate = var.child_alarm
    }
  }
}

# Spec OQ14 (ARN form) and OQ7 (quoted ARNs inside AT_LEAST).
run "create_composites" {
  command = apply

  variables {
    tags = {
      Suite = "integration"
    }
    alarms = {
      both = {
        description = "Integration test composite. No action needed."
        alarm_rule  = "ALARM(a) AND NOT ALARM(b)"
        child_alarms = {
          a = run.children.alarm_arns["a"]
          b = run.children.alarm_arns["b"]
        }
        actions_suppressor = {
          alarm = run.children.alarm_arns["gate"]
        }
      }
      quorum = {
        description = "Integration test AT_LEAST composite. No action needed."
        alarm_rule  = "AT_LEAST(1, ALARM, (a, b))"
        child_alarms = {
          a = run.children.alarm_arns["a"]
          b = run.children.alarm_names["b"]
        }
      }
    }
  }

  assert {
    condition     = can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:itest-dev-cwcomp-both$", output.alarm_arns["both"]))
    error_message = "The composite alarm ARN must use the alarm: resource type and the rendered name."
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["quorum"].alarm_rule == "AT_LEAST(1, ALARM, (\"${run.children.alarm_arns["a"]}\", \"itest-dev-cwcompchild-b\"))"
    error_message = "AWS must accept and keep the quoted AT_LEAST list."
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["both"].actions_suppressor[0].wait_period == 60 && aws_cloudwatch_composite_alarm.this["both"].tags_all["Suite"] == "integration"
    error_message = "The suppressor and caller tags must reach the composite alarm."
  }
}

# Spec OQ16: the provider must apply a tag-only change.
run "update_tags" {
  command = apply

  variables {
    tags = {
      Suite = "integration-updated"
    }
    alarms = {
      both = {
        description = "Integration test composite. No action needed."
        alarm_rule  = "ALARM(a) AND NOT ALARM(b)"
        child_alarms = {
          a = run.children.alarm_arns["a"]
          b = run.children.alarm_arns["b"]
        }
        actions_suppressor = {
          alarm = run.children.alarm_arns["gate"]
        }
      }
      quorum = {
        description = "Integration test AT_LEAST composite. No action needed."
        alarm_rule  = "AT_LEAST(1, ALARM, (a, b))"
        child_alarms = {
          a = run.children.alarm_arns["a"]
          b = run.children.alarm_names["b"]
        }
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["both"].alarm_name == "itest-dev-cwcomp-both"
    error_message = "A tag-only change must not replace the composite alarm."
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["both"].tags_all["Suite"] == "integration-updated"
    error_message = "A tag change must reach the composite alarm."
  }
}

# Spec risk 2, stage one: drop child b from every rule and apply.
run "remove_child_stage_one" {
  command = apply

  variables {
    alarms = {
      both = {
        description  = "Integration test composite. No action needed."
        alarm_rule   = "ALARM(a)"
        child_alarms = { a = run.children.alarm_arns["a"] }
      }
      quorum = {
        description  = "Integration test AT_LEAST composite. No action needed."
        alarm_rule   = "AT_LEAST(1, ALARM, (a))"
        child_alarms = { a = run.children.alarm_arns["a"] }
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["both"].alarm_rule == "ALARM(\"${run.children.alarm_arns["a"]}\")"
    error_message = "Stage one must leave a rule without child b."
  }
}

# Spec risk 2, stage two: child b can now be deleted.
run "remove_child_stage_two" {
  command = apply

  module {
    source = "../alarm"
  }

  variables {
    name = "cwcompchild"
    alarms = {
      a    = var.child_alarm
      gate = var.child_alarm
    }
  }

  assert {
    condition     = !contains(keys(output.alarm_arns), "b")
    error_message = "Child b must be deleted after no composite references it."
  }
}

# Spec OQ6: does PutCompositeAlarm accept an ssm-incidents response plan ARN in alarm_actions?
# The plan does not exist; if AWS rejects the call, read the error to tell a family rejection from a
# missing-resource rejection. Last run, so a failure here does not skip the runs above.
run "ssm_incidents_action" {
  command = apply

  variables {
    alarms = {
      both = {
        description   = "Integration test composite. No action needed."
        alarm_rule    = "ALARM(a)"
        child_alarms  = { a = run.children.alarm_arns["a"] }
        alarm_actions = ["arn:aws:ssm-incidents::${split(":", run.children.alarm_arns["a"])[4]}:response-plan/itest-dev-cwcomp-absent"]
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this["both"].alarm_actions) == 1
    error_message = "The ssm-incidents action must be accepted."
  }
}
