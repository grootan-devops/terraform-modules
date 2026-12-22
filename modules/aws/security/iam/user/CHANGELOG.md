# Changelog: `security/iam/user`

Releases are tagged `aws/security/iam/user/v<semver>`.

## Unreleased

New module. One IAM user for a tool that cannot use a role:

- Groups, inline policies, attached policies, and guards that remove policies added outside Terraform.
- A console password that is always encrypted with a PGP key.
- Service passwords and API keys. An API key must have an expiry.
- SSH public keys and signing certificates.

Access keys are left out on purpose.
