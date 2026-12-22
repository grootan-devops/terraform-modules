# AWS SageMaker Unified Studio Domain Module

Creates one Amazon SageMaker Unified Studio domain on the current (V2) version. Users sign in
through IAM Identity Center and the domain's data is encrypted with the caller's customer managed
KMS key. The domain is the root that projects, environments and blueprints attach to; those are
separate modules.

Spec: [docs/superpowers/specs/aws/analytics-sagemaker-unified-studio.md](../../../../docs/superpowers/specs/aws/analytics-sagemaker-unified-studio.md).

### Architecture & Managed Resources

| Resource | Purpose |
| --- | --- |
| `aws_datazone_domain` | The domain. `domain_version = "V2"`, `single_sign_on` IAM_IDC, `kms_key_identifier` |

- Owned: the domain. Referenced: the domain execution role, the optional service role and the KMS
  key. IAM Identity Center is not an input: the domain signs in through the account's Identity
  Center instance, which must already be enabled in the Region.
- Names: `<application>-<environment>-<name>`, at most 64 characters.
- Tags: the four mandatory tags and `tags` on the domain.
- Outputs `id`, `arn` and `name` describe the domain. `portal_url` is the sign-in URL for users.
- Region: the stack's provider. Check that the V2 domain and IAM Identity Center are available in the
  Region before you choose it.
- HA: the domain is regional and has no AZ setting. For recovery, recreate the domain in a second
  Region from the same inputs; projects and their data are not copied.
- Backup: none. The domain holds configuration; project data lives in the S3 and Glue resources of
  each project and is backed up by those modules.
- Alarms, logs: none owned here. Portal and project activity is logged by CloudTrail; the module
  owns no log group.
- Deferred: blueprint enablement, projects, environment profiles and data sources.

### Security & Compliance Guardrails

- `kms_key_arn` is required and checked inline (enabled, customer managed, `SYMMETRIC_DEFAULT`,
  `ENCRYPT_DECRYPT`, same account). Aliases are rejected.
- Sign-in is IAM Identity Center only. `user_assignment` defaults to `MANUAL`, so users join
  projects by hand. `AUTOMATIC` assigns users on first sign-in; choose it deliberately.
- The domain execution role is the caller's. Its trust policy names `datazone.amazonaws.com`, and its
  permissions cover only what the domain's resources need. The module writes no IAM policy.
- Key policy statements for the caller's `security/kms` key: principal `datazone.amazonaws.com`
  with `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey*`, `kms:DescribeKey`, conditioned on
  `aws:SourceAccount` set to the account ID; the domain execution role gets the same actions on the
  key through its IAM policy or the key policy.
- Sources: [SageMaker Unified Studio administrator guide](https://docs.aws.amazon.com/sagemaker-unified-studio/latest/adminguide/what-is-sagemaker-unified-studio.html),
  [Amazon DataZone quotas](https://docs.aws.amazon.com/datazone/latest/userguide/quotas.html),
  [IAM Identity Center](https://docs.aws.amazon.com/singlesignon/latest/userguide/what-is.html).
- Plan-time checks: name and description length, IAM role ARNs, the `user_assignment` value, and
  the key rules above.

#### Known caveats

- **IAM eventual consistency.** A domain execution role created in the same apply as the domain can
  fail with an invalid-principal error. Re-run the apply once the role exists.
- **Blueprints.** A V2 domain does not create environments until blueprints are enabled. That is a
  separate module, so the domain alone cannot run projects yet.
- **Deletion.** The domain cannot be deleted while it still holds projects. Remove the projects first.

## Requirements & Providers

<!-- Generated from versions.tf -->

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (hashicorp/aws) | >= 6.75.0 |

## Usage Examples

### Minimal Working Example

```hcl
module "studio" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/sagemaker-unified-studio?ref=<version>"

  application               = "shop"
  environment               = "dev"
  name                      = "analytics"
  kms_key_arn               = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  domain_execution_role_arn = "arn:aws:iam::111122223333:role/datazone-domain-execution"
}
```

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

## Inputs Specification

<!-- Generated from variables.tf -->

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | First part of the rendered name. | `string` | **Required** | Yes |
| environment | dev, staging or prod. | `string` | **Required** | Yes |
| name | Second part of the rendered name; the whole name is at most 64 characters. | `string` | **Required** | Yes |
| kms_key_arn | Key ARN that encrypts the domain. | `string` | **Required** | Yes |
| domain_execution_role_arn | Domain execution IAM role ARN. | `string` | **Required** | Yes |
| description | Domain description (at most 200 characters). | `string` | `""` | No |
| user_assignment | `MANUAL` or `AUTOMATIC` project membership. | `string` | `"MANUAL"` | No |
| service_role_arn | Service IAM role ARN. | `string` | `null` | No |
| tags | Caller tags (at most 46). | `map(string)` | `{}` | No |

## Outputs Specification

<!-- Generated from outputs.tf -->

| Name | Description | Sensitive |
| --- | --- | --- |
| id | Domain ID (dzd_...). | No |
| arn | Domain ARN. | No |
| name | Rendered name. | No |
| portal_url | Sign-in URL of the portal. | No |
| kms_key_arn | Caller's key ARN, read back. | No |
