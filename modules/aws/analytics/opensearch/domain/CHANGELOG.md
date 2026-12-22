# Changelog

All notable changes to `modules/aws/analytics/opensearch/domain` are recorded here. Releases are tagged
per module (semver). Breaking changes and resource recreation are called out.

## [0.1.0] - Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Added

- First release. One `aws_opensearch_domain` (OpenSearch engine only), validated against `hashicorp/aws` 6.75.0.
- Encryption at rest with the caller's `kms_key_arn`, checked inline: enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, and in the same account.
- Node-to-node encryption, enforced HTTPS, and `Policy-Min-TLS-1-2-PFS-2023-10` by default.
- Fine-grained access control with an IAM master user. The internal user database is not supported.
- Single-AZ default shape: two `r7g.large.search` nodes, no dedicated master, no standby. Production stacks set `ha` and `cluster`.
- VPC placement behind a default-deny security group, with HTTPS ingress only from the listed security groups. A public endpoint needs an explicit opt-in.
- Access policy written by the module, plus the `client_policy_json` output.
- Optional UltraWarm, cold storage, coordinator nodes, Cognito (module-created role), SAML, JWT, custom endpoint and dual stack.
- Log publishing through `observability/cloudwatch/log-group`, and 25 alarm keys through `observability/cloudwatch/alarm` (off by default).

- Plan-time checks for every cross-variable rule X1 to X23 in the README, each with a negative unit test. `r7gd` is in the gp3-only family list (X17). The Cognito identity pool ID accepts any lowercase Region prefix, such as `eusc-de-east-1` (X22).
- Caller key policy K1 and K2 state the real `security/kms` grants: `grant_user_arns` gives `kms:CreateGrant`, `kms:ListGrants` and `kms:RevokeGrant`; `kms:DescribeKey` (K2) goes in the deployer's IAM policy instead of `key_user_arns`, which grants the full key-user set.

### Known test gaps

- The unit tests cannot read resources inside child modules. The `cognito_creates_role` run sets `permissions_boundary_arn` but cannot assert that it reaches the Cognito role (`security/iam/role` has no boundary output). No test covers it, including the sandbox test; check `permissions_boundary` on the role in a plan review.

### Recreation notes

These changes replace the domain and delete its data: `kms_key_arn`; `application`, `environment` or `name` (the domain name); adding or removing `network`; turning `fine_grained_access.enabled` off; an incompatible `engine.version`; and `endpoint.ip_address_type` from `dualstack` back to `ipv4`.

### Upgrade notes

The default engine is `OpenSearch_3.9`. A compatible version change is an in-place blue/green upgrade that cannot be rolled back.
