# Changelog: `security/org/tag-policy`

Releases are tagged `aws/security/org/tag-policy/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Creates one tag policy from a typed map of tag keys, and explicit attachments keyed by target name.
- `enforced_for` is empty by default: the policy reports and blocks nothing until a caller sets it.
- No default tag keys. The example uses the four governance tags from standard 12 plus two caller examples; standard 12 does not define 12 keys.
- No `kms_key_arn`: tag policies hold no encrypted data and Organizations policies do not accept a customer managed key. The module creates no key.
- Refuses keys starting with `aws:`, empty `allowed_values` lists and malformed `enforced_for` entries at plan time.
- Recreation: changing `name` replaces the policy and its attachments.
