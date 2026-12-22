# Changelog: `security/iam/account`

Releases are tagged `aws/security/iam/account/v<semver>`.

## Unreleased

New module. IAM settings that exist once per account:

- A strong password policy, on by default. It overwrites the policy the account has now.
- An account alias, the STS token version and outbound identity federation.
- Central root access for an organization, checked at plan to be the management account.
