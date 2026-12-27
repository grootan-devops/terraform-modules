# AWS ECR Account Settings Module

Settings of a whole container registry: scanning, signing, copies to other Regions and accounts, and who may write into it. **Call it once for each account and Region.** A second call in the same Region would
overwrite the first. The repositories are in [`compute/ecr`](../../compute/ecr/README.md).

With only the required inputs, every pushed image is scanned for known vulnerabilities, free of charge.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `account` |
| Create it | Once for each account and Region with images |
| Price while idle | None with the scan `BASIC`. `ENHANCED` has a price for each image |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `alerts[*].sns_topic_arn` | `integration/sns` `arn` | Who hears when a copy or the cache fails |

## Used by

No other module takes an output of this one yet.

## Values by environment

It knows no dev or prod. `replication` copies images to the Region or account of prod.

## Architecture & Managed Resources

```mermaid
flowchart LR
  scanning[scanning] --> scan["aws_ecr_registry_scanning_configuration.this"]
  settings[blob_mounting] --> account["aws_ecr_account_setting.this"]
  replication[replication] --> copies["aws_ecr_replication_configuration.this"]
  copies --> other[Registry in another Region or account]
  from[replicate_from, registry_statements] --> policy["aws_ecr_registry_policy.this"]
  signing[signing] --> rules["aws_cloudcontrolapi_resource.signing"]
  profile["aws_signer_signing_profile.this[label]"] --> rules
  profile -->|signing_policy_json| pipeline[security/iam/role of the pipeline]
  repos[compute/ecr] --> scan
  repos --> copies
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ecr_registry_scanning_configuration.this` | Always | `scanning` |
| `aws_ecr_account_setting.this` | Always: the current scanner and the current policy version | `blob_mounting` adds one |
| `aws_ecr_replication_configuration.this` | Off | `replication` |
| `aws_ecr_registry_policy.this` | Off | `replicate_from`, `registry_statements` |
| `aws_cloudcontrolapi_resource.signing` | Off | `signing` |
| `aws_signer_signing_profile.this["<label>"]` | One per entry without `profile` | `signing` |
| `aws_signer_signing_profile_permission.this["<label>/<account>"]` | Off | `signing[*].other_accounts` |
| `aws_ecr_pull_time_update_exclusion.this["<label>"]` | One per entry | `ignore_pulls_by` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | One per entry | `alerts` |

### Copies

- Only images that arrive after the setting are copied.
- **Another account:** that account calls this module with `replicate_from` and your account ID. Without it nothing arrives, and nobody gets a message.
- AWS makes the repository there with its own defaults: tags can move, and the key of AWS. For your settings call `compute/ecr` there first, with the same names.

### Signing

ECR signs each new image when it is pushed. A cluster can then refuse images that did not come through your pipeline, or that somebody changed.

```hcl
signing = { shop = { repositories = ["shop-prod-*"] } }
```

- **Each role that pushes needs the right to sign.** Give it `signing_policy_json["<label>"]` next to `push_policy_json` of `compute/ecr`. A role in another account needs the policy too, and its account in `other_accounts`.
- **Without this right there is no signature**, and AWS sends no event about it. Look at an image with `aws ecr describe-image-signing-status --repository-name <name> --image-id imageTag=<tag>`.
- Only images pushed after the setting are signed. An image that fits several entries gets several signatures.
- The module makes a signing profile of AWS Signer for each entry. AWS keeps its key and certificate. To share one profile between accounts, pass it as `profile = { arn }`. It must be in the same Region.
- 10 entries for each registry and Region, 100 filters in each.
- AWS Signer has [no price for images](https://docs.aws.amazon.com/signer/latest/developerguide/Welcome.html#whatis-pricing). A signature is a small file in the repository and is stored like an image.

**Signing alone stops nobody: something must check the signature.** In EKS that is an admission controller, [Kyverno or Gatekeeper with Ratify](https://docs.aws.amazon.com/eks/latest/userguide/image-verification.html), with the plugin of AWS Signer. Its trust policy names the ARN of the signing profile, `arn:aws:signer:<region>:<account>:/signing-profiles/<name>`, which is the `Resource` in `signing_policy_json`. For ECS a [Lambda function in the deployment](https://docs.aws.amazon.com/signer/latest/developerguide/ecs-verification.html) does the check. By hand it is `notation verify <image>@<digest>`.

The provider has no resource for the rules, so the module makes them through Cloud Control (`AWS::ECR::SigningConfiguration`). The person who applies needs `ecr:PutSigningConfiguration`, `ecr:GetSigningConfiguration`, `ecr:DeleteSigningConfiguration`, `signer:PutSigningProfile`, `signer:GetSigningProfile`, `signer:CancelSigningProfile`, `signer:TagResource`, `signer:UntagResource`, `signer:ListTagsForResource`, for `other_accounts` also `signer:AddProfilePermission`, `signer:ListProfilePermissions` and `signer:RemoveProfilePermission`, and for Cloud Control `cloudformation:CreateResource`, `GetResource`, `UpdateResource`, `DeleteResource`, `GetResourceRequestStatus` and `DescribeType`.

### Plans

| Feature | Input | `BASIC` (default) | `ENHANCED` |
| --- | --- | --- | --- |
| Scan when an image is pushed | `scan_on_push` | Yes | Yes |
| Packages of programming languages | - | No | Yes |
| Scan again when a new vulnerability is known | `continuous_scan` | Fails at plan | Yes |

**A filter without `*` counts for every repository whose name contains it:** `shop/api` also takes `workshop/api-old`. `shop/*` is only the start of the name.

`BASIC` is free. `ENHANCED` is Amazon Inspector, paid for each image and each new scan: [prices](https://aws.amazon.com/inspector/pricing/). To go back, set `BASIC` and remove `continuous_scan`; the findings of Inspector end.
The `critical_findings` alert of `compute/ecr` works only with `BASIC`.

### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | `replicate_from`, `registry_statements`, `signing[*].other_accounts` |
| Create it in another Region | One call for each Region that has repositories |
| Copy it to other Regions | The settings are not copied. `replication` copies the images |

### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Copy images that exist already (replication backfill) | Console or CLI | |
| Copy deletions too | Console or CLI | Leave it off for a spare copy |

Left out: `signing_material` and `signing_parameters` of the signing profile, because AWS keeps the certificate for images itself; `profile_version` and `statement_id_prefix`, because a right counts for every version; `role_arn`, `schema` and `type_version_id` of Cloud Control, because the login of Terraform and the current version of the type are enough.

Creation templates of ECR are left out: `compute/ecr` already is the template.

## Security & Compliance Guardrails

- The old scanner and the old version of the registry policy are never used.
- A signing profile is made only for images, and only the accounts in `other_accounts` may use it.
- A registry policy names each account and exact actions. `*` is refused.

### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not applicable: these are settings. |
| Backup | Not applicable. `replication` keeps a second copy of the images. |
| Encryption | A setting of each repository, in `compute/ecr`. |
| Encryption in transit | ECR accepts only HTTPS. |
| Logging | Not offered by ECR. Changes are in CloudTrail. |
| Alarms | No metric. See [Alerts](#alerts). |
| IAM | The module makes no role. |
| Public access | None. |
| High availability | `replication` to another Region is off. |
| Secrets | None. |
| Cost | Free. Copies cost storage and traffic, `ENHANCED` costs per image. |

### Alerts

| Event | You get a message when |
| --- | --- |
| `cache_failed` (default) | A pull through cache cannot copy an image |
| `cache_updated` | It copied one |
| `image_replicated` | An image from another Region or account arrived in this Region |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-24: no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Example

The code: [`examples/main.tf`](examples/main.tf).

**This example is paid**, because of `ENHANCED`.

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `sandbox`, `dev`, `test`, `qa`, `uat`, `staging`, `preprod` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags of the alerts, at most 46. | `map(string)` | `{}` | No |
| `scanning` | `{ type = "BASIC", scan_on_push = ["*"], continuous_scan = [] }`. | `object({...})` | `{}` | No |
| `replication` | Label to `{ regions = [], accounts = { <id> = [regions] }, prefixes = [] }`. | `map(object({...}))` | `{}` | No |
| `replicate_from` | Account ID to `{ prefixes = [] }`. | `map(object({...}))` | `{}` | No |
| `registry_statements` | Sid to `{ principal_arns, actions, prefixes = [] }`. | `map(object({...}))` | `{}` | No |
| `signing` | Label to `{ repositories = [], valid_months = 135, other_accounts = [], profile = { arn } }`. See [Signing](#signing). | `map(object({...}))` | `{}` | No |
| `blob_mounting` | Share layers between repositories. | `bool` | `null` | No |
| `ignore_pulls_by` | Roles and users whose pulls do not count: a label to the ARN. | `map(string)` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events = ["cache_failed"], enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | ID of the registry. For `replication.accounts` of another account. | No |
| `signing_policy_json` | Label to a policy that lets a role sign, for `inline_policies` of `security/iam/role`. | No |
| `alert_rule_arns` | Label to the ARN of its rule. For the policy of the SNS topic. | No |

The registry has no ARN.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| All inputs | In place |
| Removing the module | Scanning goes back to manual. The copies that exist stay |
| Removing `signing` | New images are not signed any more. Signatures that exist stay |
| `signing[*].valid_months`, the label, or `application`, `environment` and `name` with `signing` | **A new signing profile with a new ARN.** Add it to the trust policy of your cluster first, or the cluster refuses new images. The old profile is canceled: it cannot sign again, and its name can never be used again. So the provider adds a unique end to each name |
| Removing `blob_mounting` | The setting stays in AWS. Set `false` first |

### Sandbox test

`tests/sandbox` sets the free settings of a registry. How to run it: [module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- It makes two signing rules and two signing profiles. The profiles stay in the state "Canceled" after the test. It pushes no image, so it does not show a signature.
- Pass `-var sandbox_second_region=<another Region>` and `-var sandbox_principal_arn=<ARN of a role in the account>`.
- **It replaces the settings of the registry in this Region**, and removes them at the end.

## AWS References

- Scanning: <https://docs.aws.amazon.com/AmazonECR/latest/userguide/image-scanning.html>
- Copies: <https://docs.aws.amazon.com/AmazonECR/latest/userguide/replication.html>
- Rights for copies: <https://docs.aws.amazon.com/AmazonECR/latest/userguide/registry-permissions-create-replication.html>
- Signing: <https://docs.aws.amazon.com/AmazonECR/latest/userguide/managed-signing.html>
- Account settings: <https://docs.aws.amazon.com/AmazonECR/latest/APIReference/API_PutAccountSetting.html>
