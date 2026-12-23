# Changelog: `management/resource-explorer`

Releases are tagged `aws/management/resource-explorer/v<semver>`.

## Unreleased

New module. Searches resources in one Region, all Regions or all accounts.

Changes since the first version of this module, which was never released:

- `index.type` is now `index_type`. `null` creates no index.
- New: `other_regions` creates the index of other Regions, without another provider.
- In `views`, `filters`, `included_properties` and `default_view` are now `filter`, `include_tags` and `default`. **Tags are now
  included unless you turn them off.**
- **Names of views start with `<application>-<environment>-<name>`**, so existing views are replaced.
- The outputs are `index_arn`, `other_index_arns` and `view_arns`.
- The address of the index is now `aws_resourceexplorer2_index.this[0]`.
