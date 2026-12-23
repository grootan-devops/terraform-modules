# Changelog: `observability/cloudwatch/cross-account-observability`

Releases are tagged `aws/observability/cloudwatch/cross-account-observability/v<semver>`.

## Unreleased

New module. Shares metrics, logs and traces of many accounts with one monitoring account.

Changes since the first version of this module, which was never released:

- `sink.create` is removed: set `sink` to create one. `source_account_ids` and `source_org_id` are now one list,
  `allowed_sources`, which also takes OUs.
- **New: the sink limits what can be shared**, with `sink.share`. Before, an allowed account could share everything. The default
  is metrics and logs, so set `share` before you apply if your links share more.
- `link` is now `links`, a map, for up to 5 monitoring accounts. `resource_types` is now `share` with short names, and
  `label_template` is now `account_label`.
- New: Application Signals.
- The plan fails for a sink in another Region or in the same account.
- The outputs are `sink_arn` and `link_arns`, by label. `id`, `arn` and `name` are removed.
- The addresses in the state changed: `aws_oam_sink.this["this"]` is now `aws_oam_sink.this[0]`, the same for the policy, and
  `aws_oam_link.this["this"]` has your label. Move them with `terraform state mv`, because AWS refuses to replace a sink that has
  links.
