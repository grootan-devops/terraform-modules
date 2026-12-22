# Changelog: `security/org/rcp`

Releases are tagged `aws/security/org/rcp/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one resource control policy and explicit attachments keyed by target name.
- `Principal` is rendered as `"*"`, as AWS requires; callers do not set it.
- Refuses an `Allow` statement without a principal-scoping condition key, and an `Allow` with `Action "*"` and `Resource "*"`.
- No default statements.
- No `kms_key_arn`: Organizations policies have no encryption-at-rest setting and do not accept a customer managed key. The module creates no key.
- The rendered policy is checked against the 5,120-character limit at plan time.
- Recreation: changing `name` replaces the policy and its attachments.
