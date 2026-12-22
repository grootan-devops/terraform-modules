# Changelog

All notable changes to `modules/aws/management/resource-explorer` are recorded here. Releases are
tagged `aws/resource-explorer/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- First version of the Resource Explorer module (provider `hashicorp/aws >= 6.75.0`, Terraform
  `>= 1.9.0`).
- `aws_resourceexplorer2_index`, always created, `index.type` `LOCAL` by default or `AGGREGATOR`.
- `views` (`aws_resourceexplorer2_view`), keyed by view name, with filters, included properties,
  scope and a single default view.
- Plan-time validations V1 to V6 and governance input checks, each with a negative unit test.
  V3 also caps `views.*.filters` at 2048 characters.
- `examples/minimal`, `examples/complete`, `tests/unit.tftest.hcl` and
  `tests/sandbox/integration.tftest.hcl` (sandbox test not run yet).

### Changed (validation findings, before first release)

- V5: the OU scope pattern now follows the AWS OU ID form `ou-[0-9a-z]{4,32}-[a-z0-9]{8,32}`
  (previously `ou-[a-z0-9-]{4,32}`, which rejected long valid IDs and accepted an ID with one
  part). New negative run `view_scope_bad_ou` and positive run `view_scope_long_ou`.
- README AWS references: the views, query syntax, security and quotas pages were read on
  2026-12-21 and their facts recorded; the views link now points at `views.html` and
  `configure-views-set-default.html` (the old URL redirects). The 10-views-per-Region quota and the
  API rate limits are listed under failure modes.

### Notes

- Renaming a view key recreates the view. Removing the module removes the Region's index and its
  views.
- `id` is the index ARN; the provider's `id` attribute is deprecated and is not used.
