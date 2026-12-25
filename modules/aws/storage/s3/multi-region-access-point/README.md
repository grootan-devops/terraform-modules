# Amazon S3 Multi-Region Access Point Module

One address for buckets in several Regions. AWS sends each request to the nearest bucket, and you can take a Region out when it fails, without a change in the apps.

With only the required inputs you get an access point over your buckets where every bucket answers, nothing is public, and no other account has access. **It copies no files:** that is the job of `replication` in [`storage/s3/standard`](../standard/README.md).

### Architecture & Managed Resources

```mermaid
flowchart LR
  a["storage/s3/standard, Region 1"] -->|"buckets[region].name"| mrap["aws_s3control_multi_region_access_point.this"]
  b["storage/s3/standard, Region 2"] -->|"buckets[region].name"| mrap
  a <-->|replication, two_way| b
  active["buckets[region].active, failover_region"] --> routes["aws_s3control_multi_region_access_point_routes.this"] --> mrap
  allow["allow, only_from_vpc_ids"] --> policy["aws_s3control_multi_region_access_point_policy.this"] --> mrap
  mrap -->|writer_policy_json| role[security/iam/role]
  mrap -->|arn| app[App with an AWS SDK]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_s3control_multi_region_access_point.this` | Always | `buckets`, `access_point_name` |
| `aws_s3control_multi_region_access_point_policy.this` | Always | `allow`, `only_from_vpc_ids` |
| `aws_s3control_multi_region_access_point_routes.this` | Always | `buckets[*].active`, `failover_region` |

#### Choosing inputs

| You need | Use |
| --- | --- |
| The nearest bucket answers, and all take new files | The default, with two-way replication |
| One bucket works and the other waits | `active = false` for the one that waits |
| A role of this account | `reader_policy_json` or `writer_policy_json`, and nothing in `allow` |
| A role of another account | `allow`, a statement in **each** bucket policy, the same rights in its own policy, and each KMS key |
| Only private networks | `only_from_vpc_ids`, with a VPC endpoint |
| Only a second copy for emergencies, without one address | `replication` of `storage/s3/standard` alone |

**The access point does not know which bucket has a file.** Without replication, a request can reach a bucket that does not have it and get a 404. Even with replication a new file needs some time, mostly up to 15 minutes with `time_control`.

#### Failover

1. Change `active`: `true` for the healthy Region, `false` for the other one, and apply. New requests move within about 2 minutes.
2. Go back in the same way.

- `failover_region` takes the command. The default `us-west-2` works for buckets anywhere; pick another one if you have a bucket there.
- When Terraform cannot run in an emergency, for example because its state is in the broken Region, use the AWS CLI:
  `aws s3control submit-multi-region-access-point-routes --region <failover_region> --account-id <account> --mrap <arn> --route-updates Bucket=<bucket>,TrafficDialPercentage=0 Bucket=<other>,TrafficDialPercentage=100`.
  Then change `active` too, or the next apply moves the requests back.
- With all buckets active, AWS moves requests away from a broken Region by itself.
- Two buckets that take new files at the same time: the last change wins. Do not let two Regions write the same file.

#### How apps use it

- Give the SDK the `arn` in place of the bucket name. Requests need the signature SigV4A: check that your [SDK supports it](https://docs.aws.amazon.com/sdkref/latest/guide/feature-s3-mrap.html).
- A role needs credentials from a Regional STS endpoint. For the global one, set the token version in `account-settings/iam`.
- **In a VPC without internet:** `network/vpc-endpoint` with `service_name = "com.amazonaws.s3-global.accesspoint"`. The gateway endpoint of S3 does not work here. IPv6 is not supported.
- `network/cloudfront` takes `domain_name` as a custom origin, not as an S3 origin.
- S3 Batch Operations and anonymous requests are not supported. Copying a file works only with this access point as the target.

#### Rights in the buckets

In the same account the policy of the role is enough. For another account, each bucket must let the access point in, as the complete example shows:

```hcl
policy_statements = {
  MultiRegionAccessPoint = {
    actions    = ["s3:GetObject", "s3:GetObjectVersion", "s3:ListBucket"]
    principals = [{ type = "AWS", identifiers = ["*"] }]
    conditions = [{ test = "StringEquals", variable = "s3:DataAccessPointArn", values = [module.files.arn] }]
  }
}
```

- `*` is safe here: the condition allows only this access point, whose policy names the roles.
- Pass `module.<bucket>.name` to `buckets`, not `ready.name`: `ready` waits for the bucket policy, which waits for the `arn` of this module. That would be a circle.
- **Rules of this access point do not protect the bucket.** Who has rights on the bucket itself still gets in directly.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | `allow`, the bucket policies and the keys. Buckets of another account: `buckets[*].account_id`, and its owner adds the statement above |
| Create it in another Region | Global: one call for all Regions. The provider sends its commands to `us-west-2` by itself, and those for `active` to `failover_region` |
| Copy it to other Regions | Not needed. For another Region, see [Lifecycle and recreation](#lifecycle-and-recreation) |

**Regions that are off by default**, such as `eu-south-1`, must be on in every account that owns a bucket or sends requests.

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Tags | Not supported by AWS for this resource in the provider, so there is no `tags` input | Use a clear name |
| Removing the policy or the routes | Not possible in AWS. A destroy of only these two changes nothing | Without `allow` the policy only refuses requests without TLS |

#### Not covered

| Left out | Reason |
| --- | --- |
| Turning off the public access block | Anonymous requests are never possible here, and AWS cannot change it later |
| Only one bucket | It has no use, and a failover then fails |
| Part of the requests, such as 50 percent | AWS documents only 0 and 100 |

#### Lifecycle and recreation

| Change | Result |
| --- | --- |
| Another Region, bucket name or `account_id` in `buckets` | **A new access point.** AWS cannot change the buckets of one that exists |
| `application`, `environment`, `name`, `access_point_name` | **A new access point** |
| `active`, `failover_region`, `allow`, `only_from_vpc_ids`, `kms_key_arn` | Changed in place |

**A new access point has a new address, and the old one never comes back.** Apps with the old ARN stop working.

- With the same name the apply stops with an error and the old one stays, because Terraform makes the new one first and the name is taken.
- **To add a Region without an outage:** make a second call of this module with another `name`, move the apps to its `arn`, then remove the first call.
- A bucket cannot be deleted while an access point of the same account uses it.
- Creating one can take up to an hour.

### Security & Compliance Guardrails

- All four public access blocks are on and cannot be turned off.
- The policy refuses requests without TLS, and names each role of `allow`. Who may only write cannot list.
- `reader_policy_json` and `writer_policy_json` open the buckets only through this access point, with the condition `s3:DataAccessPointArn`.
- `only_from_vpc_ids` refuses everybody else, also admins and the AWS console, at this access point.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. A destroy keeps the buckets and their files, but the address is gone for good. |
| Backup | Nothing to back up: the files are in the buckets. |
| Encryption | The buckets encrypt. The access point stores nothing, so it has no `encryption` input. `buckets[*].kms_key_arn` adds the keys to the policies for roles. |
| Encryption in transit | Forced by the policy. |
| Logging | Requests are in the access logs of the buckets and in CloudTrail, with the address of the access point. Changes of the access point are in CloudTrail in `us-west-2`. |
| Alarms | Not offered: it has no metrics of its own. Watch the copies with the alarms of `storage/s3/standard`. |
| IAM | The module makes no role. It gives policies for yours. |
| Public access | Never without IAM rights. The address can be reached from the internet, unless you set `only_from_vpc_ids`. |
| High availability | Over your Regions. With all buckets active AWS avoids a broken Region by itself. |
| Secrets | None. |
| Cost | For each GB that goes through it, and more for requests from the internet: [prices](https://aws.amazon.com/s3/pricing/). No fixed price. Replication and the second bucket cost extra. |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-25: it is on none of the AWS lists of ending services, and no resource is deprecated in provider 6.75.0. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/multi-region-access-point?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "files"

  buckets = {
    eu-west-1 = { name = "shop-dev-files-ireland" }
    us-east-1 = { name = "shop-dev-files-virginia" }
  }
}
```

### Complete Production Example

Two buckets that copy to each other, one active and one waiting, an app of this account, a partner in another account that reads one folder, and access only from two VPCs.

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "frankfurt"
  region = "eu-central-1"
}

module "kms_ireland" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"

  key_policy_statements = {
    partner = {
      principals = { AWS = ["arn:aws:iam::444455556666:role/reports"] }
      actions    = ["kms:Decrypt"]
      conditions = [{ test = "StringEquals", variable = "kms:ViaService", values = ["s3.eu-west-1.amazonaws.com"] }]
    }
  }
}

module "kms_frankfurt" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.frankfurt }

  application = "shop"
  environment = "prod"
  name        = "files"

  key_policy_statements = {
    partner = {
      principals = { AWS = ["arn:aws:iam::444455556666:role/reports"] }
      actions    = ["kms:Decrypt"]
      conditions = [{ test = "StringEquals", variable = "kms:ViaService", values = ["s3.eu-central-1.amazonaws.com"] }]
    }
  }
}

module "bucket_ireland" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  kms_key_arn = module.kms_ireland.arn

  replication = {
    frankfurt = {
      bucket_arn     = module.bucket_frankfurt.ready.arn
      kms_key_arn    = module.kms_frankfurt.arn
      delete_markers = true
      two_way        = true
      time_control   = true
    }
  }

  policy_statements = {
    MultiRegionAccessPoint = {
      actions    = ["s3:GetObject", "s3:GetObjectVersion", "s3:ListBucket"]
      principals = [{ type = "AWS", identifiers = ["*"] }]
      conditions = [{ test = "StringEquals", variable = "s3:DataAccessPointArn", values = [module.files.arn] }]
    }
  }
}

module "bucket_frankfurt" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"
  providers = { aws = aws.frankfurt }

  application = "shop"
  environment = "prod"
  name        = "files"
  kms_key_arn = module.kms_frankfurt.arn

  replication = {
    ireland = {
      bucket_arn     = module.bucket_ireland.ready.arn
      kms_key_arn    = module.kms_ireland.arn
      delete_markers = true
      two_way        = true
      time_control   = true
    }
  }

  policy_statements = {
    MultiRegionAccessPoint = {
      actions    = ["s3:GetObject", "s3:GetObjectVersion", "s3:ListBucket"]
      principals = [{ type = "AWS", identifiers = ["*"] }]
      conditions = [{ test = "StringEquals", variable = "s3:DataAccessPointArn", values = [module.files.arn] }]
    }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "app"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    use-files = { json = module.files.writer_policy_json }
  }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/multi-region-access-point?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "files"
  access_point_name = "shop-prod-files-europe"
  failover_region   = "us-west-2"
  only_from_vpc_ids = ["vpc-0123456789abcdef0", "vpc-0123456789abcdef1"]

  buckets = {
    eu-west-1 = {
      name        = module.bucket_ireland.name
      account_id  = "111122223333"
      kms_key_arn = module.kms_ireland.arn
      active      = true
    }

    eu-central-1 = {
      name        = module.bucket_frankfurt.name
      account_id  = "111122223333"
      kms_key_arn = module.kms_frankfurt.arn
      active      = false
    }
  }

  allow = {
    partner = {
      principal_arns = ["arn:aws:iam::444455556666:role/reports"]
      access         = "read"
      prefix         = "reports/"
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. An access point of this kind takes no tags, so the labels appear only in the name. A change makes a new access point with a new address. | `string` | `**Required**` | Yes |
| `environment` | Environment label: dev, staging or prod. No default depends on it. | `string` | `**Required**` | Yes |
| `name` | Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change makes a new access point with a new address. | `string` | `**Required**` | Yes |
| `access_point_name` | Own name in place of <application>-<environment>-<name>, 3 to 50 characters. Apps never see it: they use the address, which AWS picks. A change makes a new access point with a new address. | `string` | `null` | No |
| `buckets` | One bucket for each Region, by Region, such as { eu-west-1 = { name = module.bucket.name } }, 2 to 17. account_id: only for a bucket of another account, which must allow this access point in its policy. kms_key_arn: key of the bucket, for reader_policy_json and writer_policy_json. active = false sends no requests there, for a bucket that waits for a failure; it can change at any time. Another Region, name or account_id makes a new access point with a new address. | `map(object({...}))` | `**Required**` | Yes |
| `failover_region` | Region that takes the command to change active: us-west-2 (default), us-east-1, ap-southeast-2, ap-northeast-1 or eu-west-1. Take one that is not in buckets, so that it still works when a Region of yours fails. | `string` | `"us-west-2"` | No |
| `allow` | Rights in the policy of the access point, by label: principal_arns (roles, users, or arn:aws:iam::<account>:root for a whole account), access (read, write or read_write) and prefix. Needed only for other accounts, which also need the right in each bucket policy. Roles of this account need only reader_policy_json or writer_policy_json. | `map(object({...}))` | `{}` | No |
| `only_from_vpc_ids` | Refuse every request that does not come from one of these VPCs through a VPC endpoint of the service com.amazonaws.s3-global.accesspoint. Empty (default) allows the internet, always with IAM rights. It counts only for this access point, not for the buckets. | `list(string)` | `[]` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Account ID and name of the access point, with : between them. | No |
| `arn` | ARN of the access point. Apps use it in place of a bucket name, and policy_statements of storage/s3/standard name it as s3:DataAccessPointArn. It is ready before the policy and the routes. | No |
| `alias` | Name that AWS picked, <letters>.mrap. It never comes back after the access point is deleted. | No |
| `domain_name` | Address <alias>.accesspoint.s3-global.amazonaws.com, for a custom origin of network/cloudfront and for requests without an SDK. Requests need SigV4A. | No |
| `reader_policy_json` | IAM policy for a role that lists and reads files through the access point, with the keys of buckets. Attach it with inline_policies of security/iam/role. | No |
| `writer_policy_json` | IAM policy for a role that lists, reads, writes and deletes files through the access point, with the keys of buckets. It includes what reader_policy_json allows. | No |

## Known caveats

| What you see | Why | Do |
| --- | --- | --- |
| 404 for a file that exists | The request went to a bucket without it | Replication. For old files, S3 Batch Replication |
| 403 from another account | One of the bucket policies, keys or policies of the role does not allow it | [Rights in the buckets](#rights-in-the-buckets) |
| 403 for everybody after `only_from_vpc_ids` | No VPC endpoint of the right service | `com.amazonaws.s3-global.accesspoint` |
| `InvalidToken` or `AllAccessDisabled` | A Region is off in one of the accounts | Turn it on in every account |
| `405 Method Not Allowed` for a failover | The access point has only one Region | Not possible with this module |
| `409 Conflict` for a failover | Two changes at the same time | Try again |

[Quotas](https://docs.aws.amazon.com/AmazonS3/latest/userguide/MultiRegionAccessPointRestrictions.html): 100 access points of this kind in an account, and 17 Regions for each.

### Sandbox test

`tests/sandbox` makes two buckets in `eu-west-1` and `eu-central-1`, an access point with one active bucket, and then a failover. How to run it: [module standard, file 07](../../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var sandbox_principal_arn=<ARN of an IAM role>`.
- It can take more than an hour. Nothing stays behind.
- It sends no requests, so it does not test rights, SigV4A or a VPC endpoint.

## AWS References

- What it is: https://docs.aws.amazon.com/AmazonS3/latest/userguide/MultiRegionAccessPoints.html
- Limits and Regions: https://docs.aws.amazon.com/AmazonS3/latest/userguide/MultiRegionAccessPointRestrictions.html
- Rights: https://docs.aws.amazon.com/AmazonS3/latest/userguide/MultiRegionAccessPointPermissions.html
- Failover: https://docs.aws.amazon.com/AmazonS3/latest/userguide/MrapFailover.html
- Replication: https://docs.aws.amazon.com/AmazonS3/latest/userguide/MultiRegionAccessPointBucketReplication.html
- VPC endpoint: https://docs.aws.amazon.com/AmazonS3/latest/userguide/MultiRegionAccessPointsPrivateLink.html
