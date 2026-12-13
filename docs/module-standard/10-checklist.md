## 10. Checklist for a new or changed module

- [ ] `application`, `environment`, `name` present; `environment` validated as a label
- [ ] No default or precondition depends on `environment`
- [ ] No top-level `create`; optional resources have a switch in their own object (`alarms.create`, `kms.create`); always-needed resources (for example the SQS DLQ) are always created
- [ ] Alarms object with `create` (default off), `sns_topic_arn`, `disabled` and `thresholds`; alarm keys documented
- [ ] Recovery: native where supported; SQS uses the DLQ with `dlq.message_retention_seconds` (7-day default, caller-configurable, capped at 14); exemptions stated
- [ ] `kms` object with `create`, `key_id`, `administrator_arns` and `deletion_window_in_days`; `create = false` behaviour stated
- [ ] Integration inputs are ARN maps validated per type where the type comes from the ARN; the module writes the policies
- [ ] HA setting from the caller's input where the service supports it
- [ ] No `region`; aliases only when needed
- [ ] `required_version` matches features used
- [ ] No plain-string secrets, no `data` secret reads
- [ ] Roles scoped from integrations, no unexplained `*`
- [ ] `permissions_boundary_arn` optional, default `null`
- [ ] `for_each` for every collection; no `moved`/`removed` shims (breaking changes accepted)
- [ ] Baseline outputs, plus module-specific outputs in the README
- [ ] Tests, examples, README and CHANGELOG updated
