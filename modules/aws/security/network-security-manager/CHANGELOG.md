# Changelog: `security/network-security-manager`

Releases are tagged `aws/security/network-security-manager/v<semver>`.

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.
- New module. Network Security Manager scopes (VPC ARNs from `network/vpc`), rules, templates,
  policies and deployments, one object per map key, named `<application>-<environment>-<key>`.
- No KMS input: the resources have no encryption-at-rest option.
- Organization admin delegation (`aws_networksecuritymanager_admin_account`) and the policy firewall
  configuration blocks (`igw_firewall_config`, `waf_config`) are not included.
- Enumerations for `firewall_type`, rule `type` and `resource_type` are checked for shape only.
