mock_provider "aws" {
  mock_resource "aws_cloudwatch_composite_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mock"
    }
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "health"

  # Test-only building blocks, merged into the alarms input of each run.
  base_alarm = {
    description = "The orders API is unhealthy outside a deploy. Follow the orders runbook."
    alarm_rule  = "ALARM(cpu) AND NOT ALARM(deploy)"
    child_alarms = {
      cpu    = "orders-dev-api-cpu"
      deploy = "orders-dev-api-deploy"
    }
  }

  topic_arn  = "arn:aws:sns:us-east-1:111122223333:alerts"
  lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:pager"
  cpu_arn    = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-api-cpu"
}

# ---------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------

run "empty_alarms" {
  command = plan

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this) == 0
    error_message = "An empty alarms map must create no composite alarm."
  }

  assert {
    condition     = output.alarm_arns == {} && output.alarm_names == {}
    error_message = "Both outputs must be empty maps."
  }
}

run "alarm_name_and_defaults" {
  command = plan

  variables {
    alarms = {
      service_health = var.base_alarm
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["service_health"].alarm_name == "orders-dev-health-service_health"
    error_message = "Composite alarm name must be <application>-<environment>-<name>-<key>."
  }

  assert {
    condition = aws_cloudwatch_composite_alarm.this["service_health"].tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-health-service_health"
      ManagedBy   = "Terraform"
    })
    error_message = "Default tags must be the four mandatory tags, with Name equal to the alarm name."
  }

  assert {
    condition     = output.alarm_names["service_health"] == "orders-dev-health-service_health"
    error_message = "alarm_names must map the key to the alarm name."
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["service_health"].alarm_description == var.base_alarm.description
    error_message = "description must map to alarm_description."
  }
}

run "caller_tags" {
  command = plan

  variables {
    tags = {
      Team = "payments"
    }
    alarms = {
      service_health = var.base_alarm
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["service_health"].tags["Team"] == "payments"
    error_message = "Caller tags must be applied."
  }
}

run "tag_precedence" {
  command = plan

  variables {
    tags = {
      Application = "other"
      Environment = "other"
      Name        = "other"
      ManagedBy   = "other"
    }
    alarms = {
      service_health = var.base_alarm
    }
  }

  assert {
    condition = aws_cloudwatch_composite_alarm.this["service_health"].tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-health-service_health"
      ManagedBy   = "Terraform"
    })
    error_message = "Mandatory tags must win over caller tags."
  }
}

run "environment_prod_same_defaults" {
  command = plan

  variables {
    environment   = "prod"
    sns_topic_arn = var.topic_arn
    alarms = {
      service_health = var.base_alarm
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["service_health"].alarm_name == "orders-prod-health-service_health"
    error_message = "Only the name and the Environment tag may change with environment."
  }

  assert {
    condition = alltrue([
      aws_cloudwatch_composite_alarm.this["service_health"].actions_enabled == true,
      aws_cloudwatch_composite_alarm.this["service_health"].alarm_actions == toset([var.topic_arn]),
      aws_cloudwatch_composite_alarm.this["service_health"].ok_actions == toset([var.topic_arn]),
      length(aws_cloudwatch_composite_alarm.this["service_health"].insufficient_data_actions) == 0,
      length(aws_cloudwatch_composite_alarm.this["service_health"].actions_suppressor) == 0,
      aws_cloudwatch_composite_alarm.this["service_health"].alarm_rule == "ALARM(\"orders-dev-api-cpu\") AND NOT ALARM(\"orders-dev-api-deploy\")",
    ])
    error_message = "Defaults must be the same in prod as in dev."
  }
}

run "long_name_at_limit" {
  command = plan

  variables {
    application = "${join("", [for i in range(48) : "abcde"])}ab"
    alarms = {
      k = var.base_alarm
    }
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this["k"].alarm_name) == 255
    error_message = "A rendered name of exactly 255 characters must pass untruncated."
  }
}

run "rule_rendering_names" {
  command = plan

  variables {
    alarms = {
      service_health = {
        description = "Rendering test."
        alarm_rule  = "(ALARM(cpu)  OR ALARM(cpu))\tAND NOT OK(deploy)"
        child_alarms = {
          cpu    = "orders api, cpu (p99) [high]"
          deploy = var.cpu_arn
        }
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["service_health"].alarm_rule == "(ALARM(\"orders api, cpu (p99) [high]\")  OR ALARM(\"orders api, cpu (p99) [high]\"))\tAND NOT OK(\"${var.cpu_arn}\")"
    error_message = "Keys must render as quoted names or ARNs, whitespace kept, repeated keys rendered each time."
  }
}

run "rule_rendering_at_least" {
  command = plan

  variables {
    alarms = {
      quorum = {
        description = "At least half of the hosts are not in ALARM."
        alarm_rule  = "AT_LEAST(50%, NOT ALARM, (a, b)) OR AT_LEAST(2, INSUFFICIENT_DATA, (a,b))"
        child_alarms = {
          a = "host-a"
          b = var.cpu_arn
        }
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["quorum"].alarm_rule == "AT_LEAST(50%, NOT ALARM, (\"host-a\", \"${var.cpu_arn}\")) OR AT_LEAST(2, INSUFFICIENT_DATA, (\"host-a\",\"${var.cpu_arn}\"))"
    error_message = "Each AT_LEAST list item must render quoted."
  }
}

run "rule_true_false_without_children" {
  command = plan

  variables {
    alarms = {
      always_ok = {
        description = "Placeholder rule used to break a dependency cycle."
        alarm_rule  = "FALSE"
      }
      grouped = {
        description = "Grouped constants."
        alarm_rule  = "NOT (TRUE AND (FALSE OR NOT NOT TRUE))"
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["always_ok"].alarm_rule == "FALSE" && aws_cloudwatch_composite_alarm.this["grouped"].alarm_rule == "NOT (TRUE AND (FALSE OR NOT NOT TRUE))"
    error_message = "Rules without children must pass through unchanged."
  }
}

run "element_limit_at_500" {
  command = plan

  variables {
    alarms = {
      wide = {
        description  = "500 elements exactly."
        alarm_rule   = "${join(" OR ", [for i in range(166) : "ALARM(a)"])} OR TRUE OR TRUE"
        child_alarms = { a = "x" }
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this) == 1
    error_message = "A rule of exactly 500 elements must pass."
  }
}

run "long_not_chain" {
  command = plan

  variables {
    alarms = {
      deep = {
        description = "2000 NOT operators before one constant."
        alarm_rule  = "${join("", [for i in range(1000) : "NOT NOT "])}TRUE"
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this) == 1
    error_message = "A long but valid rule must pass the structure check."
  }
}

run "default_actions" {
  command = plan

  variables {
    sns_topic_arn = var.topic_arn
    alarms = {
      service_health = var.base_alarm
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["service_health"].alarm_actions == toset([var.topic_arn]) && aws_cloudwatch_composite_alarm.this["service_health"].ok_actions == toset([var.topic_arn])
    error_message = "alarm_actions and ok_actions must default to [sns_topic_arn]."
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this["service_health"].insufficient_data_actions) == 0
    error_message = "insufficient_data_actions must default to []."
  }
}

run "default_actions_without_topic" {
  command = plan

  variables {
    alarms = {
      service_health = var.base_alarm
    }
  }

  assert {
    condition = alltrue([
      length(aws_cloudwatch_composite_alarm.this["service_health"].alarm_actions) == 0,
      length(aws_cloudwatch_composite_alarm.this["service_health"].ok_actions) == 0,
      length(aws_cloudwatch_composite_alarm.this["service_health"].insufficient_data_actions) == 0,
    ])
    error_message = "With sns_topic_arn = null every action list must be empty."
  }
}

run "override_actions" {
  command = plan

  variables {
    sns_topic_arn = var.topic_arn
    alarms = {
      service_health = merge(var.base_alarm, {
        alarm_actions             = [var.lambda_arn, "arn:aws:ssm-incidents::111122223333:response-plan/orders", "arn:aws:ssm:us-east-1:111122223333:opsitem:2#CATEGORY=Availability"]
        ok_actions                = []
        insufficient_data_actions = [var.topic_arn, var.topic_arn]
      })
    }
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this["service_health"].alarm_actions) == 3 && contains(aws_cloudwatch_composite_alarm.this["service_health"].alarm_actions, var.lambda_arn)
    error_message = "A set alarm_actions list must replace the default."
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this["service_health"].ok_actions) == 0
    error_message = "ok_actions = [] must clear the default."
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["service_health"].insufficient_data_actions == toset([var.topic_arn])
    error_message = "insufficient_data_actions must use the per-alarm list."
  }
}

run "suppressor_defaults" {
  command = plan

  variables {
    alarms = {
      suppressed = merge(var.base_alarm, {
        actions_suppressor = {
          alarm = "orders-dev-maintenance"
        }
      })
      plain = var.base_alarm
    }
  }

  assert {
    condition = alltrue([
      aws_cloudwatch_composite_alarm.this["suppressed"].actions_suppressor[0].alarm == "orders-dev-maintenance",
      aws_cloudwatch_composite_alarm.this["suppressed"].actions_suppressor[0].wait_period == 60,
      aws_cloudwatch_composite_alarm.this["suppressed"].actions_suppressor[0].extension_period == 60,
    ])
    error_message = "actions_suppressor periods must default to 60 seconds."
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this["plain"].actions_suppressor) == 0
    error_message = "No actions_suppressor block without a suppressor."
  }
}

run "suppressor_values" {
  command = plan

  variables {
    alarms = {
      suppressed = merge(var.base_alarm, {
        actions_suppressor = {
          alarm            = var.cpu_arn
          wait_period      = 0
          extension_period = 3600
        }
      })
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["suppressed"].actions_suppressor[0].wait_period == 0 && aws_cloudwatch_composite_alarm.this["suppressed"].actions_suppressor[0].extension_period == 3600
    error_message = "actions_suppressor periods must pass through."
  }
}

run "actions_enabled" {
  command = plan

  variables {
    alarms = {
      on  = var.base_alarm
      off = merge(var.base_alarm, { actions_enabled = false })
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["on"].actions_enabled == true && aws_cloudwatch_composite_alarm.this["off"].actions_enabled == false
    error_message = "actions_enabled must default to true and pass through."
  }
}

run "independent_children" {
  command = plan

  variables {
    alarms = {
      first = {
        description  = "First."
        alarm_rule   = "ALARM(cpu)"
        child_alarms = { cpu = "first-cpu" }
      }
      second = {
        description  = "Second."
        alarm_rule   = "ALARM(cpu)"
        child_alarms = { cpu = "second-cpu" }
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["first"].alarm_rule == "ALARM(\"first-cpu\")" && aws_cloudwatch_composite_alarm.this["second"].alarm_rule == "ALARM(\"second-cpu\")"
    error_message = "Each composite must resolve keys against its own child_alarms."
  }
}

run "outputs_keys" {
  command = apply

  variables {
    alarms = {
      service_health = var.base_alarm
      quorum = {
        description  = "Quorum."
        alarm_rule   = "ALARM(a)"
        child_alarms = { a = "host-a" }
      }
    }
  }

  override_resource {
    target          = aws_cloudwatch_composite_alarm.this["service_health"]
    values = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-health-service_health"
    }
  }

  override_resource {
    target          = aws_cloudwatch_composite_alarm.this["quorum"]
    values = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-health-quorum"
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["service_health", "quorum"]) && toset(keys(output.alarm_names)) == toset(["service_health", "quorum"])
    error_message = "Outputs must be keyed by the alarms keys."
  }

  assert {
    condition     = output.alarm_arns["service_health"] == "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-health-service_health" && output.alarm_arns["quorum"] == "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-health-quorum"
    error_message = "alarm_arns must map each key to its composite alarm ARN."
  }
}

# ---------------------------------------------------------------------------
# Negative runs: identity, tags and topic
# ---------------------------------------------------------------------------

run "environment_qa_fails" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "application_empty_fails" {
  command = plan

  variables {
    application = " "
  }

  expect_failures = [var.application]
}

run "application_control_character_fails" {
  command = plan

  variables {
    application = "orders\u0007"
  }

  expect_failures = [var.application]
}

run "name_empty_fails" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "name_control_character_fails" {
  command = plan

  variables {
    name = "health\tcheck"
  }

  expect_failures = [var.name]
}

run "tags_over_46_fails" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix_fails" {
  command = plan

  variables {
    tags = {
      "AWS:team" = "x"
    }
  }

  expect_failures = [var.tags]
}

run "sns_topic_arn_bad_fails" {
  command = plan

  variables {
    sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:alerts"
  }

  expect_failures = [var.sns_topic_arn]
}

# ---------------------------------------------------------------------------
# Negative runs: keys, names and descriptions (V05, V06, V08)
# ---------------------------------------------------------------------------

run "v05_bad_key_fails" {
  command = plan

  variables {
    alarms = {
      Bad-Key = var.base_alarm
    }
  }

  expect_failures = [var.alarms]
}

run "v06_name_over_255_fails" {
  command = plan

  variables {
    application = "${join("", [for i in range(48) : "abcde"])}ab"
    alarms = {
      kk = var.base_alarm
    }
  }

  expect_failures = [var.alarms]
}

run "v08_empty_description_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { description = " " })
    }
  }

  expect_failures = [var.alarms]
}

run "v08_long_description_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { description = join("", [for i in range(205) : "abcde"]) })
    }
  }

  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------
# Negative runs: rule length, tokens and identifiers (V09 to V12)
# ---------------------------------------------------------------------------

run "v09_empty_rule_fails" {
  command = plan

  variables {
    alarms = {
      service_health = {
        description = "Empty rule."
        alarm_rule  = ""
      }
    }
  }

  expect_failures = [var.alarms]
}

run "v09_leading_space_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = " ALARM(cpu) AND NOT ALARM(deploy)" })
    }
  }

  expect_failures = [var.alarms]
}

run "v09_trailing_space_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "ALARM(cpu) AND NOT ALARM(deploy)\n" })
    }
  }

  expect_failures = [var.alarms]
}

run "v09_rule_over_10240_fails" {
  command = plan

  variables {
    alarms = {
      service_health = {
        description = "Key-form rule over 10240 characters."
        alarm_rule  = join(" OR ", [for i in range(641) : "TRUE OR TRUE"])
      }
    }
  }

  expect_failures = [var.alarms]
}

run "v10_quoted_name_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "ALARM(\"orders-dev-api-cpu\") AND NOT ALARM(deploy) OR ALARM(cpu)" })
    }
  }

  expect_failures = [var.alarms]
}

run "v10_quoted_key_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "ALARM(\"cpu\") AND NOT ALARM(deploy)" })
    }
  }

  expect_failures = [var.alarms]
}

run "v10_hyphen_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "ALARM(cpu) AND NOT ALARM(deploy) - TRUE" })
    }
  }

  expect_failures = [var.alarms]
}

run "v11_unknown_key_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "ALARM(cpu) AND NOT ALARM(deploy) AND ALARM(mem)" })
    }
  }

  expect_failures = [var.alarms]
}

run "v11_lower_case_keyword_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "alarm(cpu) AND NOT ALARM(deploy)" })
    }
  }

  expect_failures = [var.alarms]
}

run "v12_unused_child_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "ALARM(cpu)" })
    }
  }

  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------
# Negative runs: children (V13, V14)
# ---------------------------------------------------------------------------

run "v13_over_100_children_fails" {
  command = plan

  variables {
    alarms = {
      wide = {
        description  = "101 children."
        alarm_rule   = join(" OR ", [for i in range(101) : "ALARM(c${i})"])
        child_alarms = { for i in range(101) : "c${i}" => "child-${i}" }
      }
    }
  }

  expect_failures = [var.alarms]
}

run "v13_bad_child_key_fails" {
  command = plan

  variables {
    alarms = {
      service_health = {
        description  = "Upper-case child key."
        alarm_rule   = "ALARM(Cpu)"
        child_alarms = { Cpu = "orders-dev-api-cpu" }
      }
    }
  }

  expect_failures = [var.alarms]
}

run "v14_child_name_too_long_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, {
        child_alarms = {
          cpu    = join("", [for i in range(52) : "abcde"])
          deploy = "orders-dev-api-deploy"
        }
      })
    }
  }

  expect_failures = [var.alarms]
}

run "v14_child_name_quote_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, {
        child_alarms = {
          cpu    = "orders \"cpu\""
          deploy = "orders-dev-api-deploy"
        }
      })
    }
  }

  expect_failures = [var.alarms]
}

run "v14_child_malformed_arn_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, {
        child_alarms = {
          cpu    = "arn:aws:cloudwatch:us-east-1:1111:alarm:orders-dev-api-cpu"
          deploy = "orders-dev-api-deploy"
        }
      })
    }
  }

  expect_failures = [var.alarms]
}

run "v14_child_other_service_arn_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, {
        child_alarms = {
          cpu    = "arn:aws:sns:us-east-1:111122223333:alerts"
          deploy = "orders-dev-api-deploy"
        }
      })
    }
  }

  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------
# Negative runs: structure, parentheses and size (V15 to V17)
# ---------------------------------------------------------------------------

run "v15_dangling_and_fails" {
  command = plan

  variables {
    alarms = {
      service_health = {
        description  = "Dangling AND."
        alarm_rule   = "ALARM(cpu) AND"
        child_alarms = { cpu = "orders-dev-api-cpu" }
      }
    }
  }

  expect_failures = [var.alarms]
}

run "v15_or_or_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "ALARM(cpu) OR OR ALARM(deploy)" })
    }
  }

  expect_failures = [var.alarms]
}

run "v15_adjacent_atoms_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "ALARM(cpu) ALARM(deploy)" })
    }
  }

  expect_failures = [var.alarms]
}

run "v15_empty_parentheses_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "ALARM(cpu) AND NOT ALARM(deploy) OR ()" })
    }
  }

  expect_failures = [var.alarms]
}

run "v15_at_least_bad_state_fails" {
  command = plan

  variables {
    alarms = {
      quorum = {
        description  = "Bad state."
        alarm_rule   = "AT_LEAST(2, MAYBE, (a, b))"
        child_alarms = { a = "host-a", b = "host-b" }
      }
    }
  }

  expect_failures = [var.alarms]
}

run "v15_at_least_without_list_fails" {
  command = plan

  variables {
    alarms = {
      quorum = {
        description  = "No list."
        alarm_rule   = "AT_LEAST(1, ALARM, a, b)"
        child_alarms = { a = "host-a", b = "host-b" }
      }
    }
  }

  expect_failures = [var.alarms]
}

run "v15_function_without_parentheses_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "ALARM cpu AND NOT ALARM(deploy)" })
    }
  }

  expect_failures = [var.alarms]
}

run "v16_unclosed_parenthesis_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "(ALARM(cpu) AND NOT ALARM(deploy)" })
    }
  }

  expect_failures = [var.alarms]
}

run "v16_extra_closing_parenthesis_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "ALARM(cpu) AND NOT ALARM(deploy))" })
    }
  }

  expect_failures = [var.alarms]
}

run "v16_reversed_parentheses_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = ")ALARM(cpu) AND NOT ALARM(deploy)(" })
    }
  }

  expect_failures = [var.alarms]
}

run "v16_negative_depth_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, { alarm_rule = "ALARM(cpu)) OR (NOT ALARM(deploy)" })
    }
  }

  expect_failures = [var.alarms]
}

run "v17_over_500_elements_fails" {
  command = plan

  variables {
    alarms = {
      wide = {
        description  = "501 elements."
        alarm_rule   = "${join(" OR ", [for i in range(166) : "ALARM(a)"])} OR TRUE OR TRUE OR TRUE"
        child_alarms = { a = "x" }
      }
    }
  }

  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------
# Negative runs: actions and suppressor (V18 to V21)
# ---------------------------------------------------------------------------

run "v18_six_actions_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, {
        alarm_actions = [for i in range(6) : "arn:aws:sns:us-east-1:111122223333:alerts-${i}"]
      })
    }
  }

  expect_failures = [var.alarms]
}

run "v19_ssm_in_insufficient_data_actions_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, {
        insufficient_data_actions = ["arn:aws:ssm:us-east-1:111122223333:opsitem:2"]
      })
    }
  }

  expect_failures = [var.alarms]
}

run "v19_bad_alarm_action_family_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, {
        alarm_actions = ["arn:aws:autoscaling:us-east-1:111122223333:scalingPolicy:x:autoScalingGroupName/y:policyName/z"]
      })
    }
  }

  expect_failures = [var.alarms]
}

run "v19_alarm_action_over_1024_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, {
        alarm_actions = ["arn:aws:sns:us-east-1:111122223333:${join("", [for i in range(200) : "abcde"])}"]
      })
    }
  }

  expect_failures = [var.alarms]
}

run "v19_ok_action_over_1024_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, {
        ok_actions = ["arn:aws:lambda:us-east-1:111122223333:function:${join("", [for i in range(200) : "abcde"])}"]
      })
    }
  }

  expect_failures = [var.alarms]
}

run "v20_suppressor_malformed_alarm_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, {
        actions_suppressor = {
          alarm = "arn:aws:cloudwatch:us-east-1:111122223333:metric:orders"
        }
      })
    }
  }

  expect_failures = [var.alarms]
}

run "v21_negative_period_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, {
        actions_suppressor = {
          alarm       = "orders-dev-maintenance"
          wait_period = -1
        }
      })
    }
  }

  expect_failures = [var.alarms]
}

run "v21_fractional_period_fails" {
  command = plan

  variables {
    alarms = {
      service_health = merge(var.base_alarm, {
        actions_suppressor = {
          alarm            = "orders-dev-maintenance"
          extension_period = 1.5
        }
      })
    }
  }

  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------
# Negative run: rendered rule length (P1)
# ---------------------------------------------------------------------------

run "p1_rendered_rule_over_10240_fails" {
  command = plan

  variables {
    alarms = {
      wide = {
        description  = "Key form is short; the rendered rule is over 10240 characters."
        alarm_rule   = join(" OR ", [for i in range(45) : "ALARM(a)"])
        child_alarms = { a = join("", [for i in range(51) : "abcde"]) }
      }
    }
  }

  expect_failures = [aws_cloudwatch_composite_alarm.this]
}
