# Changelog: `management/ssm`

Releases are tagged `aws/management/ssm/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Parameter Store parameters (plain String and StringList, and write-only SecureString
  values from an ephemeral variable) and SSM documents (Command, Automation, Session).
- `kms_key_arn` is required and checked inline (standard 03 section 3.3). It encrypts SecureString
  parameters. The module creates no key.
- SecureString values are never stored in state (`value_wo`). This requires Terraform 1.10 or later.
- Associations, maintenance windows, patch baselines and activations are not included.
