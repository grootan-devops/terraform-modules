## 10. Checklist for a new or changed module

Each item cites the section that owns the rule (see the rule ownership table in
[README.md](README.md#rule-ownership)). The checklist states no rule of its own.

- [ ] File layout: file 08 section 8.8
- [ ] Plan-time validation, each with an `expect_failures` test: file 08 section 8.9
- [ ] Required `application`, `environment`, `name`; `environment` as a label: file 02 section 2
- [ ] Switches (no top-level `create`, per-object switches, always-created resources): file 02 section 2
- [ ] Alarms object and documented keys: file 03 section 3.1
- [ ] Recovery, or a stated exemption: file 03 section 3.2 (SQS: file 09 section 8a.1)
- [ ] `kms_key_arn`, the inline key check, no key created, caller key policy statements in the README: file 03 section 3.3
- [ ] Baseline outputs (including `kms_key_arn`), module-specific outputs in the README: file 04
- [ ] Integration contracts: file 08 section 8.2
- [ ] IAM, `permissions_boundary_arn`, no guardrails: file 03 section 3.4
- [ ] HA: file 03 section 3.5
- [ ] Region, provider blocks and aliases: file 06 Region and providers
- [ ] `required_version` and provider floor: file 06
- [ ] Secrets: file 06 Secrets
- [ ] `for_each`, no backward compatibility, no `moved`/`removed`: file 05
- [ ] Names and tags: file 12
- [ ] Latest resources only: file 09 section 8a
- [ ] README sections: file 11
- [ ] Tests and examples (file 07), README and `CHANGELOG.md` (file 05) updated
