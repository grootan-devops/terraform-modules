# AWS ECR Repository Module

Creates one private Amazon ECR repository named `<application>-<environment>-<name>`, encrypted
with the caller's customer managed KMS key, with immutable image tags and scan on push. It adds a
repository policy that grants pull and push to the IAM role or account root ARNs the caller lists,
and a lifecycle policy (by default untagged images expire 14 days after push). It outputs the
repository URL and two IAM identity policy documents (`pull_policy_json`, `push_policy_json`) that
the caller attaches to its pull and push roles. Compute modules (ECS, Lambda, Batch, EKS, SageMaker
AI, AgentCore) take `repository_url` and attach `pull_policy_json` themselves.

### Architecture & Managed Resources

![compute/ecr architecture: caller inputs, owned resources, outputs](docs/architecture.svg)

The diagram follows `docs/assets/architecture-template.svg` (standard 11). The table lists every
resource and when it is created.

| Resource | File | Created when |
| --- | --- | --- |
| `aws_ecr_repository.this` (KMS encryption with `kms_key_arn`, scan on push, `IMMUTABLE` or `IMMUTABLE_WITH_EXCLUSION` tags) | `ecr.tf` | Always |
| `aws_ecr_repository_policy.this["policy"]` | `repository_policy.tf` | `pull_principal_arns` or `push_principal_arns` is non-empty |
| `aws_ecr_lifecycle_policy.this["policy"]` | `lifecycle_policy.tf` | `lifecycle_policy.create = true` (default) |
| `data.aws_caller_identity.current`, `data.aws_region.current`, `data.aws_kms_key.this` | `data.tf` | Always (inline key check) |

There is no top-level `create`. The repository is always created. The lifecycle policy has its own
switch (`lifecycle_policy.create`); the repository policy exists exactly when a principal list is
non-empty. The policy JSON documents are built with `jsonencode` in `locals.tf`.

**Owned and referenced resources.** Owned: the repository, its repository policy and its lifecycle
policy. Referenced (inputs, never created): the KMS key (`kms_key_arn`) and the pull and push
principals. The module creates no role, attaches no policy, and creates no key, key policy, alias
or grant.

**Not managed (registry-level, account and Region-wide).** `aws_ecr_registry_policy`,
`aws_ecr_registry_scanning_configuration`, `aws_ecr_pull_through_cache_rule`,
`aws_ecr_replication_configuration`, `aws_ecr_repository_creation_template`,
`aws_ecr_account_setting` and `aws_ecr_pull_time_update_exclusion` act on every repository in the
registry; one stack owning them would override or reset every other stack's settings. They belong
to an account-baseline stack. Also not created: ECR Public repositories, an EventBridge rule for
`aws.ecr` events (use `integration/eventbridge`), an SNS topic, ECR VPC endpoints (a caller
concern), and the `aws_ecr_authorization_token` data source (it would put a registry credential in
state).

**Defaults** (the same in every environment; nothing depends on `environment`):

| Setting | Default |
| --- | --- |
| Encryption | `KMS` with `kms_key_arn` (fixed, not an input) |
| Scan on push | `true` (fixed, not an input) |
| `repository.image_tag_mutability` | `IMMUTABLE` |
| `repository.image_tag_mutability_exclusions` | `[]` |
| `repository.force_delete` | `false` |
| `pull_principal_arns`, `push_principal_arns` | `[]` (no repository policy) |
| `lifecycle_policy.create` | `true` |
| `lifecycle_policy.rules` | `null`: one rule `expire_untagged` (priority 1, `untagged`, `sinceImagePushed`, 14 days, `expire`) |

**Alarms: not supported.** There is no `alarms` input and no `alarm_arns` output. The only
repository metric is `AWS/ECR` `RepositoryPullCount` (dimension `RepositoryName`, statistic
`Sum`). It counts pulls, it is not an error signal, and no value is a safe default threshold.
`AWS/Usage` `CallCount` metrics for ECR are account and Region-wide quota metrics, not
repository-scoped. Scan results and push events are EventBridge events (source `aws.ecr`), not
CloudWatch metrics; route them with `integration/eventbridge`. If a pull-count alarm is added
later, its key is `pull_count_high`, off by default, with a caller-chosen threshold. Sources:
[repository metrics](https://docs.aws.amazon.com/AmazonECR/latest/userguide/ecr-repository-metrics.html),
[usage metrics](https://docs.aws.amazon.com/AmazonECR/latest/userguide/monitoring-usage.html),
[ECR events](https://docs.aws.amazon.com/AmazonECR/latest/userguide/ecr-eventbridge.html).

**Backup and recovery: exempt.** Amazon ECR is not listed on the
[AWS Backup feature availability page](https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html),
so this module creates no backup plan or vault, as for SQS. Images are build artifacts. Recovery
is a rebuild from source by the pipeline that built them, or a copy from a replica registry. Tags
are immutable, so a tag maps to one digest. Replication is a registry-wide setting and is not
managed here. Retention is controlled by `lifecycle_policy.rules` (default: untagged images expire
after 14 days). `repository.force_delete` defaults to `false`, so a destroy fails while images
exist. Restore procedure: rebuild and push, or copy from the replica registry, then run a pull
from a consumer role. ECR documents no native versioning or point-in-time recovery.

**High availability.** ECR repositories are Regional and the provider exposes no AZ or HA
argument, so there is no `ha` object. The HA control is the recovery path above. This README makes
no durability claim.

### Security & Compliance Guardrails

- **Encryption at rest.** `encryption_type = "KMS"` with the key ARN read back by the inline key
  check, never `var.kms_key_arn` itself (both arguments are ForceNew and the API returns an ARN, so
  a key ID would replace the repository on every plan). No `AES256`, no AWS managed `aws/ecr` key,
  no `KMS_DSSE` (dual-layer encryption is available only in AWS GovCloud (US) Regions). Source:
  [encryption at rest](https://docs.aws.amazon.com/AmazonECR/latest/userguide/encryption-at-rest.html).
- **Inline key check** (`data.tf`, standard 03 section 3.3). Six postconditions: the key is enabled;
  customer managed; key spec `SYMMETRIC_DEFAULT` (the allowed list); key usage `ENCRYPT_DECRYPT`;
  in the caller's account; in the caller's Region (ECR: "the key must exist in the same Region as
  your repository"). AWS services integrated with KMS use symmetric keys only
  ([symmetric and asymmetric keys](https://docs.aws.amazon.com/kms/latest/developerguide/symmetric-asymmetric.html)).
  When the key is created in the same apply, Terraform reads it, and so runs the check, during
  apply instead of plan.
- **Immutable tags.** `MUTABLE` and `MUTABLE_WITH_EXCLUSION` are rejected at plan.
  `IMMUTABLE_WITH_EXCLUSION` keeps 1 to 5 wildcard tag filters mutable (for example `dev-*`).
  Source: [tag mutability](https://docs.aws.amazon.com/AmazonECR/latest/userguide/image-tag-mutability.html).
- **Repository policy.** Least privilege from the two principal lists: `PullPrincipals`
  (`ecr:BatchGetImage`, `ecr:GetDownloadUrlForLayer`) and `PushPrincipals`
  (`ecr:BatchCheckLayerAvailability`, `ecr:CompleteLayerUpload`, `ecr:InitiateLayerUpload`,
  `ecr:PutImage`, `ecr:UploadLayerPart`). `Version 2012-10-17`, `Effect Allow`, sorted
  `Principal.AWS`, no `Resource` element (the policy is attached to the repository), no `Condition`,
  no Deny, never a `*` principal. Only IAM role ARNs and account root ARNs are accepted; `*`,
  users, service principals and assumed-role sessions fail at plan. An account root ARN grants the
  action to every principal of that account whose IAM policy also allows it, so prefer role ARNs.
  Source: [repository policies](https://docs.aws.amazon.com/AmazonECR/latest/userguide/repository-policies.html),
  [repository policy examples](https://docs.aws.amazon.com/AmazonECR/latest/userguide/repository-policy-examples.html).
- **The one `*` resource.** `pull_policy_json` and `push_policy_json` grant
  `ecr:GetAuthorizationToken` on `Resource: "*"`: the action is account-wide and every pull or push
  needs it in an IAM policy, which a repository policy cannot grant (standard 03 section 3.4). All
  other statements name the repository ARN.
- **Encryption in transit.** AWS requires TLS 1.2 or later on every ECR API call, so the policy has
  no TLS-only deny. Source: [infrastructure security](https://docs.aws.amazon.com/AmazonECR/latest/userguide/infrastructure-security.html).
- **Scanning.** `scan_on_push = true`. The ECR API marks repository-level
  `imageScanningConfiguration` deprecated in favour of registry-level scanning, which this module
  does not manage. With ENHANCED registry scanning, repositories that match no registry scan
  filter are not scanned; the account owner owns those filters. Source:
  [image scanning](https://docs.aws.amazon.com/AmazonECR/latest/userguide/image-scanning.html).
- **No public exposure.** ECR Public is not offered.
- **No secrets.** No secret input, no authorization token in state, no sensitive output.
  `repository_url` holds the account ID, as AWS defines it.
- **Security reference:** [Security in Amazon ECR](https://docs.aws.amazon.com/AmazonECR/latest/userguide/security.html)
  (no separate ECR security best practices page was located).

## Requirements & Providers

| Name | Version |
| --- | --- |
| Terraform | `>= 1.9.0` (cross-variable validation) |
| `hashicorp/aws` | `>= 6.75.0` |

Validated against `hashicorp/aws` **6.75.0** with Terraform 1.17.3. The pinned provider schema
(`terraform providers schema -json`) confirms the argument names used here, including the `id`
attribute of `aws_ecr_repository` (the provider's identity is the repository name). The
composition test uses `override_during` and so needs Terraform 1.11 or later; the module itself
needs 1.9. The module declares no `provider` block and no `region` input; the calling stack's
provider sets the Region. No child modules.

## Usage Examples

### Minimal Working Example

```hcl
module "ecr" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecr?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "api"
  kms_key_arn = module.kms.arn
}
```

### Complete Production Example

```hcl
module "ecr" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecr?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "api"
  kms_key_arn = module.kms.arn

  tags = { DataClassification = "internal" }

  repository = {
    image_tag_mutability            = "IMMUTABLE_WITH_EXCLUSION"
    image_tag_mutability_exclusions = ["dev-*"]
    force_delete                    = false
  }

  pull_principal_arns = [module.task_execution_role.arn]
  push_principal_arns = [module.image_builder_role.arn]

  lifecycle_policy = {
    rules = {
      expire_untagged = { priority = 1, tag_status = "untagged", count_type = "sinceImagePushed", count_number = 7 }
      keep_releases   = { priority = 2, tag_status = "tagged", tag_patterns = ["v*.*.*"], count_type = "imageCountMoreThan", count_number = 50 }
      expire_dev      = { priority = 3, tag_status = "tagged", tag_prefixes = ["dev-"], count_type = "sinceImagePushed", count_number = 30 }
      archive_stale   = { priority = 4, tag_status = "any", count_type = "sinceImagePulled", count_number = 180, action = "archive" }
      delete_archived = { priority = 5, tag_status = "any", count_type = "sinceImageTransitioned", count_number = 365 }
    }
  }
}

# Attach the identity policies to the roles (security/iam/role inline_policies).
#   task_execution_role: inline_policies = { ecr-pull = module.ecr.pull_policy_json }
#   image_builder_role:  inline_policies = { ecr-push = module.ecr.push_policy_json }
```

`examples/minimal` and `examples/complete` hold runnable versions, including the key
(`security/kms`) and the two roles (`security/iam/role`).

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | Application label; first part of the repository name and the `Application` tag. Lowercase letters, digits and `. _ -`, starting and ending with a letter or digit; no `/`. | `string` | **Required** | Yes |
| `environment` | `dev`, `staging` or `prod`. A label only. | `string` | **Required** | Yes |
| `name` | Component name; last part of the repository name. Same character rule as `application`. The rendered name must be a valid ECR name of 2 to 256 characters; it is never truncated. ForceNew. | `string` | **Required** | Yes |
| `kms_key_arn` | ARN or key ID (never an alias) of a customer managed symmetric `ENCRYPT_DECRYPT` key in the caller's account and Region. Encrypts the repository. ForceNew. | `string` | **Required** | Yes |
| `tags` | Additional tags. At most 46 distinct keys counting the 4 governance tags; keys 1 to 128 characters, not `aws:`; values at most 256. Governance tags win. | `map(string)` | `{}` | No |
| `repository` | `image_tag_mutability` (`IMMUTABLE` or `IMMUTABLE_WITH_EXCLUSION`, default `IMMUTABLE`), `image_tag_mutability_exclusions` (1 to 5 wildcard filters with `IMMUTABLE_WITH_EXCLUSION`, none with `IMMUTABLE`; each 1 to 128 characters of `[0-9a-zA-Z._*-]`, at most 2 `*`, unique; `filter_type` is `WILDCARD`), `force_delete` (default `false`). | `object({...})` | `{}` | No |
| `pull_principal_arns` | IAM role ARNs or account root ARNs granted pull in the repository policy. No `*`, users, services or sessions; no duplicates; order does not matter. | `list(string)` | `[]` | No |
| `push_principal_arns` | IAM role ARNs or account root ARNs granted push in the repository policy. Same rules as `pull_principal_arns`. A role that also pulls goes in both lists. | `list(string)` | `[]` | No |
| `lifecycle_policy` | `create` (default `true`); `rules`: `null` for the module default, or a map of stable rule id (`^[a-z][a-z0-9_]{0,63}$`) to `{ priority, description, tag_status, tag_prefixes, tag_patterns, count_type, count_number, action }` (see Lifecycle rules). | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Repository name (the provider's resource identity). | No |
| `arn` | Repository ARN. | No |
| `name` | Repository name `<application>-<environment>-<name>`. | No |
| `repository_url` | `<account>.dkr.ecr.<region>.amazonaws.com/<name>`, the image reference prefix. | No |
| `kms_key_arn` | Key ARN read back by the inline key check. Never null. | No |
| `pull_policy_json` | Identity policy for pull roles: `ecr:GetAuthorizationToken` on `*`; `ecr:BatchGetImage`, `ecr:GetDownloadUrlForLayer` on the repository. | No |
| `push_policy_json` | Identity policy for push roles: `ecr:GetAuthorizationToken` on `*`; the five push actions on the repository. | No |

`repository_url`, `pull_policy_json` and `push_policy_json` are module-specific outputs beyond the
standard 04 baseline. There is no `endpoint` (the repository URL is the contract), no
`alarm_arns` (no alarms), no `role_arn` (no role) and no `backup_plan_arn` (exempt).

## Lifecycle rules

| Field | Type | Default | Rendered as |
| --- | --- | --- | --- |
| `priority` | `number` | **Required** | `rulePriority`; unique positive integer |
| `description` | `string` | `null` | `description`; omitted when null |
| `tag_status` | `string` | **Required** | `tagStatus`: `tagged`, `untagged` or `any` |
| `tag_prefixes` | `list(string)` | `[]` | `tagPrefixList` |
| `tag_patterns` | `list(string)` | `[]` | `tagPatternList`; each at most 4 `*` |
| `count_type` | `string` | **Required** | `countType`: `imageCountMoreThan`, `sinceImagePushed`, `sinceImagePulled`, `sinceImageTransitioned` |
| `count_number` | `number` | **Required** | `countNumber`; positive integer |
| `action` | `string` | `"expire"` | `{"type":"expire"}`, or `archive` as `{"type":"transition","targetStorageClass":"archive"}` |

Derived: `countUnit = "days"` for the three `since*` count types only; `storageClass = "archive"`
for `sinceImageTransitioned` only (it selects archived images). Rules are emitted in ascending
`priority`, whatever the map order, because the API returns them sorted and the provider would
otherwise re-plan forever.

Rules checked at plan (V11): a `tagged` rule has exactly one of `tag_prefixes` or `tag_patterns`;
`untagged` and `any` rules have neither; at most 50 rules. Within one storage class (standard, or
archive for `sinceImageTransitioned`): at most one `untagged` rule, every `any` rule has a higher
priority number than every other rule, and no tag prefix or pattern repeats across rules.
`sinceImageTransitioned` needs `action = "expire"` and `count_number >= 90`.

**Archive warning.** An archived image cannot be pulled (404) until it is restored, and archived
images are not scanned. Lifecycle actions run within 24 hours of an image meeting the criteria.
Check the ECR lifecycle policy preview before adding an `archive` rule. There is no default
tag-count cap: expiring tagged images can break scale-out of a running service. Sources:
[lifecycle policies](https://docs.aws.amazon.com/AmazonECR/latest/userguide/LifecyclePolicies.html),
[lifecycle policy properties](https://docs.aws.amazon.com/AmazonECR/latest/userguide/lifecycle_policy_parameters.html),
[lifecycle policy examples](https://docs.aws.amazon.com/AmazonECR/latest/userguide/lifecycle_policy_examples.html),
[archiving images](https://docs.aws.amazon.com/AmazonECR/latest/userguide/archive-image.html).

## Plan-time validations

| # | Rule | Fails on |
| --- | --- | --- |
| V1 | `application` and `name` match `^[a-z0-9]([a-z0-9._-]*[a-z0-9])?$` | `var.application`, `var.name` |
| V2 | `environment` is `dev`, `staging` or `prod` | `var.environment` |
| V3 | The rendered name is a valid ECR repository name (single `.`, single `_`, double `__` or `-+` between lowercase letters and digits) of 2 to 256 characters; no truncation | `var.name` |
| V4 | At most 46 distinct tag keys counting the 4 governance tags (`setunion` of caller and governance keys), leaving room for the stack's `default_tags` | `var.tags` |
| V5 | `kms_key_arn` is a key ARN or key ID; alias and empty fail (null fails `nullable = false`) | `var.kms_key_arn` |
| V6 | `image_tag_mutability` is `IMMUTABLE` or `IMMUTABLE_WITH_EXCLUSION` | `var.repository` |
| V7 | 1 to 5 exclusions with `IMMUTABLE_WITH_EXCLUSION`, none with `IMMUTABLE` | `var.repository` |
| V8 | Each exclusion matches `^[0-9a-zA-Z._*-]{1,128}$`, has at most 2 `*`, and is unique | `var.repository` |
| V9 | Each principal is a role ARN or account root ARN, no duplicates within a list; the error names the list and index | `var.pull_principal_arns`, `var.push_principal_arns` |
| V10 | The repository policy is at most 10,240 characters | `aws_ecr_repository_policy.this` precondition |
| V11 | Lifecycle rule checks (see Lifecycle rules) | `var.lifecycle_policy` |
| V12 | `create = false` with non-null `rules` fails | `var.lifecycle_policy` |
| V13 | The lifecycle policy is at most 30,720 characters | `aws_ecr_lifecycle_policy.this` precondition |
| V14 | `rules = {}` with `create = true` fails (use `create = false`) | `var.lifecycle_policy` |
| V15 | Key enabled, customer managed, `SYMMETRIC_DEFAULT`, `ENCRYPT_DECRYPT`, same account, same Region | `data.aws_kms_key.this` postconditions |
| V16 | Tag keys 1 to 128 characters and not starting with `aws:`; tag values at most 256 characters; the error names the bad keys | `var.tags` |

V10 and V13 depend on the rendered JSON, so they are resource preconditions. They fire at plan
when the inputs are known (with role ARNs created in the same apply, at apply). Sources:
[CreateRepository](https://docs.aws.amazon.com/AmazonECR/latest/APIReference/API_CreateRepository.html),
[SetRepositoryPolicy](https://docs.aws.amazon.com/AmazonECR/latest/APIReference/API_SetRepositoryPolicy.html),
[ImageTagMutabilityExclusionFilter](https://docs.aws.amazon.com/AmazonECR/latest/APIReference/API_ImageTagMutabilityExclusionFilter.html),
[EncryptionConfiguration](https://docs.aws.amazon.com/AmazonECR/latest/APIReference/API_EncryptionConfiguration.html).

## Caller key policy statements

The module changes no key policy. Build these with `security/kms` when you create the key. ECR
creates two KMS grants on the key when it creates the repository (grantee: the repository) and
retires them when the repository is deleted. ECR itself calls `kms:GenerateDataKey` on push and
`kms:Decrypt` on pull through those grants, with encryption context `aws:s3:arn` and
`aws:ecr:arn` (the repository ARN). No service principal appears in the key policy, so there is no
`aws:SourceAccount` or `aws:SourceArn` statement.

| # | Principal | Actions | Conditions | Where |
| --- | --- | --- | --- | --- |
| KP1 | Account root | `kms:*` | none | `security/kms` always writes it |
| KP2 | The role that applies Terraform (creates and deletes the repository) | `kms:CreateGrant`, `kms:DescribeKey` | optional `kms:ViaService = ecr.<region>.amazonaws.com` | Key policy (`security/kms` `grant_user_arns` gives `CreateGrant` with `kms:GrantIsForAWSResource = true`; `key_user_arns` gives `DescribeKey`) or the role's IAM policy |
| KP3 | The same role | `kms:RetireGrant` | none | The role's IAM policy only (AWS: "must be added to the IAM policy of the user or role creating the repository"); `security/kms` grant users do not get it |
| KP4 | Pull and push roles | none | | ECR uses its own grants; to be confirmed in the sandbox |

Optional scoping: `kms:EncryptionContext:aws:ecr:arn` equal to
`arn:<partition>:ecr:<region>:<account>:repository/<application>-<environment>-<name>`. The name
is deterministic, so the key policy does not need this module's outputs (no cycle). `security/kms`
has no `kms:ViaService` or encryption-context input for key users, so these conditions are
hand-written by the caller. Source:
[encryption at rest](https://docs.aws.amazon.com/AmazonECR/latest/userguide/encryption-at-rest.html).

## Integration

| Side | Who | What the caller does |
| --- | --- | --- |
| Pull | ECS task execution, Lambda function, Batch job, EKS node, SageMaker AI and AgentCore roles | Put the role ARN in `pull_principal_arns` and attach `pull_policy_json` to the role |
| Push | CI roles (CodeBuild, pipeline, OIDC roles) | Put the role ARN in `push_principal_arns` and attach `push_policy_json` to the role |
| Cross-account | `arn:aws:iam::111122223333:root` or a role ARN of the other account | Both sides must allow: the repository policy here and an identity policy in the other account. The other account must have the Region enabled. The module cannot check either |

- Same-account access needs only one side (repository policy or identity policy).
  `ecr:GetAuthorizationToken` always needs the identity policy.
- **Lambda.** Lambda adds a `LambdaECRImageRetrievalPolicy` statement to the repository policy
  when it is missing and the caller may set repository policies. This module's policy is
  authoritative, so the next apply removes that statement. Attach `pull_policy_json` to the
  function's execution role and do not rely on the auto-added statement. Service principals
  (Lambda cross-account, CodeBuild) are not supported in the repository policy. Source:
  [Lambda container images](https://docs.aws.amazon.com/lambda/latest/dg/images-create.html).
- **Events.** ECR publishes `ECR Image Action` and `ECR Image Scan` events with source `aws.ecr`.
  Route them with `integration/eventbridge`.

## Known caveats and recreation risks

- **Rename replaces the repository.** `application`, `environment` and `name` form the repository
  name, which is ForceNew. With `force_delete = false` the destroy fails while images exist
  ("repository not empty"); copy the images first, or set `force_delete = true` deliberately.
- **A new key replaces the repository.** `encryption_configuration` and its key are ForceNew. A
  different `kms_key_arn` means a new repository: copy the images and switch the consumers.
  Rotation of the same key does not replace anything.
- **Lifecycle and repository policy replacement.** Both resources' `repository` argument and the
  lifecycle `policy` are ForceNew. A lifecycle policy change deletes and puts the policy; no image
  is touched.
- **The repository policy is authoritative.** Statements added elsewhere (console, Lambda) are
  removed on the next apply. The statements use fixed `Sid`s.
- **IAM eventual consistency.** A role created in the same apply as the repository policy that
  names it can fail with "Principal not found". The provider retries for 2 minutes; if it still
  fails, run apply again (standard 05).
- **KMS grants.** The grants ECR creates count against the per-key grant quota, even for deleted
  repositories. Do not retire them by hand; request a quota increase if needed.
- **Key check at apply.** When the key is created in the same apply as the repository, the inline
  key check (V15) runs at apply, not at plan.

## Quotas and limits

Not checked at plan (account quotas, standard 08 section 8.6). Source:
[ECR service quotas](https://docs.aws.amazon.com/AmazonECR/latest/userguide/service-quotas.html).

| Quota | Value |
| --- | --- |
| Registered repositories per Region | 100,000 (adjustable) |
| Images per repository | 100,000 (adjustable) |
| Tags per image | 1,000 |
| Basic scans per 24 hours | 100,000; one scan per image per 24 hours |
| Request rates | For example `PutImage` 10 per second |
| Lifecycle rules per policy | 50 (checked at plan, V11) |
| Lifecycle policy length | 30,720 characters (checked at plan, V13) |
| Repository policy length | 10,240 characters (checked at plan, V10) |

## Testing

- `tests/unit.tftest.hcl`: mock provider only; every input default, the policy JSON, the
  lifecycle rendering, the outputs, the boundary passes, and one `expect_failures` run per
  validation. A null `kms_key_arn` is rejected by `nullable = false` as a hard error that
  `expect_failures` cannot catch, so the suite tests the empty string instead.
- `tests/compositions/ecr/`: plan-only composition of `security/kms`, two `security/iam/role`
  roles and this module, with the role ARNs unknown at plan.
- `tests/sandbox/integration.tftest.hcl`: real AWS, run with
  `terraform test -test-directory=tests/sandbox` in a sandbox account. The file header lists the
  manual checks (tag immutability, pull without KMS permission, push-only role, empty plan after
  apply, RSA key refused).
