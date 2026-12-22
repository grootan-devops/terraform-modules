# Changelog: `security/org/scp`

Releases are tagged `aws/security/org/scp/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one service control policy and explicit attachments keyed by target name.
- No default guardrails. No `FullAWSAccess` changes.
- No `kms_key_arn`: Organizations policies have no encryption-at-rest setting and do not accept a customer managed key. The module creates no key.
- Refuses `Allow` statements with `Action "*"` and `Resource "*"`. Each statement sets exactly one of `actions` or `not_actions`.
- The rendered policy is checked against the 5,120-character limit at plan time.
- Recreation: changing `name` replaces the policy and its attachments.
