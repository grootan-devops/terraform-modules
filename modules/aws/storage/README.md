# Storage modules

Files, tables and backups. Data belongs to the layer `data`, apart from the app that uses it.

| Module | Service | What it does |
| --- | --- | --- |
| [`s3/standard`](s3/standard/README.md) | S3 | A private, encrypted bucket that cleans up after itself. Options: log bucket, public files, copies to other Regions or accounts, access points, messages |
| [`s3/table`](s3/table/README.md) | S3 Tables | Tables for Athena, Spark and Redshift (Apache Iceberg), with copies to other Regions |
| [`s3/vector`](s3/vector/README.md) | S3 Vectors | Vectors for AI search, also for Bedrock |
| [`s3/files`](s3/files/README.md) | S3 Files | A bucket, or one folder of it, as a file system for servers, containers and functions |
| [`s3/express`](s3/express/README.md) | S3 Express One Zone | A very fast bucket in one zone, for caches and machine learning. The files are lost when the zone is lost |
| [`s3/multi-region-access-point`](s3/multi-region-access-point/README.md) | S3 | One address for buckets in several Regions, with failover |
| [`efs`](efs/README.md) | EFS | A shared file system over several zones, with a folder for each app and a copy in another Region |
| [`backup`](backup/README.md) | AWS Backup | A vault, and plans that say what is backed up, when and for how long. Copies, locks and restore tests |

## Which one

| You need | Take |
| --- | --- |
| Files of an app, uploads, exports | `s3/standard`. It is the right one in most cases |
| Tables for SQL | `s3/table` |
| Vectors for search by meaning | `s3/vector` |
| Files for many servers at once | `efs`, or `s3/files` when they are in a bucket already |
| A very fast cache in one zone | `s3/express` |
| One address over several Regions | `s3/multi-region-access-point` |
| Backups that nobody can delete | `backup` |

## How they fit together

```mermaid
flowchart LR
  kms[security/kms] -->|arn| bucket[s3/standard]
  bucket -->|ready| files[s3/files]
  bucket -->|name| address[s3/multi-region-access-point]
  bucket -->|messages| sqs[integration/sqs, compute/lambda]
  bucket -->|bucket_regional_domain_name| cf[network/cloudfront]
  backup -->|plan_ids, role_arn| bucket
  backup -->|plan_ids, role_arn| db[database/*]
  apps[compute/*] --> bucket
```

**Take `ready` and not `name`** when something writes into the bucket right after it is made, such as CloudTrail: it waits for the policy.

## The same in every environment

Encryption, no public access, versions and rights. What differs: `force_destroy` only in dev, how long old versions and backups stay, copies
in another Region, and alarms.
