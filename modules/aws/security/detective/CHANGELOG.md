# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

First release of `security/detective` to the AWS module standard.

### Added

- `aws_detective_graph` behind `graph.create` (default `false`), tagged with the mandatory tags.
- `graph_arn` input for an existing graph (for example the organization graph created by
  designation), used by members and the organization configuration.
- `aws_detective_member` per key of `members` (12-digit account ID), with `email_address`,
  `message` and `disable_email_notification` (default `false`).
- `aws_detective_invitation_accepter` behind `invitation.accept` (default `false`) for the
  member side.
- `aws_detective_organization_admin_account` (`organization.admin_account_id`) and
  `aws_detective_organization_configuration` (`organization.auto_enable`, default `null`: not
  managed; `true` or `false` sets it).
- Plan-time checks: member keys, emails, invitation messages, graph ARN format, graph needed for
  members and auto-enable, invitation needs a graph ARN, administrator account ID, `graph.create`
  and `graph_arn` not both set, rendered name length, tag count.
- Outputs `id`, `arn`, `name`, `graph_arn`, `member_statuses`, `organization_admin_account_id`,
  `organization_auto_enable`, `invitation_accepted`.
- No `kms_key_arn` (no resource in the family takes a key), no alarms, no role, no backup vault;
  each stated in the README.

### Recreation

- Changing any member argument (account ID, email address, message,
  `disable_email_notification`) or the graph ARN replaces the member: it is removed from the graph
  and invited again.
- Setting `graph.create = false` on an instance that created a graph deletes the graph and its
  data, which cannot be restored.
- Changing `organization.admin_account_id` replaces the designation.
- Setting `organization.auto_enable` back to `null` stops managing the setting but does not turn
  it off in AWS (the provider's delete is a no-op); set `false` first.
