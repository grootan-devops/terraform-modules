# Changelog

All notable changes to this project will be documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and
this project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- **Breaking:** `modules/aws/security/kms` is rewritten to the AWS module standard.
  - Requires `hashicorp/aws >= 6.75.0` and Terraform `>= 1.9.0`. Every caller passes both `aws` and `aws.replica` (`aws.replica = aws` when there is no replica).
  - Inputs: `policy_json` and `is_enabled` are removed; `customer_master_key_spec` is now `key_spec`; `enable_key_rotation` and `rotation_period_in_days` are now `rotation`; `replica_key` is now `replica`, and its Region comes from the `aws.replica` provider (no `region` input). New typed inputs: `administrator_arns`, `key_user_arns`, `decrypt_only_arns`, `grant_user_arns` and `service_principals`.
  - Outputs: `key_arn` is now `arn`, `key_id` is now `id`, `replica_key_arn` is now `replica_arn`. New outputs: `name`, `alias_arn`, `replica_id` and `replica_alias_arn`.
  - The alias is now `alias/<application>-<environment>-<name>` (was `alias/<name>-key`), so the alias is replaced. The key is replaced only when `key_usage`, `key_spec` or `multi_region` changes. Consumers reference the key `arn` output, not the alias.
  - `service_principals` actions must be exact `kms:` names. Wildcards (`kms:*`, `kms:Create*`, `kms:GenerateDataKey*`) and administrator or root-only actions are rejected.
  - The key policy is inline on the key (no `aws_kms_key_policy`) and always includes the account-root `kms:*` statement.
- `.gitignore` keeps ignoring `.terraform.lock.hcl` but no longer ignores lock files under any `examples/` directory (`!**/examples/**/.terraform.lock.hcl`), so module examples commit their lock files.

### Added

- Wave 0 of the AWS module rebuild: the `security/kms` rewrite and the four shared modules (alarm, composite alarm, log group, IAM role) that service modules will use. Nothing else in `modules/aws` changes yet, so only the KMS rewrite affects existing callers (see Breaking above).
- `modules/aws/observability/cloudwatch/alarm`: new module. Creates one CloudWatch metric alarm per `alarms` key (simple metric, metric math or Metrics Insights, anomaly detection, PromQL, wall-clock window, warm-up) and one alarm mute rule per `mute_rules` key, named `<application>-<environment>-<name>-<key>`. Alarm and OK actions default to `sns_topic_arn`, with per-alarm overrides. Outputs `alarm_arns`, `alarm_names`, `mute_rule_arns` and `mute_rule_names`. Requires `hashicorp/aws >= 6.75.0` and Terraform `>= 1.9.0`. Renaming an alarm or mute rule key recreates that resource.
- `modules/aws/observability/cloudwatch/composite-alarm`: new module. Creates one CloudWatch composite alarm per `alarms` key, named `<application>-<environment>-<name>-<key>`, over child alarms passed in `child_alarms` (names or ARNs, for example the `alarm` module's `alarm_arns`). Rules are written with bare child keys (`ALARM(cpu) AND NOT ALARM(deploy)`) and rendered to quoted names or ARNs; tokens, grammar, parentheses, element count and rendered length are checked at plan. Alarm and OK actions default to `sns_topic_arn`, with per-alarm overrides and an optional `actions_suppressor`. Outputs `alarm_arns` and `alarm_names`. Requires `hashicorp/aws >= 6.75.0` and Terraform `>= 1.9.0`. Renaming a key or changing `actions_enabled` recreates that composite alarm.
- `modules/aws/observability/cloudwatch/log-group`: new module (Wave 0), so nothing breaks for existing callers. Creates one CloudWatch Logs log group named by `log_group_name`, encrypted with the required `kms_key_arn` (ARN only; inline key check adds a Region and partition postcondition), with `retention_in_days` (default 7, `0` never expires) and `log_group_class` (default `STANDARD`, create-time only through `ignore_changes`; change it with `terraform apply -replace`). Optional children, all off by default: `producers` resource policy, `data_protection`, `index_policy`, `anomaly_detector`, `metric_filters`, `subscription_filters` and `log_streams`, with child names `<application>-<environment>-<name>-<key>`. The rendered name is limited to 256 characters (248 with the anomaly detector), `application` and `name` to the tag value character set, metric filter dimension names and values to 255 characters, and subscription destinations to the caller's account (Kinesis, Firehose, Lambda) or the log group's Region (Logs destinations), all checked at plan. Outputs `id`, `arn`, `name`, `kms_key_arn`, `log_stream_arns`, `metric_filter_names`, `subscription_filter_names` and `anomaly_detector_arn`. Requires `hashicorp/aws >= 6.75.0` and Terraform `>= 1.9.0`. Changing `log_group_name` replaces the log group and deletes its events; renaming a child key or changing the key on the anomaly detector recreates that child.
- `modules/aws/security/iam/role`: new module (Wave 0), so nothing breaks for existing callers. Creates one IAM role that AWS services assume, named `<application>-<environment>-<name>` (above 64 characters: the first 58, `-`, and a 5-character MD5 hash; the `Name` tag keeps the full name). Inputs: `application`, `environment`, `name`, `tags`, `trusted_services` (AWS service principals only), `trust_conditions` (opt-in `aws:SourceAccount` and `aws:SourceArn` per principal), `inline_policies` (passed through unchanged, no wildcard check), `managed_policy_arns`, `permissions_boundary_arn`, `max_session_duration` (default 3600), `path` (default `/`) and `description`. The module owns the role's inline policies and managed attachments exclusively: any policy not in the inputs is removed on apply, and a policy attached out-of-band after the last apply makes destroy fail with `DeleteConflict` until the next apply. `force_detach_policies` is fixed `false`. Outputs `arn`, `name`, `id` and `unique_id`. Requires `hashicorp/aws >= 6.75.0` and Terraform `>= 1.9.0`. `application`, `environment`, `name` and `path` are ForceNew: changing one recreates the role (new `unique_id`); renaming an `inline_policies` or `managed_policy_arns` key recreates that policy or attachment. Renaming a managed_policy_arns key while keeping its ARN can leave the policy detached; remove the entry and apply, then add it under the new key, or run a second apply and confirm an empty plan.
- Key check for caller-supplied keys: each service module checks its `kms_key_arn` inline (`data "aws_kms_key"` postconditions: enabled, customer managed, allowed spec, usage, caller's account; standard 3.3). No shared child module.

### Removed

- `modules/aws/security/kms/main.tf` and `aliases.tf`. The key and alias are in `kms.tf`, and the key policy is built in `locals.tf`.

## [3.1.0] - 2026-12-08

### Changed

- Updated [`grootantech/toolkit`](https://github.com/grootan-devops/toolkit) from `2.3.0` to `2.4.0`

## [3.0.0] - 2026-11-30

### Changed

- Updated [`grootantech/toolkit`](https://github.com/grootan-devops/toolkit) from `2.0.1` to `2.3.0`
- Updated [`oneuptime`](https://github.com/OneUptime/terraform-provider-oneuptime) from [`>= 13.0.6, < 14.0.0` to `>= 18.2.1, < 19.0.0`](https://app.renovatebot.com/package-diff?name=oneuptime%2Foneuptime&from=13.0.8&to=18.2.1)
- The OneUptime module and its submodules require `oneuptime/oneuptime` `>= 18.2.1, < 19.0.0`, the latest provider major; run them against a OneUptime server of the same major.
- Status page `domain` takes `domain_id` only: the provider cannot look a domain up by name, so `domain_name` and the `oneuptime_domain` lookup are removed.
- Uptime precision values follow the provider's enum: `99.9% (One Decimal)`, `99.99% (Two Decimal)` and the new `99.999% (Three Decimal)`; `99% (No Decimal)` is unchanged.
- Unit tests use UUID fixtures, since the provider rejects ids that are not UUIDs.

## [2.4.0] - 2026-11-20

### Changed

- On-call schedules are per component and off by default. `on_call_overrides.<component>.schedule_enabled = true` gives that component its schedule, layer and binding to its escalation rule; every other component gets none, and its escalation rule pages only the owning teams. Rota membership cannot be set with a project-scoped API key, so a schedule nobody asked for would sit empty and OneUptime would flag it.

### Removed

- `on_call_schedules_enabled`, the all-components switch added in 2.2.0. Use `schedule_enabled` per component instead.

## [2.2.0] - 2026-11-20

### Added

- `on_call_schedules_enabled` (default `true`) switches off each component's on-call schedule, its layer and the binding to the escalation rule. The escalation rule keeps paging the owning teams, and OneUptime's Setup Health no longer flags a schedule nobody is in. Rota membership cannot be managed with a project-scoped API key, so a stack that pages whole teams has no use for the empty schedules.

## [2.1.0] - 2026-11-18

### Added

- On-call paging: each component's incidents run its on-call policy, through an `oneuptime_incident_on_call_rule` per component, and the policy's escalation rule pages every team that owns the component (`oneuptime_team_on_call_duty_escalation_rule`). Until now the policies existed but nothing reached them and nobody was on them.
- `on_call_overrides` gives a component its own on-call timings - how often its policy pages again and how many times - while every other component keeps the stack-wide `on_call_escalation_rules` and `on_call_policy_config`. A field left out keeps the stack-wide value, and a key that is not a component fails validation.
- `on_call_routing` chooses which records page: `incidents` (default `true`) and `alerts` (default `false`, through `oneuptime_alert_on_call_rule`), so one outage pages once.

### Changed

- On-call defaults: the escalation rule pages again every 10 minutes (was 30), and the policy repeats up to 10 times (was 3) while nobody acknowledges. Every field of `on_call_policy_config` and `on_call_escalation_rules` is now optional, so a stack sets only what differs.

## [2.0.1] - 2026-11-18

### Fixed

- Alert and incident grouping rules take distinct priorities - 10, 20, 30 and so on in component name order - instead of priority `1` each. OneUptime 14 keeps a project's grouping rules in one ordered list where two rules cannot share a number, so it moved the duplicates to 2, 3 and so on, and every apply failed with "Provider produced inconsistent result after apply". A number no other rule holds is kept as written, so the plan and the server now agree.
- A status page's `owner_group_names` skips a group that owns one of the page's component labels. The module's status page owner rule already makes that group an owner, and OneUptime 14 refuses the second, with "This team is already an owner of this status page".
- A status page carries the labels of the groups that own its component labels. The module's status page label rule adds those labels on the server as soon as the page is created, so a page planned without them failed the apply with an inconsistent `labels` value.

### Added

- A status page `domain` takes `domain_id` as an alternative to `domain_name`. OneUptime 14 cannot list domains by name ("Invalid column on Domain - name"), so the name lookup fails there; a page given the domain's id attaches it without a lookup. Exactly one of the two must be set. `subdomain = "@"` is sent as `""`, the value OneUptime stores for the domain itself, so the apply does not fail with an inconsistent `subdomain`.

### Changed

- CI calls the github-ci-library 1.9.1 reusable workflows instead of 1.7.0, and the repository verification job runs in `grootantech/toolkit:2.0.1` (Terraform 1.17, Trivy 0.76) instead of 1.2.0.

## [2.0.0] - 2026-10-27

### Added

- `docs/repository-layout.md`, `docs/terragrunt.md`, `docs/module-contract.md`, `docs/naming-and-tagging.md`, `docs/security-baselines.md`, `docs/module-readme.md` and `docs/versioning.md`: the README's sections 1 and 3–8, one task per page. Section 2 joins `docs/consumption.md` and section 9 `docs/testing.md`, now titled Development and testing.
- A Requirements section in the README (Terraform `>= 1.9.0`; provider bounds in each module's README) and, in `docs/versioning.md`, the deprecation policy: announced in the changelog and migration guide, and kept through at least the next MINOR release where practical.

### Changed

- The OneUptime areas — `alerts`, `incidents`, `monitors`, `oncall`, `status-pages`, `workflows` and `workflows-templates` — live directly under `modules/oneuptime/` instead of `modules/oneuptime/modules/`. The root module's calls keep their names, so no resource address changes.
- The Teams template's source is `//modules/oneuptime/workflows-templates/teams-notification`. A stack that calls it changes the path when it upgrades (MIGRATION.md).
- `tests/verify_modules.py` treats a module inside another module's directory as internal to it, instead of a module under a `modules/` directory. The areas still take their governance inputs and published examples from the root module.
- The README is a slim documentation index: the task table, requirements, a "Reading with an AI assistant" section that says which release to read, and the license. Reading the index no longer means reading every standard.
- The README header drops its hand-kept release line and the link to the ai-skills compatibility page: the tag is the release, and this library documents its own versioning and requirements.
- Examples in the docs and the module READMEs pin `?ref=<version>`, which shows the syntax, instead of the current release; a release no longer re-pins every example. `tests/verify_modules.py` accepts `<version>` as well as a stable SemVer tag, and still rejects relative paths, branches and pre-releases.
- The "current state" callouts in the module contract and naming pages describe the release they ship in rather than naming it.
- CI calls the github-ci-library 1.7.0 reusable workflows instead of 1.6.1.

## [1.5.0] - 2026-10-23

### Added

- `modules/oneuptime`, which turns an inventory of components, owning groups and monitors into OneUptime labels, teams, monitors, alert and incident rules, on-call policies, status pages and workflows, with one internal submodule per area under `modules/oneuptime/modules/`.
- Monitor probe steps and Offline / Degraded / Operational criteria generated from `monitor_type` for 15 monitor types, with module, stack and per-item defaults through `monitor_defaults` and `status_page_defaults`.
- Plan-time validation that names the offending monitors, status pages and workflows when inputs reference each other inconsistently.
- `modules/oneuptime/modules/workflows-templates/teams-notification`, which builds the five standard Microsoft Teams notification workflows without creating resources.
- A mock-provider `terraform test` suite for every module directory — the 24 AWS modules, the OneUptime module, its six submodules and the Teams template — covering naming, governance tags, security defaults, parameters and input validation. They run in CI with no credentials.
- `docs/ONEUPTIME.md`, the OneUptime counterpart of `docs/AWS.md`: module catalog, secret handling, monitoring baselines, naming and labelling standards, an end-to-end composition and a Terragrunt dev/prod layout.
- The OneUptime module guide, `modules/oneuptime/CONVENTIONS.md`, a OneUptime section in `docs/other-providers.md`, and a documentation index row.

### Changed

- `tests/verify_modules.py` checks each provider family against its own contract: AWS modules keep `hashicorp/aws`, `application`, `environment` and tag governance; OneUptime modules need `oneuptime/oneuptime`, `application` and label governance. Checks on AWS modules are unchanged.
- Internal submodules under a module's own `modules/` directory need a README and take their governance variables and published examples from the parent.
- Every module requires Terraform `>= 1.9.0`, raised from `>= 1.5.0` on the 23 AWS modules; `secrets-manager` keeps `>= 1.11.0`. Modules validate one input against another, which Terraform supports from 1.9 (`compute/lambda` already did), and `tests/verify_modules.py` rejects a lower floor.
- The OneUptime module and its submodules require `oneuptime/oneuptime` `>= 13.0.6, < 14.0.0`; 14.x removes the `name` argument of the `oneuptime_domain` data source.
- README §1, §4 and §9 describe the OneUptime family and the 32 module directories the gate now covers.
- Every usage example in the module READMEs, README and `docs/AWS.md` pins `?ref=1.5.0` instead of `1.0.0`, and the README's current-state notes are stamped `1.5.0`.
- Pinned repository CI reusable workflow callers to `github-ci-library` `@1.6.1`.
- `tests/verify_modules.py` fails a module without a `tests/*.tftest.hcl` suite.
- A test file no longer raises a module's `required_version`: test files load only under `terraform test`, in the CI toolkit image. README §4.4 and `docs/testing.md` say so, and `docs/testing.md` lists what a suite covers.

### Fixed

- Generated OneUptime monitor criteria create only what their preset promises: Offline opens an incident, Degraded raises an alert, and Operational creates neither. Previously Offline and Degraded both opened an incident and raised an alert, and Operational carried empty incident and alert blocks. `criteria.<preset>.create_incidents` / `create_alerts` still override the preset.
- The OneUptime `workflow_variable_contents` validation names the undeclared variables instead of failing with "Error message refers to sensitive values".
- The `docs/testing.md` example reads the S3 encryption rule with `one()`; `rule` is a set in AWS provider 6.x.

## [1.4.0] - 2026-10-23

### Changed

- Updated [`grootantech/toolkit`](https://github.com/grootan-devops/toolkit) from `1.1.0` to `1.2.0`

## [1.3.0] - 2026-10-01

### Added

- A documentation index in `README.md`, and guides for consuming modules (`docs/consumption.md`), deriving inputs and outputs from the provider schema (`docs/provider-schema.md`), state migration and the release plan gate (`docs/state-migration.md`), module test shapes (`docs/testing.md`), and naming and capability tables for providers other than AWS (`docs/other-providers.md`).
- The capability-status derivation procedure in README §6.1, and an architecture diagram template in `docs/assets/`.

### Fixed

- The README repository layout shows `docs/AWS.md` under `docs/`.
- The Terragrunt architecture headings in the README (§3) and `docs/AWS.md` (§6) no longer carry a pattern name, and the documentation index links §3 by its current anchor.

## [1.2.0] - 2026-09-25

### Added

- Added focused README source contract regressions to `make contracts`.

### Changed

- Bumped PR verification container image to `grootantech/toolkit:1.1.0`.
- Pinned repository CI reusable workflow callers to `github-ci-library` `@1.3.1`.
- Module interfaces and governance contracts remain fully backward compatible.

### Fixed

- Listed the existing `hashicorp/archive` provider requirement in the Lambda module README.
- Accepted any stable SemVer release tag in public Git module README examples instead of requiring `1.0.0`.
- Documented that the deprecated S3 `public_access_block` input is accepted but ignored while all four public access blocks remain enabled.
- Removed six unused context lookups from KMS, Batch, EKS cluster, and RDS/Postgres; no managed resource or public module API changed.
- The native contract gate now flags unreferenced data sources in any module Terraform file.

## [1.1.1] - 2026-09-23

### Changed

- Normalize the Docker Hub toolkit reference used by PR verification; module interfaces remain unchanged.

## [1.1.1] - 2026-09-23

### Changed

- Normalize the Docker Hub toolkit reference used by PR verification; module interfaces remain unchanged.

## [1.1.0] - 2026-09-22

### Changed

- Pinned the repository's GitHub Actions verification workflows to `github-ci-library` 1.0.0.
- Refreshed release metadata and documentation without changing module interfaces.

## [1.0.0] - 2026-09-19

### Added

- Initial public release.
