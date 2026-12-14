# Migration Guide

This document records the required consumer actions when upgrading between releases of this
library. It is the source of truth for upgrade behaviour: if a release is not described
here, upgrading to it requires no action beyond changing the `?ref=` tag.

To upgrade, apply every section after your pinned version up to the target, oldest first.
Newer sections are split into **Required** (the upgrade breaks or misbehaves without it),
**Recommended** (aligns an existing stack with the current standards) and **Verify**.

## Unreleased (Wave 0)

Applies to the next release only. Apply every item below that touches your stack.

### Required

- **Rewritten `security/kms`: inputs and outputs renamed.** Old way:

  ```hcl
  module "kms" {
    source              = ".../modules/aws/security/kms?ref=3.1.0"
    application         = "orders"
    environment         = "prod"
    name                = "data"
    customer_master_key_spec = "SYMMETRIC_DEFAULT"
    enable_key_rotation = true
    rotation_period_in_days = 365
    replica_key         = { create = true, region = "us-west-2" }
    policy_json         = data.aws_iam_policy_document.kms.json
  }
  output "key" { value = module.kms.key_arn }
  ```

  New way: the module needs both providers, typed inputs and the new output names.

  ```hcl
  module "kms" {
    source      = ".../modules/aws/security/kms?ref=<version>"
    providers   = { aws = aws, aws.replica = aws.replica }
    application = "orders"
    environment = "prod"
    name        = "data"
    key_spec    = "SYMMETRIC_DEFAULT"
    rotation    = { period_in_days = 365 }
    multi_region = true
    replica     = { create = true }
    administrator_arns = ["arn:aws:iam::111122223333:role/kms-admin"]
    key_user_arns      = { api = "arn:aws:iam::111122223333:role/orders-api" }
  }
  output "key" { value = module.kms.arn }
  ```

  Renames: `customer_master_key_spec` to `key_spec`; `enable_key_rotation` and `rotation_period_in_days` to
  `rotation`; `replica_key` to `replica` (no `region`: the replica Region is the `aws.replica` provider).
  Removed: `policy_json` (use `administrator_arns`, `key_user_arns`, `decrypt_only_arns`, `grant_user_arns`
  and `service_principals`) and `is_enabled`. Outputs: `key_arn` to `arn`, `key_id` to `id`,
  `replica_key_arn` to `replica_arn`.

- **Replica keys stay in the same module.** Old way: a replica was created by the module with a
  `region` value. New way: set `multi_region = true` and `replica = { create = true }`, and map `aws.replica`
  to a provider for the replica Region. There is no separate replica module.

- **Alias and key policy change.** The alias is now `alias/<application>-<environment>-<name>` (it was
  `alias/<name>-key`), so Terraform replaces the alias. Point consumers at the key `arn` output, not the alias
  name. The key policy is now inline on the key (no `aws_kms_key_policy`). Read the plan: the key is replaced
  only when `key_usage`, `key_spec` or `multi_region` changes.

- **Service modules take a key ARN; they do not create keys.** Create the key once at the stack root with
  `security/kms` and pass its `arn` as `kms_key_arn` to each service module. A service module does not call
  `security/kms` or any child of it.

- **Monitoring modules moved to observability.** Old path: `monitoring/cloudwatch/alarm`. New
  path: `modules/aws/observability/cloudwatch/alarm` (also `composite-alarm` and `log-group`). The old
  `samples/aws` tree was removed; a stack that used it switches to the module path, and there is no `moved` block.

### Verify

- `terraform plan` on a stack that used the old KMS module shows the alias replaced and no change to the
  key's `arn` unless `key_usage`, `key_spec` or `multi_region` changed. Stop and review if it shows the key
  replaced.
- `terraform validate` passes, which shows any old input name still in use.

## 3.1.0

No migration is required. This release only updates dependencies.

## 3.0.0

### Required

- **Use provider 18.x.** The OneUptime module needs `oneuptime/oneuptime` `>= 18.2.1, < 19.0.0`. Keep the
  stack's own provider pin inside that range and run `terraform init -upgrade`.
- **Give status page domains by id.** Replace `domain = { domain_name = "example.com", ... }` with
  `domain = { domain_id = "<id>", ... }`, using the id from OneUptime's Project Settings, Domains.
  `domain_name` is removed: the provider cannot look a domain up by name.
- **Rename uptime precision values.** `99% (One Decimal)` becomes `99.9% (One Decimal)` and
  `99% (Two Decimal)` becomes `99.99% (Two Decimal)` in `status_page_defaults` and status page,
  group and resource settings. `99% (No Decimal)` is unchanged.

### Verify

- `terraform plan` shows no changes to existing status page domains: the domain id is the same one
  the name lookup returned.

## 2.4.0

### Required

- **Remove `on_call_schedules_enabled`.** The input is gone; Terraform fails on an unknown argument.
- **Schedules are now off by default.** A stack that relied on the 2.1.0 or 2.2.0 default of one schedule
  per component sets `schedule_enabled = true` for each component that keeps one:

  ```hcl
  on_call_overrides = {
    "databases" = { schedule_enabled = true }
  }
  ```

### Verify

- A stack that had `on_call_schedules_enabled = false`: `terraform plan` shows no changes.
- A stack on the old default: the plan destroys the schedule, layer and binding of every component without
  `schedule_enabled = true`, and changes nothing else.

## 2.2.0

No required action: change `?ref=` to `2.2.0`. Schedules stay on by default.

### Recommended

- A stack that pages whole teams and keeps nobody in the schedules sets
  `on_call_schedules_enabled = false`, so OneUptime stops flagging the empty schedules.

### Verify

- With `on_call_schedules_enabled = false`, `terraform plan` destroys one `oneuptime_on_call_policy_schedule`,
  one `oneuptime_on_call_schedule_layer` and one `oneuptime_schedules_on_call_duty_escalation_rule` per
  component, and changes nothing else.

## 2.1.0

### Required

- **Incidents now page people.** With the defaults, every incident runs its component's on-call
  policy, which notifies the owning teams' members every 10 minutes, up to 10 times, until someone
  acknowledges it or it resolves. A stack that should not page sets `on_call_routing = { incidents = false }`.
  To keep the 2.0.x timings, set `on_call_escalation_rules = { escalate_after_in_minutes = 30 }` and
  `on_call_policy_config = { repeat_policy_if_no_one_acknowledges_no_of_times = 3 }`.

### Verify

- `terraform plan` adds one `oneuptime_incident_on_call_rule` per component and one
  `oneuptime_team_on_call_duty_escalation_rule` per component and owning group, and updates each
  on-call policy and escalation rule in place to the new timings unless the stack sets its own.
- Members of each owning team have notification rules in OneUptime; a team with no members, or members
  without rules, is paged without anyone hearing it.

## 2.0.1

No required action: change `?ref=` to `2.0.1`.

### Recommended

- Against OneUptime 14, give a status page's custom domain as `domain_id` (Project Settings,
  Domains) instead of `domain_name`: the name lookup fails there with "Invalid column on Domain -
  name". Nothing changes for a stack whose `domain_name` lookup already works.

### Verify

- `terraform plan` updates every `oneuptime_alert_grouping_rule` and
  `oneuptime_incident_grouping_rule` in place, once, from priority `1` (or whatever OneUptime moved
  it to) to its component's number: 10, 20, 30 and so on in component name order. A grouping rule
  created by hand in the same project that already holds one of those numbers moves one place.
- A status page given component `label_names` may show its owning groups' labels being added.
  OneUptime normally adds them already through the status page label rule, in which case the
  plan shows nothing.
- A status page that lists a group in `owner_group_names` which also owns one of its component
  labels shows that `oneuptime_status_page_team_owner` being destroyed: the status page owner rule
  keeps the group an owner. After the apply, check the page's owners in OneUptime and add the team
  again if an older server had not applied the rule to the page.
- A grouping rule or status page left tainted by a failed 2.0.0 apply against OneUptime 14 is
  replaced once; the next plan is clean.

## 2.0.0

### Required

- **The Teams template moved.** A stack that calls it changes the source from
  `//modules/oneuptime/modules/workflows-templates/teams-notification` to
  `//modules/oneuptime/workflows-templates/teams-notification` when it moves `?ref=` to `2.0.0`.

No state migration. The root module's calls keep their names (`module.monitors`,
`module.alerts`, …), so every resource address is unchanged, and the template creates no
resources. A stack that calls only `//modules/oneuptime` changes nothing but the tag.

### Recommended

- Update links into the OneUptime documentation: `modules/oneuptime/modules/<area>` is
  `modules/oneuptime/<area>`.
- Update links into the README's numbered sections: each is a page under `docs/` now, listed in
  the README's documentation table.
- Copy an example's `?ref=<version>` with the release your stack pins in place of `<version>`.

### Verify

- `terraform init -upgrade` installs the new release, and `terraform plan` shows no changes.

## 1.5.0

### Required

Every module now requires Terraform `>= 1.9.0`; `secrets-manager` keeps `>= 1.11.0`. Upgrade
Terraform in every pipeline and workstation that runs these stacks before changing the `?ref=`
tag: on 1.5–1.8, `terraform init` stops with "Unsupported Terraform Core version".

No state migration required. AWS module interfaces, resource addresses and runtime behaviour are
unchanged. This release adds `modules/oneuptime`.

### Recommended

- A stack running a local copy of the OneUptime module can point its module blocks at
  `git::https://github.com/grootan-devops/terraform-modules.git//modules/oneuptime?ref=1.5.0`
  and run `terraform init -upgrade`. Resource addresses do not change while the module block
  keeps its name.
- The published OneUptime module needs `oneuptime/oneuptime` `>= 13.0.6, < 14.0.0`. Keep the
  stack's own provider pin inside that range.
- The Teams notification template's `dashboard_url` now defaults to `https://oneuptime.com`.
  Set it explicitly for a self-hosted instance.
- Generated monitor criteria now create only what their preset promises: Offline opens an
  incident, Degraded raises an alert, Operational creates neither. A stack moved from a local
  copy sees an in-place `monitor_steps` update on every generated monitor. To keep an alert on
  Offline or an incident on Degraded, set `criteria.offline.create_alerts = true` or
  `criteria.degraded.create_incidents = true` on that monitor.

### Verify

- `terraform version` reports 1.9.0 or later wherever these stacks run.
- A plan for each environment shows no changes after the `?ref=` change.
- A stack moved from a local copy shows only the `monitor_steps` criteria updates above once
  `dashboard_url` is set to its instance.

## 1.4.0

No migration is required. This release only updates dependencies.

## 1.3.0

### Required

No state migration required. Module interfaces, resource addresses and runtime behaviour are
unchanged; change the `?ref=` tag only. This release adds the documentation index and the
consumption, provider-schema, state-migration, testing and other-provider guides.

### Recommended

None.

### Verify

- A plan for each environment shows no changes after the `?ref=` change.

## 1.2.0

No state migration required. Terraform module interfaces and runtime behavior remain unchanged. CI verification container is upgraded to `grootantech/toolkit:1.1.0` and reusable workflows are pinned to `github-ci-library` `@1.3.1`. The S3 `public_access_block` input remains accepted but has always been ignored; remove caller overrides that assume it can disable public access blocking.

KMS, Batch, EKS cluster, and RDS/Postgres no longer declare six unused context data sources. No managed resource address changes; consumers with existing state should review their next plan for data-source entry removal.

## 1.1.1

No migration is required. Only the PR verification container reference changes.

## 1.1.0

No migration is required. Terraform module interfaces remain unchanged.

## 1.0.0

No migration is required for the initial release.
