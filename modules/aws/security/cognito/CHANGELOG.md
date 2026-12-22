# Changelog: `security/cognito`

Releases are tagged `aws/security/cognito/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- Breaking rewrite of the partial module. The module now uses the standard layout (no `main.tf`),
  `for_each` throughout, and the flat `kms_key_arn` input with the standard inline key check.
- New typed inputs: `user_pool`, `email`, `lambda_triggers`, `clients` (map), `groups` (map),
  `domain` (object), `identity_pools` (map), `custom_schema_attributes` and `cloudwatch_logs`.
  The old flat inputs are removed.
- Defaults changed: MFA `ON` (was `OPTIONAL`), password minimum length 12 (was 6), deletion
  protection `ACTIVE`, first-factor list `PASSWORD` and `EMAIL_OTP`.
- Added identity pools and their role attachments. Roles are referenced, not created.
- Removed: risk configuration, SES identity policy, `pre_token_generation_config`, the `ESSENTIALS`
  logging exclusion and the module-level `read_attributes` and `write_attributes` (now per user pool
  and per client).
- Recreation: changing `name` or `user_pool.tier` replaces the user pool. The user pool is protected
  by deletion protection; plan the replacement before applying.
