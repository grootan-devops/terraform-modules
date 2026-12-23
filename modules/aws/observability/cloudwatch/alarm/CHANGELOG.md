# Changelog: `observability/cloudwatch/alarm`

Releases are tagged `aws/observability/cloudwatch/alarm/v<semver>`.

## Unreleased

New module. Creates metric alarms, composite alarms and mute rules.

Replaces `observability/cloudwatch/composite-alarm`, which is removed. To move a call:

- `alarms` becomes `composite_alarms`, and `alarm_rule` becomes `rule`.
- `child_alarms` becomes `other_alarms`. Alarms of the same call need no entry: use their key in `rule`.
- `actions_suppressor` becomes `suppressor`, with `wait_seconds` and `extension_seconds`.

Changes since the first version of this module, which was never released:

- `alarms` is unchanged.
- `mute_rules[*].alarm_keys` accepts composite alarms too.
- `alarm_arns` and `alarm_names` hold both kinds of alarms. `mute_rule_arns` and `mute_rule_names` are removed.
