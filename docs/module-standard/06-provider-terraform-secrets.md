## 6. Provider, Terraform and secrets

### Region and providers

Resolved: **no `region` variable**. The calling stack owns the region and its provider. A module that needs a second region (for example a KMS replica
or S3 cross-region replication) declares `configuration_aliases = [aws.replica]` and the stack
passes the aliased provider. Nothing else is region-aware. A module has no `provider` block; it
declares only `required_providers` (and `configuration_aliases` when needed) in `versions.tf`
(section 8.8).

### Terraform version

Resolved: **the baseline stays `>= 1.9.0`**. Only modules that use `ephemeral` or `_wo`
arguments raise their floor (`>= 1.10.0` for `ephemeral`, `>= 1.11.0` for `_wo`). Raising the floor
for every module would break consumers on older Terraform for no benefit.

### Provider version

Every module uses a minimum bound only, `hashicorp/aws >= 6.75.0` (the release the modules are
designed and validated against), with no upper bound. An upper bound cannot stop a breaking
provider release, so it only causes dependency conflicts for callers.

### Secrets

- No secret in a variable with a plain `string` type, in a `default`, in `user_data`, or in state.
- Use `ephemeral` inputs with `_wo` arguments and a `_wo_version` integer that the caller bumps to
  rotate.
- Never read a secret with `data "aws_secretsmanager_secret_version"`.
