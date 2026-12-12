## 10. Checklist for a new or changed module

- [ ] `application`, `environment`, `name` present; `environment` validated
- [ ] `create` switch at the top level
- [ ] Alarms object with keys, thresholds and `disabled`; alarm keys documented
- [ ] Backup or native recovery on by default where supported (exemptions stated); retention configurable, 7-day default
- [ ] `kms` object with `create` and `existing` modes
- [ ] HA setting by environment where the service supports it
- [ ] Prod preconditions with fix-it messages
- [ ] No `region`; aliases only when needed
- [ ] `required_version` matches features used
- [ ] No plain-string secrets, no `data` secret reads
- [ ] Roles scoped from integrations, no unexplained `*`
- [ ] `permissions_boundary_arn` optional, default `null`
- [ ] `for_each`, `moved` and `removed` where relevant
- [ ] Baseline outputs, plus module-specific outputs in the README
- [ ] Tests, examples, README and CHANGELOG updated
