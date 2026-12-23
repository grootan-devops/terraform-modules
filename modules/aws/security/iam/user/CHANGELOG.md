# Changelog: `security/iam/user`

Releases are tagged `aws/security/iam/user/v<semver>`.

## Unreleased

New module. One IAM user for a tool that cannot use a role:

- Groups, inline policies and attached policies.
- A console password that is always encrypted with a PGP key.
- SSH public keys and signing certificates.

Access keys, API keys and service passwords are left out on purpose: they would be in the Terraform state as plain text. The input and output
`service_credentials`, which were never released, are removed.
