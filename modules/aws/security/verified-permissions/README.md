# AWS Verified Permissions Module

Provisions an Amazon Verified Permissions policy store with an optional Cedar schema, static
policies, policy templates and template-linked policies.

Provider validated against: `hashicorp/aws` 6.75.0 (minimum bound only). Terraform >= 1.17.0.

## Resources

- `aws_verifiedpermissions_policy_store.this`: the store. `validation_settings` mode and
  `deletion_protection` come from `policy_store`.
- `aws_verifiedpermissions_schema.this`: the Cedar JSON schema, created only when `schema` is set.
- `aws_verifiedpermissions_policy_template.this`: one per `policy_templates` key.
- `aws_verifiedpermissions_policy.static`: one per `policies` key.
- `aws_verifiedpermissions_policy.template_linked`: one per `template_linked_policies` key.

## Encryption

Verified Permissions has no customer managed key argument in the provider. The store is encrypted with
an AWS owned key, so this module takes no `kms_key_arn` and creates no key. This is a deviation from
standard 03 section 3.3, which applies only where the resource supports a customer key.

## Defaults

- `policy_store.validation_mode = "STRICT"`: policies are validated against the schema.
- `policy_store.deletion_protection = true`.
- No default depends on `environment`.

## Plan-time validation

- `environment` is one of `dev`, `staging`, `prod`.
- `name` is 1 to 40 lowercase letters, digits or hyphens.
- `validation_mode` is `OFF` or `STRICT`.
- `schema.cedar_json` is valid JSON.
- Static policies and templates have a non-empty statement.
- A template-linked principal or resource sets both `entity_type` and `entity_id`.
- A template-linked policy's `policy_template_key` must be a key of `policy_templates` (resource precondition).

## Quotas and limits

Account and Region quotas (policy stores per account, policies per store) are not checked at plan time.
See the AWS Verified Permissions quotas page before large policy sets.

## Usage

See `examples/minimal` and `examples/complete`.

## Inputs

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | :---: |
| application | Application name, used in the rendered name. | `string` | n/a | yes |
| environment | One of dev, staging, prod. | `string` | n/a | yes |
| name | Name suffix; store is `<application>-<environment>-<name>`. | `string` | n/a | yes |
| policy_store | description, validation_mode, deletion_protection. | `object` | `{}` | no |
| schema | `{ cedar_json }` or null. | `object` | `null` | no |
| policies | Static policies keyed by name. | `map(object)` | `{}` | no |
| policy_templates | Policy templates keyed by name. | `map(object)` | `{}` | no |
| template_linked_policies | Template-linked policies keyed by name. | `map(object)` | `{}` | no |
| tags | Additional tags. Mandatory tags win on collision. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| --- | --- |
| policy_store_id | Policy store ID. |
| policy_store_arn | Policy store ARN. |
| policy_template_ids | Map of template key to template ID. |
| static_policy_ids | Map of static policy key to policy ID. |
| template_linked_policy_ids | Map of template-linked key to policy ID. |

## Deferred

Identity sources (Cognito user pool), which need a pool owned by another module.
