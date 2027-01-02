# Migration Guide

This document records the required consumer actions when upgrading between releases of this
library. It is the source of truth for upgrade behaviour: if a release is not described
here, upgrading to it requires no action beyond changing the `?ref=` tag.

To upgrade, apply every section after your pinned version up to the target, oldest first.
Newer sections are split into **Required** (the upgrade breaks or misbehaves without it),
**Recommended** (aligns an existing stack with the current standards) and **Verify**.

## 4.0.2

Nothing to change in your code. With a harness of `ai/agentcore/agent`, the plan shows one change for each agent: the policy of its role.

## 4.0.1

Nothing to change in your code. With `custom_headers` in `hosting/amplify`, the first plan shows 1 to add and 1 to change: the module sends the headers of
the app once more. After that the plan is empty.

## 4.0.0

All AWS modules are written again to the [module standard](docs/module-standard/README.md). **Almost every input and output has a new name, and
AWS makes many resources again.** So changing `?ref=` is not enough. OneUptime has no changes here.

### Required

1. **Stay on 3.1.0 until you have read this for each module that you use.** Both releases work side by side: move one module after the other.
2. Use Terraform `>= 1.17.0` and the provider `hashicorp/aws >= 6.75.0`.
3. For each module look up what happens to its resources:

| In 3.1.0 | Now | What happens |
| --- | --- | --- |
| `database/dynamodb` | [`database/dynamodb`](modules/aws/database/dynamodb/README.md#move-from-310) with steps | The table and its data stay when its name and keys stay |
| `database/rds/postgres` | [`database/rds/instance`](modules/aws/database/rds/instance/README.md#move-from-310) with steps | The database stays when you follow the steps. Make a snapshot first |
| `database/rds/proxy` | [`database/rds/proxy`](modules/aws/database/rds/proxy/README.md#move-from-310) with steps | The proxy stays |
| `database/elasticache/valkey` | [`database/elasticache`](modules/aws/database/elasticache/README.md#move-from-310) with steps | The cache can stay, with `type = "cluster"` |
| `security/secrets-manager` | [`security/secrets-manager`](modules/aws/security/secrets-manager/README.md#move-from-310) with steps | The secrets and their values stay |
| `security/cognito` | [`security/cognito`](modules/aws/security/cognito/README.md#move-from-310) with steps | See the steps. Clients with a secret get a new ID |
| `integration/sqs` | [`integration/sqs`](modules/aws/integration/sqs/README.md#move-from-310) with steps | See the steps |
| `integration/step-functions` | [`integration/step-functions`](modules/aws/integration/step-functions/README.md#move-from-310) with steps | See the steps. The logs have a new log group |
| `integration/api-gateway` | [`integration/api-gateway/rest`](modules/aws/integration/api-gateway/rest/README.md#move-from-310) with steps | See the steps |
| `security/kms` | [`security/kms`](modules/aws/security/kms/README.md) | **Look at the plan:** the key must not be replaced. The alias gets a new name |
| `storage/s3` | [`storage/s3/standard`](modules/aws/storage/s3/standard/README.md) | **New, empty buckets.** Copy the files, or stay on 3.1.0 for the old ones |
| `storage/efs` | [`storage/efs`](modules/aws/storage/efs/README.md) | Look at the plan before you apply: a new file system is empty |
| `network/vpc` | [`network/vpc`](modules/aws/network/vpc/README.md) | **A new network.** Build it next to the old one and move the apps |
| `compute/eks` | [`compute/eks`](modules/aws/compute/eks/README.md) | A new cluster. Build it next to the old one and move the apps |
| `network/alb` | [`network/load-balancer`](modules/aws/network/load-balancer/README.md) | A new load balancer with a new address. Move the DNS name at the end |
| `compute/ecs` | [`compute/ecs`](modules/aws/compute/ecs/README.md) | New services. Without data of their own |
| `compute/batch` | [`compute/batch`](modules/aws/compute/batch/README.md) | New queues. Let the old ones run empty first |
| `compute/lambda` | [`compute/lambda`](modules/aws/compute/lambda/README.md) | A new function. Your pipeline releases the code |
| `network/cloudfront` | [`network/cloudfront`](modules/aws/network/cloudfront/README.md) | New policies and functions. Look at the plan: the distribution should stay |
| `network/waf` | [`network/waf`](modules/aws/network/waf/README.md) | A new web ACL. Add your own rules again |
| `storage/amplify` | [`hosting/amplify`](modules/aws/hosting/amplify/README.md) | Only static websites. Your CI/CD uploads the files |
| `integration/eventbridge` | [`integration/eventbridge/rules`](modules/aws/integration/eventbridge/rules/README.md) | Rules are made again. Own events, schedules and pipes: `event-bus`, `scheduler`, `pipe` next to it |

1. **Give every module a key.** Encryption is on by default and takes `kms_key_arn` of `security/kms`. No module makes a key itself. The key must
   allow the AWS services in "Key policy" of the README of each module. `encryption = "aws_key"` uses the key of AWS.
2. **Secrets have no value in Terraform any more.** Store them yourself in Secrets Manager.
3. Names are `<application>-<environment>-<name>`. `environment` takes `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` and `prod`.

### Recommended

- Start new projects with [`blueprints/`](blueprints/README.md): `blueprints/new.py` makes one for all environments.
- Use the lock file of S3 (`use_lockfile = true`) in place of the DynamoDB table.

### Verify

- **Read each plan before you apply.** A database, bucket, file system or key that shows "must be replaced" or "will be destroyed" loses its data:
  stop, and read the README of the module.
- Move `dev` first, and `prod` last.
- A second plan shows no changes.

## 3.3.0

No migration is required. This release only updates dependencies.

## 3.2.0

No migration is required. This release only updates dependencies.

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
