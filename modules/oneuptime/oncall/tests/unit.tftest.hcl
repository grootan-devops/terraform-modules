// Unit tests for oncall/, called directly with the normalized inputs the
// parent module (modules/oneuptime) would pass it. No OneUptime instance or API
// key: the mock provider answers every call, so `command = apply` only builds
// state in memory.
mock_provider "oneuptime" {}

// The provider checks that ids it is given are UUIDs, and the mock provider's
// own ids are random strings: give each resource the tests create its own UUID.
override_resource {
  target = oneuptime_on_call_policy.this["platform"]
  values = { id = "71479947-bb73-591c-8051-87e1a8a6a6d5" }
}
override_resource {
  target = oneuptime_on_call_policy.this["application"]
  values = { id = "d333a9ec-9f45-5448-818a-14452392946b" }
}
override_resource {
  target = oneuptime_on_call_policy_schedule.this["platform"]
  values = { id = "bc218250-9f8e-5376-96da-204394cf5bcd" }
}
override_resource {
  target = oneuptime_on_call_policy_schedule.this["application"]
  values = { id = "db3469b5-8ba3-542e-946c-b4301e0615e3" }
}
override_resource {
  target = oneuptime_escalation_rule.this["platform"]
  values = { id = "5b20638b-a5d6-5008-b8f9-f20e4c3df36f" }
}
override_resource {
  target = oneuptime_escalation_rule.this["application"]
  values = { id = "43014717-fad2-5057-afc1-540c4a603e69" }
}

variables {
  // What modules/oneuptime/locals.tf derives from
  //   rbac_component_mapping = { platform = ["devops"], application = ["developers", "devops"] }
  component_definitions = {
    "platform" = {
      groups      = ["devops"]
      label_names = ["platform", "devops"]
    }
    "application" = {
      groups      = ["developers", "devops"]
      label_names = ["application", "developers", "devops"]
    }
  }

  label_ids = {
    "core"        = "e476c4a4-cc86-5f6e-ae25-e8454e1b705c"
    "platform"    = "6d82496a-fa73-5eb9-b53b-f4c238215a6e"
    "application" = "cb5b72e1-9dd3-5876-9e5f-ff3f4c904968"
    "devops"      = "52e66ab4-f302-5e9f-b1f2-caffa57a09cc"
    "developers"  = "4de13809-4246-5728-88a6-ad8e29ac227a"
  }

  team_ids = {
    "devops"     = "4f90349a-2b4f-5e9f-8959-78dd2ae57c65"
    "developers" = "e455cbec-96a1-547e-a842-07dfbf4e94fb"
  }

  // The shipped defaults in modules/oneuptime/variables-oncall.tf.
  on_call_policy_config = {
    repeat_policy_if_no_one_acknowledges             = true
    repeat_policy_if_no_one_acknowledges_no_of_times = 10
  }

  on_call_escalation_rules = {
    escalate_after_in_minutes = 10
    order                     = 1
  }

  // Schedules are off unless a component asks; both ask here so the schedule
  // and layer runs below have something to check.
  on_call_overrides = {
    "platform"    = { schedule_enabled = true }
    "application" = { schedule_enabled = true }
  }

  // on_call_schedule_layer_config = {} after the parent's optional() defaults.
  on_call_schedule_layer_config = {
    starts_at     = "2026-01-01T00:00:00.000Z"
    hand_off_time = "2026-01-01T09:00:00.000Z"
    order         = 1
    rotation = {
      interval_type  = "Week"
      interval_count = 1
    }
    restriction = {
      type   = "None"
      daily  = null
      weekly = []
    }
  }
}

run "one_on_call_setup_per_component" {
  command = plan

  assert {
    condition = alltrue([
      for instances in [
        oneuptime_on_call_policy.this,
        oneuptime_on_call_policy_owner_rule.this,
        oneuptime_escalation_rule.this,
        oneuptime_on_call_policy_schedule.this,
        oneuptime_schedules_on_call_duty_escalation_rule.this,
        oneuptime_on_call_schedule_layer.this,
      ] : toset(keys(instances)) == toset(["platform", "application"])
    ])
    error_message = "Expected exactly one policy, owner rule, escalation rule, schedule, binding and layer per component."
  }
}

run "resources_are_named_after_the_component" {
  command = plan

  assert {
    condition     = oneuptime_on_call_policy.this["platform"].name == "platform-oncall-policy"
    error_message = "On-call policy should be named \"<component>-oncall-policy\"."
  }

  assert {
    condition     = oneuptime_on_call_policy.this["platform"].description == "oncall policy for component platform"
    error_message = "On-call policy description should be \"oncall policy for component <component>\"."
  }

  assert {
    condition     = oneuptime_on_call_policy_owner_rule.this["application"].name == "application-oncall-policy-owner-rule"
    error_message = "Owner rule should be named \"<component>-oncall-policy-owner-rule\"."
  }

  assert {
    condition     = oneuptime_on_call_policy_owner_rule.this["application"].description == "oncall policy owner rule for component application"
    error_message = "Owner rule description should be \"oncall policy owner rule for component <component>\"."
  }

  assert {
    condition     = oneuptime_escalation_rule.this["platform"].name == "platform-oncall-policy-escalation-rule"
    error_message = "Escalation rule should be named \"<component>-oncall-policy-escalation-rule\"."
  }

  assert {
    condition     = oneuptime_escalation_rule.this["platform"].description == "oncall policy escalation rules for component platform"
    error_message = "Escalation rule description should name the component."
  }

  assert {
    condition     = oneuptime_on_call_policy_schedule.this["application"].name == "application-oncall-schedule"
    error_message = "Schedule should be named \"<component>-oncall-schedule\"."
  }

  assert {
    condition     = oneuptime_on_call_policy_schedule.this["application"].description == "On-call schedule for application"
    error_message = "Schedule description should be \"On-call schedule for <component>\"."
  }

  assert {
    condition     = oneuptime_on_call_schedule_layer.this["application"].name == "application-oncall-schedule-layer"
    error_message = "Schedule layer should be named \"<component>-oncall-schedule-layer\"."
  }
}

run "policies_carry_component_and_group_labels_and_every_owning_team" {
  command = plan

  assert {
    condition     = oneuptime_on_call_policy.this["application"].labels == toset(["cb5b72e1-9dd3-5876-9e5f-ff3f4c904968", "4de13809-4246-5728-88a6-ad8e29ac227a", "52e66ab4-f302-5e9f-b1f2-caffa57a09cc"])
    error_message = "The application policy should carry the component label plus both group labels."
  }

  assert {
    condition     = oneuptime_on_call_policy.this["platform"].labels == toset(["6d82496a-fa73-5eb9-b53b-f4c238215a6e", "52e66ab4-f302-5e9f-b1f2-caffa57a09cc"])
    error_message = "The platform policy should carry the component label plus the devops label."
  }

  assert {
    condition     = oneuptime_on_call_policy_owner_rule.this["application"].on_call_duty_policy_labels == toset(["cb5b72e1-9dd3-5876-9e5f-ff3f4c904968", "4de13809-4246-5728-88a6-ad8e29ac227a", "52e66ab4-f302-5e9f-b1f2-caffa57a09cc"])
    error_message = "The application owner rule should match on the component label plus both group labels."
  }

  assert {
    condition     = oneuptime_on_call_policy_owner_rule.this["application"].owner_teams == toset(["e455cbec-96a1-547e-a842-07dfbf4e94fb", "4f90349a-2b4f-5e9f-8959-78dd2ae57c65"])
    error_message = "A component owned by two groups should get one owner rule naming both teams."
  }

  assert {
    condition     = oneuptime_on_call_policy_owner_rule.this["platform"].owner_teams == toset(["4f90349a-2b4f-5e9f-8959-78dd2ae57c65"])
    error_message = "The platform owner rule should name the devops team only."
  }
}

run "default_timings_flow_through" {
  command = plan

  assert {
    condition = alltrue([
      for policy in oneuptime_on_call_policy.this :
      policy.repeat_policy_if_no_one_acknowledges == true
      && policy.repeat_policy_if_no_one_acknowledges_no_of_times == 10
    ])
    error_message = "Policies should repeat 10 times when nobody acknowledges."
  }

  assert {
    condition = alltrue([
      for rule in oneuptime_escalation_rule.this :
      rule.escalate_after_in_minutes == 10 && rule.order == 1
    ])
    error_message = "Escalation rules should escalate after 10 minutes at order 1."
  }

  assert {
    condition = alltrue([
      for layer in oneuptime_on_call_schedule_layer.this :
      layer.starts_at == "2026-01-01T00:00:00.000Z"
      && layer.hand_off_time == "2026-01-01T09:00:00.000Z"
      && layer.order == 1
    ])
    error_message = "Schedule layers should take starts_at, hand_off_time and order from on_call_schedule_layer_config."
  }
}

run "default_layer_is_a_weekly_unrestricted_rotation_in_the_wire_format" {
  command = plan

  assert {
    condition = jsondecode(oneuptime_on_call_schedule_layer.this["platform"].rotation) == {
      _type = "Recurring"
      value = {
        intervalType  = "Week"
        intervalCount = { _type = "PositiveNumber", value = 1 }
      }
    }
    error_message = "rotation should be the tagged Recurring value with a PositiveNumber interval count."
  }

  assert {
    condition     = jsondecode(oneuptime_on_call_schedule_layer.this["platform"].restriction_times)._type == "RestrictionTimes"
    error_message = "restriction_times should be tagged _type = \"RestrictionTimes\"."
  }

  assert {
    condition     = jsondecode(oneuptime_on_call_schedule_layer.this["platform"].restriction_times).value.restictionType == "None"
    error_message = "restriction type should be sent under the upstream (misspelt) key restictionType."
  }

  assert {
    condition     = !contains(keys(jsondecode(oneuptime_on_call_schedule_layer.this["platform"].restriction_times).value), "restrictionType")
    error_message = "The correctly spelt restrictionType key is ignored by OneUptime and should not be sent."
  }

  assert {
    condition     = jsondecode(oneuptime_on_call_schedule_layer.this["platform"].restriction_times).value.dayRestrictionTimes == null
    error_message = "An unrestricted layer should send no daily window."
  }

  assert {
    condition     = jsondecode(oneuptime_on_call_schedule_layer.this["platform"].restriction_times).value.weeklyRestrictionTimes == []
    error_message = "weeklyRestrictionTimes should be an empty list, never null, on an unrestricted layer."
  }

  assert {
    condition = (
      oneuptime_on_call_schedule_layer.this["platform"].rotation == oneuptime_on_call_schedule_layer.this["application"].rotation
      && oneuptime_on_call_schedule_layer.this["platform"].restriction_times == oneuptime_on_call_schedule_layer.this["application"].restriction_times
    )
    error_message = "Every component's layer should share the same rotation and restriction."
  }
}

run "daily_restriction_and_custom_timings" {
  command = plan

  variables {
    on_call_policy_config = {
      repeat_policy_if_no_one_acknowledges             = false
      repeat_policy_if_no_one_acknowledges_no_of_times = 5
    }

    on_call_escalation_rules = {
      escalate_after_in_minutes = 10
      order                     = 2
    }

    on_call_schedule_layer_config = {
      starts_at     = "2026-03-01T00:00:00.000Z"
      hand_off_time = "2026-03-01T08:00:00.000Z"
      order         = 3
      rotation = {
        interval_type  = "Day"
        interval_count = 2
      }
      restriction = {
        type = "Daily"
        daily = {
          start_time = "2026-01-01T09:00:00.000Z"
          end_time   = "2026-01-01T17:00:00.000Z"
        }
        weekly = []
      }
    }
  }

  assert {
    condition = alltrue([
      for policy in oneuptime_on_call_policy.this :
      policy.repeat_policy_if_no_one_acknowledges == false
      && policy.repeat_policy_if_no_one_acknowledges_no_of_times == 5
    ])
    error_message = "on_call_policy_config should reach every policy."
  }

  assert {
    condition = alltrue([
      for rule in oneuptime_escalation_rule.this :
      rule.escalate_after_in_minutes == 10 && rule.order == 2
    ])
    error_message = "on_call_escalation_rules should reach every escalation rule."
  }

  assert {
    condition = alltrue([
      for layer in oneuptime_on_call_schedule_layer.this :
      layer.starts_at == "2026-03-01T00:00:00.000Z"
      && layer.hand_off_time == "2026-03-01T08:00:00.000Z"
      && layer.order == 3
    ])
    error_message = "Custom starts_at, hand_off_time and order should reach every layer."
  }

  assert {
    condition = jsondecode(oneuptime_on_call_schedule_layer.this["application"].rotation).value == {
      intervalType  = "Day"
      intervalCount = { _type = "PositiveNumber", value = 2 }
    }
    error_message = "rotation should carry the configured interval type and count."
  }

  assert {
    condition = jsondecode(oneuptime_on_call_schedule_layer.this["application"].restriction_times).value == {
      restictionType = "Daily"
      dayRestrictionTimes = {
        startTime = "2026-01-01T09:00:00.000Z"
        endTime   = "2026-01-01T17:00:00.000Z"
      }
      weeklyRestrictionTimes = []
    }
    error_message = "A Daily restriction should send dayRestrictionTimes and still an empty weeklyRestrictionTimes list."
  }
}

run "weekly_restriction_sends_every_window" {
  command = plan

  variables {
    on_call_schedule_layer_config = {
      starts_at     = "2026-01-01T00:00:00.000Z"
      hand_off_time = "2026-01-01T09:00:00.000Z"
      order         = 1
      rotation = {
        interval_type  = "Week"
        interval_count = 1
      }
      restriction = {
        type  = "Weekly"
        daily = null
        weekly = [
          {
            start_day  = "Monday"
            end_day    = "Friday"
            start_time = "2026-01-01T09:00:00.000Z"
            end_time   = "2026-01-01T17:00:00.000Z"
          },
          {
            start_day  = "Saturday"
            end_day    = "Sunday"
            start_time = "2026-01-01T10:00:00.000Z"
            end_time   = "2026-01-01T14:00:00.000Z"
          },
        ]
      }
    }
  }

  assert {
    condition     = jsondecode(oneuptime_on_call_schedule_layer.this["platform"].restriction_times).value.restictionType == "Weekly"
    error_message = "A Weekly restriction should be sent as restictionType = \"Weekly\"."
  }

  assert {
    condition     = jsondecode(oneuptime_on_call_schedule_layer.this["platform"].restriction_times).value.dayRestrictionTimes == null
    error_message = "A Weekly restriction should send no daily window."
  }

  assert {
    condition = jsondecode(oneuptime_on_call_schedule_layer.this["platform"].restriction_times).value.weeklyRestrictionTimes == [
      {
        startDay  = "Monday"
        endDay    = "Friday"
        startTime = "2026-01-01T09:00:00.000Z"
        endTime   = "2026-01-01T17:00:00.000Z"
      },
      {
        startDay  = "Saturday"
        endDay    = "Sunday"
        startTime = "2026-01-01T10:00:00.000Z"
        endTime   = "2026-01-01T14:00:00.000Z"
      },
    ]
    error_message = "Every weekly window should be sent, in order, with camelCase keys."
  }
}

run "escalation_rule_pages_the_components_schedule" {
  command = apply

  assert {
    condition = alltrue([
      for key, rule in oneuptime_escalation_rule.this :
      rule.on_call_duty_policy_id == oneuptime_on_call_policy.this[key].id
    ])
    error_message = "Each escalation rule should belong to its own component's policy."
  }

  assert {
    condition = alltrue([
      for key, binding in oneuptime_schedules_on_call_duty_escalation_rule.this :
      binding.on_call_duty_policy_id == oneuptime_on_call_policy.this[key].id
      && binding.on_call_duty_policy_escalation_rule_id == oneuptime_escalation_rule.this[key].id
      && binding.on_call_duty_policy_schedule_id == oneuptime_on_call_policy_schedule.this[key].id
    ])
    error_message = "Each binding should tie a component's escalation rule to that same component's schedule."
  }

  assert {
    condition = alltrue([
      for key, layer in oneuptime_on_call_schedule_layer.this :
      layer.on_call_duty_policy_schedule_id == oneuptime_on_call_policy_schedule.this[key].id
    ])
    error_message = "Each layer should sit on its own component's schedule."
  }

  assert {
    condition     = output.on_call_policy_ids == { for key, policy in oneuptime_on_call_policy.this : key => policy.id }
    error_message = "on_call_policy_ids should map each component to its policy id."
  }

  assert {
    condition     = output.on_call_schedule_ids == { for key, schedule in oneuptime_on_call_policy_schedule.this : key => schedule.id }
    error_message = "on_call_schedule_ids should map each component to its schedule id."
  }
}

run "escalation_rule_pages_every_owning_team" {
  command = plan

  assert {
    condition = (
      toset(keys(oneuptime_team_on_call_duty_escalation_rule.this)) == toset(["platform.devops", "application.developers", "application.devops"])
      && oneuptime_team_on_call_duty_escalation_rule.this["application.developers"].team_id == "e455cbec-96a1-547e-a842-07dfbf4e94fb"
      && oneuptime_team_on_call_duty_escalation_rule.this["platform.devops"].team_id == "4f90349a-2b4f-5e9f-8959-78dd2ae57c65"
    )
    error_message = "Each component's escalation rule should page every group that owns the component, one entry per component and group."
  }
}

run "a_component_override_replaces_only_its_own_timings" {
  command = plan

  variables {
    on_call_overrides = {
      "platform" = {
        escalate_after_in_minutes            = 5
        repeat_policy_if_no_one_acknowledges = false
      }
    }
  }

  assert {
    condition = (
      oneuptime_escalation_rule.this["platform"].escalate_after_in_minutes == 5
      && oneuptime_on_call_policy.this["platform"].repeat_policy_if_no_one_acknowledges == false
      && oneuptime_on_call_policy.this["platform"].repeat_policy_if_no_one_acknowledges_no_of_times == 10
    )
    error_message = "An override should replace the fields it sets, including false, and keep the stack-wide value for the rest."
  }

  assert {
    condition = (
      oneuptime_escalation_rule.this["application"].escalate_after_in_minutes == 10
      && oneuptime_on_call_policy.this["application"].repeat_policy_if_no_one_acknowledges == true
      && oneuptime_on_call_policy.this["application"].repeat_policy_if_no_one_acknowledges_no_of_times == 10
    )
    error_message = "A component without an override should keep the stack-wide timings."
  }
}

run "schedules_are_off_by_default" {
  command = apply

  variables {
    on_call_overrides = {}
  }

  assert {
    condition = (
      length(oneuptime_on_call_policy_schedule.this) == 0
      && length(oneuptime_on_call_schedule_layer.this) == 0
      && length(oneuptime_schedules_on_call_duty_escalation_rule.this) == 0
    )
    error_message = "Without schedule_enabled, no schedule, layer or schedule binding should be created."
  }

  assert {
    condition = (
      toset(keys(oneuptime_on_call_policy.this)) == toset(["platform", "application"])
      && toset(keys(oneuptime_escalation_rule.this)) == toset(["platform", "application"])
      && toset(keys(oneuptime_team_on_call_duty_escalation_rule.this)) == toset(["platform.devops", "application.developers", "application.devops"])
    )
    error_message = "Without schedules, every policy and escalation rule should still page its owning teams."
  }

  assert {
    condition     = output.on_call_schedule_ids == {}
    error_message = "on_call_schedule_ids should be empty when no component has a schedule."
  }
}

run "only_a_component_that_asks_gets_a_schedule" {
  command = apply

  variables {
    on_call_overrides = {
      "platform"    = { schedule_enabled = true }
      "application" = { escalate_after_in_minutes = 5 }
    }
  }

  assert {
    condition = alltrue([
      for instances in [
        oneuptime_on_call_policy_schedule.this,
        oneuptime_on_call_schedule_layer.this,
        oneuptime_schedules_on_call_duty_escalation_rule.this,
      ] : toset(keys(instances)) == toset(["platform"])
    ])
    error_message = "Only platform asked for a schedule; application's timing-only override should not create one."
  }

  assert {
    condition     = oneuptime_schedules_on_call_duty_escalation_rule.this["platform"].on_call_duty_policy_escalation_rule_id == oneuptime_escalation_rule.this["platform"].id
    error_message = "platform's schedule should be bound to platform's escalation rule."
  }

  assert {
    condition     = keys(output.on_call_schedule_ids) == ["platform"]
    error_message = "on_call_schedule_ids should list only the components with a schedule."
  }
}
