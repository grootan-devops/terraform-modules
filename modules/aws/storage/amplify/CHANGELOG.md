# Changelog

## Unreleased

- Breaking: needs Terraform `>= 1.17.0`.

### Breaking

- `name` is required and always part of the rendered name (`<application>-<environment>-<name>`).
- `basic_auth` removed. Its password would be stored in state and the provider has no write-only argument for it.
- `branches` is a `set(string)` and must be non-empty.
- `domain_associations` gains `wait_for_verification` (default true); `sub_domains` defaults to `{}`.
- Provider floor is `hashicorp/aws >= 6.75.0` with no upper bound.

### Added

- Validations for environment, name, branch names, sub-domain branch references and ACM ARNs.
- Outputs `id`, `arn`, `name`, `domain_association_arns`.
- Unit tests (`tests/unit.tftest.hcl`) and examples `minimal` and `complete`.
