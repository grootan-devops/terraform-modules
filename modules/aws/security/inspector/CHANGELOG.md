# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

First release of `security/inspector` to the AWS module standard.

### Added

- `aws_inspector2_enabler` behind `enabler.create` (default `false`), with `account_ids` and
  `resource_types` (`EC2`, `ECR`, `LAMBDA`, `LAMBDA_CODE`, `CODE_REPOSITORY`).
- Organization setup: `aws_inspector2_delegated_admin_account`
  (`organization.delegated_admin_account_id`), `aws_inspector2_organization_configuration`
  (`organization.auto_enable`) and `aws_inspector2_member_association` per account ID
  (`organization.member_account_ids`).
- `aws_inspector2_filter` per key of `filters`, named `<application>-<environment>-<name>-<key>`,
  `action` default `NONE`, `reason` required for `SUPPRESS`, typed subset of `filter_criteria`.
- Plan-time checks: account IDs, scan types, `LAMBDA_CODE` with `LAMBDA`, auto-enable Lambda
  dependency, filter keys, actions, criteria, text lengths, filter name rule, tag count; plus
  preconditions that the calling account is enabled alone and is not its own member.
- Outputs `id`, `name`, `enabled_resource_types`, `delegated_admin_relationship_status`,
  `member_relationship_status`, `organization_max_account_limit_reached`, `filter_arns`.
- No `kms_key_arn` (no resource in the family takes a key), no alarms, no role, no backup vault;
  each stated in the README.

### Recreation

- Changing `name`, `application`, `environment` or a `filters` key renames the filter, which
  replaces it.
- Changing `organization.delegated_admin_account_id` or a member account ID replaces the
  designation or association.
- Removing the enabler disables every scan type enabled for its accounts; an account with no scan
  type left is deactivated and AWS deletes its filters, suppression rules and findings.
