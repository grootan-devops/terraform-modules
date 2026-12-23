# Changelog: `security/verified-permissions`

Releases are tagged `aws/security/verified-permissions/v<semver>`.

## Unreleased

New module. Creates a policy store with its schema, policies, templates and identity source.

Changes since the first version in this repository, which was never released:

- `policy_store` is split into `description`, `validate_policies` and `deletion_protection`.
- `schema.cedar_json` is now `schema_json`. It is required for policies while `validate_policies` is true.
- `template_linked_policies` is now `policy_templates[*].grants`, with `type` and `id` instead of `entity_type` and
  `entity_id`.
- New: `encryption` and `kms_key_arn`. The store uses your own KMS key by default. A store from before is replaced, unless
  you set `encryption = "aws_key"`.
- New: `identity_source`, for Cognito and OIDC providers.
- The outputs are `id`, `arn` and `policy_template_ids`.
- `aws_verifiedpermissions_policy.static` is now `.this`, and `.template_linked` is now `.grant`. The plan replaces the
  policies once.
- Needs Terraform `>= 1.17.0`.
