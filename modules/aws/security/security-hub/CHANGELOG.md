# Changelog: `security/security-hub`

Releases are tagged `aws/security/security-hub/v<semver>`.

## Unreleased

New module. Turns on Security Hub for one account.

`security/security-hub-cspm` is removed without a replacement. Security Hub CSPM is on the list of excluded services.
Removing a running call turns CSPM off in that account. To keep it on, take it out of the state first with
`terraform state rm`.

Changes since the first version of this module, which was never released:

- Security Hub is on by default. `account.create` is now `enabled`.
- New: `plan`, `free` by default. The first version used `aws_securityhub_account_v2`, which turned on the **paid**
  Essentials plan without saying so.
- `aggregator` is now `aggregation`. `features` is now `network_scanning`, which needs `plan = "essentials"`.
- `connectors` is removed: Jira Cloud, ServiceNow and Microsoft Azure. With it go `kms_key_arn` and rules that open
  tickets.
- `automation_rules` is flatter. Rule names now start with `<application>-<environment>-<name>`.
- The only output is `arn`.
- Needs Terraform `>= 1.17.0`.
