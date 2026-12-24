# AWS ECR Module

Many container repositories in one call, private and public. You set the rules once in `defaults`, and change them only where one repository needs
something else.

With only the required inputs it creates nothing. `repositories = { api = {} }` gives you a private repository with fixed tags, encrypted with your key,
that deletes images without a tag after 14 days.

### Architecture & Managed Resources

```mermaid
flowchart LR
  defaults[defaults] --> repo["aws_ecr_repository.this[key]"]
  repos[repositories] -->|overrides| repo
  key[security/kms] -->|kms_key_arn| repo
  repo --> life["aws_ecr_lifecycle_policy.this[key]"]
  repo --> policy["aws_ecr_repository_policy.this[key]"]
  repo -->|repository_urls| use[compute/ecs, compute/lambda, compute/eks/cluster]
  repo -->|push_policy_json| role[security/iam/role of the pipeline]
  pubd[public_defaults] --> pub["aws_ecrpublic_repository.this[key]"]
  pubs[public_repositories] -->|overrides| pub
  cache[pull_through_cache] --> rule["aws_ecr_pull_through_cache_rule.this[prefix]"]
  alerts[alerts] --> event["aws_cloudwatch_event_rule.alert[label]"]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_ecr_repository.this["<key>"]` | One per entry | `repositories` |
| `aws_ecr_lifecycle_policy.this["<key>"]` | On: images without a tag, 14 days | The fields for old images |
| `aws_ecr_repository_policy.this["<key>"]` | With a `pull_from` or `push_from` field | Those fields |
| `aws_ecrpublic_repository.this["<key>"]`, `aws_ecrpublic_repository_policy.this["<key>"]` | One per entry | `public_repositories` |
| `aws_ecr_pull_through_cache_rule.this["<prefix>"]` | One per entry | `pull_through_cache` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | One per entry | `alerts` |

Settings of the whole registry, such as **scanning and copies to other Regions**, are in [`account-settings/ecr`](../../account-settings/ecr/README.md): they exist once for
each account and Region.

#### Defaults and overrides

- A field in `repositories["<key>"]` wins. A field that you leave out has the value of `defaults`.
- A list replaces the list of `defaults`. `pull_from = []` means that nobody else may pull from this repository.
- `null` means "as in `defaults`". So you cannot switch `keep_last` off for one repository; give that one its own `lifecycle_policy_json`.

| Field | Default | Meaning |
| --- | --- | --- |
| `immutable_tags` | `true` | A tag always means the same image |
| `changeable_tags` | `[]` | At most 5 tags that may move, such as `latest` or `dev-*` |
| `delete_untagged_after_days` | `14` | Old layers of a tag that moved |
| `keep_last` | - | Keep only this many images with a tag. **It does not look if an image is in use** |
| `archive_unused_after_days` | - | Move images that nobody pulls to the cheaper archive. They must be restored before the next pull |
| `delete_archived_after_days` | - | 90 or more |
| `lifecycle_policy_json` | - | Your own rules, in place of the four above |
| `pull_from`, `push_from` | `[]` | Account IDs, or ARNs of roles and users. `push_from` may also pull |
| `pull_from_organization_id` | - | Every account of the organization |
| `pull_from_lambda_in_accounts` | `[]` | Lambda functions in these accounts, also your own |
| `force_delete` | `false` | Delete the repository also with images |

Only in `repositories`: `repository_name` in place of `<application>-<environment>-<name>/<key>`, `kms_key_arn` and `tags`.

#### Who may use a repository

- **Your own account:** a role with `pull_policy_json` or `push_policy_json`. No entry in `pull_from` is needed.
- **Another account:** an entry here, and the policy at the role in that account. With your own key, the key must allow that account too.

#### Public repositories

**Everybody on the internet can pull their images, without a login.** Only an entry in `public_repositories` makes one. AWS keeps them in us-east-1, whatever the Region of
your provider is. They have no scan, no key and no rules for old images.

#### Pull through cache

`docker pull <account>.dkr.ecr.<region>.amazonaws.com/docker-hub/library/nginx:1` copies the image once and then serves it from your registry.

- The secret needs a name that starts with `ecr-pullthroughcache/` and the JSON `{"username": "...", "accessToken": "..."}`. Make it with `security/secrets-manager`, and store the value yourself.
- The role that pulls needs `ecr:BatchImportUpstreamImage` and, for a new repository, `ecr:CreateRepository`.
- AWS makes a missing repository with its own defaults. For your settings, make it here first, with `repository_name = "docker-hub/library/nginx"` and `immutable_tags = false`.

Creation templates of ECR are not used: this module already is the template.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `pull_from`, `push_from`, `pull_from_organization_id`, `pull_from_lambda_in_accounts` |
| Create it in another Region | `providers = { aws = aws.<alias> }`. Public ones are always in us-east-1 |
| Copy it to other Regions | `replication` of `account-settings/ecr`. Make the repository there too, or it gets the defaults of AWS |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Signing of images by ECR | Console or CLI | |

### Security & Compliance Guardrails

- **Scan on push is a setting of the registry.** AWS is retiring the setting on the repository, so the module leaves it out, and skips the rule `AWS-0030` of the scanner. Call
  `account-settings/ecr` once: it scans every image.
- The scanner rule `AWS-0031` (tags that can move) is skipped, because one repository may allow it with `immutable_tags = false`. The default stays fixed.
- Tags are fixed, so nobody can swap an image that you have tested.
- A repository with images cannot be deleted by mistake.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | `force_delete` is `false`: AWS refuses to delete a repository with images. |
| Backup | Not supported by AWS Backup. Use `replication` of `account-settings/ecr`. |
| Encryption | Your key by default. `encryption = "aws_key"` uses AES-256 of AWS. |
| Encryption in transit | ECR accepts only HTTPS. |
| Logging | Pulls and pushes are in CloudTrail. |
| Alarms | ECR only counts pulls, so there is no alarm. `alerts` cover events. |
| IAM | The module makes no role. It gives you policies for one repository each. |
| Public access | Off. Only `public_repositories` are public. |
| High availability | Regional, run by AWS. |
| Secrets | Only the ARN of your secret, for the cache. |
| Cost | Storage and traffic. Images without a tag go after 14 days. |

#### Alerts

| Event | You get a message when |
| --- | --- |
| `critical_findings` (default) | A scan finds a critical vulnerability. Only with basic scanning; with enhanced scanning use `security/inspector` |
| `scan_finished` | A scan ends |
| `image_pushed`, `image_deleted` | An image comes or goes |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-24: no resource is deprecated in provider 6.75.0, and ECR is on none of the AWS maintenance, sunset or shutdown lists. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "ecr" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecr?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "images"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  repositories = {
    api    = {}
    worker = {}
  }
}
```

### Complete Production Example

Six private repositories, two public ones, a cache for Docker Hub, scanning and copies, and a role for the pipeline.

These cannot be combined: `lifecycle_policy_json` and the four fields for old images (it wins); `kms_key_arn` and `encryption = "aws_key"`; `role_arn` and a public registry in `pull_through_cache`.

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "images"
  service_principals = {
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-image-alerts" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "image-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "docker_hub_login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "docker-hub"
  secret_name = "ecr-pullthroughcache/docker-hub"
  kms_key_arn = module.kms.arn
}

module "registry" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecr?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "registry"
  scanning      = { type = "BASIC", scan_on_push = ["*"] }
  blob_mounting = true

  replication = {
    spare = { regions = ["us-east-1"], prefixes = ["shop-prod-"] }
  }
}

module "ecr" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecr?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "images"
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn
  tags        = { Team = "platform" }

  defaults = {
    immutable_tags             = true
    changeable_tags            = ["latest"]
    delete_untagged_after_days = 7
    keep_last                  = 50
    pull_from                  = ["444455556666"]
  }

  repositories = {
    api = {}
    web = { keep_last = 20 }
    worker = {
      archive_unused_after_days    = 90
      delete_archived_after_days   = 180
      pull_from_lambda_in_accounts = ["111122223333", "444455556666"]
    }
    preview = {
      immutable_tags             = false
      changeable_tags            = []
      delete_untagged_after_days = 1
      pull_from                  = []
      force_delete               = true
      tags                       = { Purpose = "pull-requests" }
    }
    base = { repository_name = "base/node", pull_from_organization_id = "o-abcdefghij" }
    nginx = {
      repository_name = "docker-hub/library/nginx"
      immutable_tags  = false
      lifecycle_policy_json = jsonencode({
        rules = [{
          rulePriority = 1
          description  = "Delete copies that nobody pulled for a month"
          selection    = { tagStatus = "any", countType = "sinceImagePulled", countUnit = "days", countNumber = 30 }
          action       = { type = "expire" }
        }]
      })
    }
  }

  public_defaults = {
    architectures     = ["x86-64", "ARM 64"]
    operating_systems = ["Linux"]
  }

  public_repositories = {
    cli = {
      description = "Command line tool of the shop"
      about       = "# Shop CLI"
      usage       = "docker run public.ecr.aws/example/shop-images-cli"
    }
    sdk = { description = "Build image for partners", architectures = ["x86-64"] }
  }

  pull_through_cache = {
    docker-hub = { upstream = "docker-hub", secret_arn = module.docker_hub_login.arn }
    kubernetes = { upstream = "kubernetes" }
  }

  alerts = {
    findings = { sns_topic_arn = module.alerts.arn, events = ["critical_findings"] }
    deleted  = { sns_topic_arn = module.alerts.arn, events = ["image_deleted"], enabled = false }
  }
}

module "pipeline_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "pipeline"
  trusted_oidc = {
    github = {
      provider_arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
      subjects     = ["repo:example/shop:ref:refs/heads/main"]
    }
  }

  inline_policies = {
    push-api = { json = module.ecr.push_policy_json["api"] }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `defaults` | Settings of every private repository. See [the table](#defaults-and-overrides). | `object({...})` | `{}` | No |
| `repositories` | Key to overrides of `defaults`, with `repository_name`, `kms_key_arn` and `tags`. | `map(object({...}))` | `{}` | No |
| `public_defaults` | `{ description, about, usage, architectures = [], operating_systems = [], logo_base64, push_from = [], force_delete = false }`. | `object({...})` | `{}` | No |
| `public_repositories` | Key to overrides of `public_defaults`, with `repository_name` and `tags`. **Public.** | `map(object({...}))` | `{}` | No |
| `pull_through_cache` | Prefix to `{ upstream, secret_arn, role_arn, upstream_prefix }`. | `map(object({...}))` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key for the private repositories. | `string` | `null` | No |
| `alerts` | Label to `{ sns_topic_arn, events = ["critical_findings"], enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `arns` | Key to ARN. | No |
| `ids` | Key to full name. | No |
| `repository_urls` | Key to address. For the image of ECS, Lambda and Batch. | No |
| `public_repository_urls` | Key to public address. | No |
| `pull_policy_json` | Key to a policy that lets a role pull. For `security/iam/role`. | No |
| `push_policy_json` | Key to a policy that lets a role push. For `security/iam/role`. | No |
| `alert_rule_arns` | Label to the ARN of its rule. For the policy of the SNS topic. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name`, a key or `repository_name` | A new, empty repository. AWS refuses to delete the old one while it has images |
| `encryption` or a `kms_key_arn` | The same: ECR cannot change the key of a repository |
| All other fields | In place. A new rule for old images works within 24 hours |

**Test a rule for old images before you use it:** the console shows what it would delete.

### Sandbox test

`tests/sandbox` makes private and public repositories with every kind of rule, and a cache. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test). The key stays in "Pending deletion" for 7 days. The public repository is visible to everybody while the test runs.

## AWS References

- Tags: https://docs.aws.amazon.com/AmazonECR/latest/userguide/image-tag-mutability.html
- Rules for old images: https://docs.aws.amazon.com/AmazonECR/latest/userguide/LifecyclePolicies.html
- Pull through cache: https://docs.aws.amazon.com/AmazonECR/latest/userguide/pull-through-cache.html
- Scan setting on a repository is being retired: https://docs.aws.amazon.com/AmazonECR/latest/APIReference/API_CreateRepository.html
- Events: https://docs.aws.amazon.com/AmazonECR/latest/userguide/ecr-eventbridge.html
