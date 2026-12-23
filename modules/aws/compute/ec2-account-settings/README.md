# AWS EC2 Account Settings Module

EC2, EBS and VPC settings that exist once per AWS account and Region. **Call it once per account and Region.**

With the required inputs and a KMS key, it turns on EBS encryption by default with your key, refuses new public EBS
snapshots and AMIs, makes new instances require IMDSv2, and denies the serial console. It leaves VPC block public
access alone.

**The first apply overwrites what the account has now. Destroy does not bring the old values back.** Read
[Destroy and removing a setting](#destroy-and-removing-a-setting) before you use it.

### Architecture & Managed Resources

```mermaid
flowchart LR
  bpa[vpc_block_public_access] --> vpc[aws_vpc_block_public_access_options.this]
  enc[ebs_encryption_by_default] --> ebs[aws_ebs_encryption_by_default.this]
  kms[security/kms] -->|kms_key_arn| key[aws_ebs_default_kms_key.this]
  choice[encryption] --> key
  key --> ebs
  snap[ebs_snapshot_block_public_access] --> snapres[aws_ebs_snapshot_block_public_access.this]
  ami[ami_block_public_access] --> amires[aws_ec2_image_block_public_access.this]
  imds[instance_metadata_defaults] --> imdsres[aws_ec2_instance_metadata_defaults.this]
  serial[serial_console_access] --> serialres[aws_ec2_serial_console_access.this]
  excl[network/vpc: exclusion of a VPC or subnet] -.-> vpc
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_vpc_block_public_access_options.this[0]` | When asked | `vpc_block_public_access` |
| `aws_ebs_encryption_by_default.this[0]` | By default | `ebs_encryption_by_default` |
| `aws_ebs_default_kms_key.this[0]` | By default | `ebs_encryption_by_default`, `encryption`, `kms_key_arn` |
| `aws_ebs_snapshot_block_public_access.this[0]` | By default | `ebs_snapshot_block_public_access` |
| `aws_ec2_image_block_public_access.this[0]` | By default | `ami_block_public_access` |
| `aws_ec2_instance_metadata_defaults.this[0]` | By default | `instance_metadata_defaults` |
| `aws_ec2_serial_console_access.this[0]` | By default | `serial_console_access` |

These settings take no names and no tags, so there is no `tags` input. `application`, `environment` and `name` appear only
in the error messages of the key check.

The default key is set before encryption by default is turned on (`depends_on`), so that no new volume gets the AWS key
in between. It is also set only after the key check has passed.

#### Choosing inputs

Each setting is its own input. `null` means: this module does not manage it.

| Input | Default | Why this default | What can break |
| --- | --- | --- | --- |
| `vpc_block_public_access` | `null`, left alone | It can take a public website offline | Everything that uses an internet gateway |
| `ebs_encryption_by_default` | `true` | Encryption at rest is on by default. Existing volumes do not change | Sharing AMIs and snapshots, and Auto Scaling without the [key policy](#the-ebs-default-key) |
| `encryption` | `customer_key` | Your own key | As above |
| `ebs_snapshot_block_public_access` | `block-new-sharing` | Nothing public by default. Snapshots that are public now stay public | A job that publishes snapshots |
| `ami_block_public_access` | `block-new-sharing` | The same, and AWS uses it for new accounts | A job that publishes AMIs |
| `instance_metadata_defaults` | IMDSv2 required, hop limit 2 | IMDSv2 stops the common theft of role credentials. Hop limit 2 lets containers reach it | **New instances** with software that uses only IMDSv1, also the next ones of an Auto Scaling group |
| `serial_console_access` | `false` | AWS has it off in a new account | Somebody who relies on the console for repairs |

| You need | Use |
| --- | --- |
| No internet access from outside, NAT keeps working | `vpc_block_public_access = "block-ingress"` |
| No internet access at all | `vpc_block_public_access = "block-bidirectional"` |
| Hide snapshots that are public now | `ebs_snapshot_block_public_access = "block-all-sharing"` |
| The AWS managed EBS key | `encryption = "aws_key"`, without `kms_key_arn` |
| Old software that needs IMDSv1 | `instance_metadata_defaults = { http_tokens = "optional" }`, or set it only in its launch template |
| No containers on the instances | `instance_metadata_defaults = { http_put_response_hop_limit = 1 }` |
| To manage only one setting | Set the other inputs to `null`, `ebs_encryption_by_default` too |

Before the first apply, look for software that uses IMDSv1: the CloudWatch metric `MetadataNoToken` of an instance counts
its calls.

#### VPC block public access

It stops traffic through internet gateways for every VPC of the Region, whatever the route tables and security groups
say.

| Mode | Inbound from the internet | Outbound through NAT or an egress-only gateway | Outbound straight through the internet gateway |
| --- | --- | --- | --- |
| `off` | Allowed | Allowed | Allowed |
| `block-ingress` | Blocked | Allowed | Blocked |
| `block-bidirectional` | Blocked | Blocked | Blocked |

- **Blocked means:** internet-facing load balancers, instances with a public IP, CloudFront VPC origins, Global
  Accelerator, and in bidirectional mode NAT too. Network Firewall and Gateway Load Balancer need an exclusion of their
  subnets.
- **Not affected:** transit gateway, Site-to-Site VPN, Client VPN, Cloud WAN and Verified Access.
- **Exclude first.** `network/vpc` can exclude a VPC or some of its subnets. An exclusion can exist while block public
  access is off, so create it before you turn on a mode, for example with `depends_on = [module.vpc]` on this call.
- An exclusion with `allow-egress` matters only in `block-bidirectional`.
- AWS allows 50 exclusions for each account and Region.
- Do not exclude only one subnet of an internet-facing load balancer: it receives there and forwards to all targets.
- For a shared subnet, the setting of the account that owns the VPC counts.
- A change takes some minutes.

#### The EBS default key

With `encryption = "customer_key"`, every new volume that names no key uses `kms_key_arn`, also volumes from
unencrypted AMIs. The key must be a symmetric key of the same account and Region. Create it with `security/kms`.

| Who | What the key needs |
| --- | --- |
| People and roles that launch instances or create volumes | `kms:CreateGrant`, `kms:Decrypt`, `kms:DescribeKey`, `kms:GenerateDataKeyWithoutPlaintext` and `kms:ReEncrypt*` in their IAM policy. The default key policy of `security/kms` allows IAM to do this. Also the EBS CSI driver of EKS |
| **Auto Scaling** (also behind EKS managed node groups and other services) | Its service-linked role `AWSServiceRoleForAutoScaling` must be in the key policy: `key_user_arns` **and** `grant_user_arns` of `security/kms`, as in the [complete example](#complete-production-example) |
| Spot Fleet with encrypted AMIs or snapshots | The same for `AWSServiceRoleForEC2SpotFleet`, or a grant |
| Another account that uses your AMIs or snapshots | A statement in `key_policy_statements` of `security/kms` |

- **Without the entry for Auto Scaling, new instances fail to start**, also in groups that worked before.
- The role must exist before the key policy can name it. AWS creates it with the first Auto Scaling group. In a new
  account, run once: `aws iam create-service-linked-role --aws-service-name autoscaling.amazonaws.com`.
- With `aws_key`, Auto Scaling needs nothing. But AMIs and snapshots encrypted with `aws/ebs` **cannot be shared with
  another account**.
- An encrypted AMI or snapshot cannot be made public, with either key.
- If you disable or delete the key, instances fail to start.
- While encryption by default is on, a single volume cannot be left unencrypted.

#### The organization can force settings

A declarative policy (`DECLARATIVE_POLICY_EC2`) sets these for all accounts and Regions of an organization or OU: VPC
block public access, snapshot and AMI block public access, instance metadata defaults and the serial console. **It does
not cover EBS encryption by default or the default key.**

While a policy sets a value, the account cannot change it, and an apply that tries fails. So:

1. Set the input of that setting to `null`.
2. If Terraform managed it before, also run `terraform state rm '<address>'` before the next apply, such as
   `module.ec2_account_settings.aws_vpc_block_public_access_options.this[0]`. Without this, Terraform tries to undo the
   setting, which the policy refuses.

`security/organization` can create the policy. It needs `ec2.amazonaws.com` in `trusted_services`:

```hcl
  trusted_services = ["ec2.amazonaws.com"]

  policies = {
    ec2-baseline = {
      type = "DECLARATIVE_POLICY_EC2"
      root = true
      json = jsonencode({
        ec2_attributes = {
          vpc_block_public_access = {
            internet_gateway_block = {
              mode               = { "@@assign" = "block_ingress" }
              exclusions_allowed = { "@@assign" = "enabled" }
            }
          }
          snapshot_block_public_access = { state = { "@@assign" = "block_new_sharing" } }
          image_block_public_access    = { state = { "@@assign" = "block_new_sharing" } }
          serial_console_access        = { status = { "@@assign" = "disabled" } }
        }
      })
    }
  }
```

With `exclusions_allowed` set to `disabled`, `network/vpc` cannot create exclusions. When a policy is detached, AWS
puts back the values from before it.

#### Destroy and removing a setting

Removing an input that was set (`null`), or destroying the module, does this:

| Setting | On destroy | Note |
| --- | --- | --- |
| VPC block public access | Set to `off` | **Opens** the VPCs again |
| EBS encryption by default | **Turned off** | Also if it was on before this module |
| EBS default key | Reset to `aws/ebs` | Also when you change `encryption` to `aws_key` |
| Snapshot block public access | Set to `unblocked` | Also if it was blocked before |
| AMI block public access | **Left as it is** | Set `unblocked` and apply first, to allow sharing again |
| Instance metadata defaults | All four set to no preference | AMIs and launch settings decide again |
| Serial console access | Disabled | Also if it was enabled before |

To give a setting to another tool without changing it, set the input to `null` and run `terraform state rm` for its
resource before the next apply.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | Does not apply: each account has its own settings. A declarative policy sets them for many accounts |
| Create it in another Region | One call for each Region: `providers = { aws = aws.<alias> }`. Each Region needs its own key, or a replica of a multi-Region key |
| Copy it to other Regions | Not supported by AWS: every Region has its own settings |

#### Argument coverage

Every argument of the seven resources in `hashicorp/aws` v6.75.0, and the input that sets it.

| Resource | Argument | Input |
| --- | --- | --- |
| `aws_vpc_block_public_access_options` | `internet_gateway_block_mode` | `vpc_block_public_access` |
| `aws_ebs_encryption_by_default` | `enabled` | `ebs_encryption_by_default` |
| `aws_ebs_default_kms_key` | `key_arn` | `kms_key_arn` |
| `aws_ebs_snapshot_block_public_access` | `state` | `ebs_snapshot_block_public_access` |
| `aws_ec2_image_block_public_access` | `state` | `ami_block_public_access` |
| `aws_ec2_instance_metadata_defaults` | `http_tokens`, `http_put_response_hop_limit`, `http_endpoint`, `instance_metadata_tags` | Same names in `instance_metadata_defaults` |
| `aws_ec2_serial_console_access` | `enabled` | `serial_console_access` |
| All | `region` | Not an input: the Region of the provider |
| Block public access of VPCs and AMIs | `timeouts` | Not an input: the defaults are enough |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-23.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| IMDSv2 enforcement (`HttpTokensEnforced`) | `aws ec2 modify-instance-metadata-defaults --http-tokens-enforced enabled`, or a declarative policy | Without it, a launch can still ask for IMDSv1. Turn it on when nothing needs IMDSv1 |

**Not covered:** Allowed AMIs (`aws_ec2_allowed_images_settings`), which needs a list of trusted image owners, and the
default CPU credits of burstable instances (`aws_ec2_default_credit_specification`), which is about cost.

#### What Terraform does not show

- Snapshots and AMIs that are public now.
- Running instances that still allow IMDSv1, and volumes that are not encrypted. The settings act only on new ones.

### Security & Compliance Guardrails

- **Nothing that can cut running traffic is on by default.**
- **The key is checked before it is set:** enabled, yours, symmetric, and in the same account and Region.
- Protect the settings with IAM or an SCP, or force them with a declarative policy: an administrator of the account can
  change them by hand until the next apply.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | AWS has none for these settings. See [Destroy](#destroy-and-removing-a-setting). |
| Backup | Nothing to back up: the code is the copy. |
| KMS encryption | EBS encryption by default with your key, or `aws_key`. See [The EBS default key](#the-ebs-default-key). |
| Encryption in transit | All calls to AWS use HTTPS. |
| Logs | The module creates no log group. CloudTrail records every change. |
| Alarms and alerts | None. No metric for these settings. EventBridge alerts for changes are not built. |
| IAM | Creates no role. |
| Public access | New public snapshots and AMIs are refused by default. VPC block public access is your choice. |
| High availability | Regional settings, managed by AWS. |
| Secrets | None. |
| Cost | The settings are free. A KMS key costs money each month and for each use. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Tested with Terraform 1.17.3 and provider 6.75.0, without AWS: the sandbox test has not run yet.
On 2026-12-23 none of the resources or arguments was deprecated in the provider, and the features were on none of the
AWS maintenance, sunset or shutdown lists.

## Usage Examples

### Minimal Working Example

The key ARN is a placeholder. The key needs the [entry for Auto Scaling](#the-ebs-default-key). Without a key, set
`encryption = "aws_key"`.

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "ec2_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2-account-settings?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ec2"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
}
```

### Complete Production Example

Every input, with the key and its entries for Auto Scaling, and a second call for another account and Region. The
account IDs and the role are placeholders.

- **The Auto Scaling role must exist**, see [The EBS default key](#the-ebs-default-key).
- `block-ingress` cuts public websites. Exclude their VPCs or subnets with `network/vpc` first.
- `block-all-sharing` hides snapshots that are public now.

```hcl
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "workload"
  region = "us-west-2"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  autoscaling_role_arn = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ebs"
  description = "Default key for EBS volumes."

  key_user_arns   = { autoscaling = local.autoscaling_role_arn }
  grant_user_arns = { autoscaling = local.autoscaling_role_arn }
}

module "ec2_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2-account-settings?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ec2"

  vpc_block_public_access = "block-ingress"

  ebs_encryption_by_default = true
  encryption                = "customer_key"
  kms_key_arn               = module.kms.arn

  ebs_snapshot_block_public_access = "block-all-sharing"
  ami_block_public_access          = "block-new-sharing"

  instance_metadata_defaults = {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    http_endpoint               = "enabled"
    instance_metadata_tags      = "disabled"
  }

  serial_console_access = false
}

module "ec2_account_settings_workload" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2-account-settings?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "ec2"

  encryption = "aws_key"
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name in the error messages of the key check. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name in the error messages of the key check. | `string` | `**Required**` | Yes |
| `vpc_block_public_access` | `off`, `block-ingress` or `block-bidirectional`. `null` leaves it alone. | `string` | `null` | No |
| `ebs_encryption_by_default` | `true` on, `false` off, `null` left alone. | `bool` | `true` | No |
| `encryption` | Default EBS key: `customer_key` or `aws_key`. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Key ARN. Needed while `ebs_encryption_by_default` is `true` and `encryption` is `customer_key`, not allowed otherwise. | `string` | `null` | No |
| `ebs_snapshot_block_public_access` | `block-new-sharing`, `block-all-sharing`, `unblocked` or `null`. | `string` | `"block-new-sharing"` | No |
| `ami_block_public_access` | `block-new-sharing`, `unblocked` or `null`. | `string` | `"block-new-sharing"` | No |
| `instance_metadata_defaults` | `{ http_tokens = "required", http_put_response_hop_limit = 2, http_endpoint = "no-preference", instance_metadata_tags = "no-preference" }` or `null`. | `object({...})` | `{}` | No |
| `serial_console_access` | `true` allows, `false` denies, `null` left alone. | `bool` | `false` | No |

## Outputs Specification

None. These settings have no ARN, and no other module takes a value of this one.

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| First apply | **Overwrites the current values of the settings that are not `null`.** |
| `kms_key_arn` | Resets to `aws/ebs` and then sets the new key. A volume created in between gets the AWS key. Existing volumes keep their key, so keep the old key |
| `encryption` to `aws_key` | Resets the key to `aws/ebs`. A key that somebody set by hand is not reset |
| Any other value | Changed in place |
| Removing an input, or destroy | See [Destroy and removing a setting](#destroy-and-removing-a-setting) |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| Instances of an Auto Scaling group end right after the start, with a KMS error | The key policy does not allow the Auto Scaling role | See [The EBS default key](#the-ebs-default-key) |
| The apply of a setting fails as managed by a declarative policy | The organization forces it | See [The organization can force settings](#the-organization-can-force-settings) |
| A website is offline | `vpc_block_public_access` without an exclusion | Add the exclusion, or set `off` |
| A new instance cannot read its credentials | It uses IMDSv1, or a container needs a higher hop limit | Change `instance_metadata_defaults` or its launch template |
| Settings change back and forth | Two stacks call this module for one account and Region | Keep one call |

### Sandbox test

`tests/sandbox` changes the account and Region you are logged in to. How to run it: [module standard, file
07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- **Use an account where nothing runs.** It turns on VPC `block-ingress` for a short time.
- At the end it turns encryption by default off, resets the key, unblocks snapshots, and leaves AMI block public access
  on. Put back by hand what the account had before.
- It does not work where a declarative policy sets one of the settings.
- The KMS key stays for 7 days until AWS deletes it.

## AWS References

- VPC block public access: https://docs.aws.amazon.com/vpc/latest/userguide/security-vpc-bpa-basics.html
- EBS encryption by default: https://docs.aws.amazon.com/ebs/latest/userguide/encryption-by-default.html
- Key policy for Auto Scaling: https://docs.aws.amazon.com/autoscaling/ec2/userguide/key-policy-requirements-EBS-encryption.html
- Snapshot block public access: https://docs.aws.amazon.com/ebs/latest/userguide/block-public-access-snapshots.html
- AMI block public access: https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/block-public-access-to-amis.html
- Sharing AMIs: https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/sharingamis-explicit.html
- Instance metadata defaults: https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/configuring-IMDS-new-instances.html
- Serial console: https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/configure-access-to-serial-console.html
- Declarative policies: https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_declarative_syntax.html
