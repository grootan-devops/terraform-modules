# Changelog: `security/org/backup-policy`

Releases are tagged `aws/security/org/backup-policy/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one backup policy from keyed plans, rules and tag selections, and explicit attachments keyed by target name.
- Vaults and the backup service role are referenced by name, never created.
- Account-wide backup settings (vault lock, vault policies, advanced settings) are excluded.
- No `kms_key_arn`: backup policies do not encrypt; encryption is set on the vault in each member account. The module creates no key.
- Lifecycle, window and schedule checks run at plan time.
- The `$account` placeholder, numeric-as-string encoding and selection shape follow the AWS Backup policy documentation and must be confirmed with a sandbox plan before the first release.
- Recreation: changing `name` replaces the policy and its attachments.
