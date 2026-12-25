# AWS Lambda MicroVM Module

Everything that your app needs to start small, separate computers on demand, for example to run code of a customer or of an AI. Each user or job gets an own one, which starts in moments from a prepared image and keeps its state for up to 8 hours.

With only the required inputs you get the image, built from your Dockerfile, a role to build it, a role without rights for the MicroVMs, and a policy with which your app may start and stop MicroVMs of this image only.

### Architecture & Managed Resources

```mermaid
flowchart LR
  code[storage/s3/standard] -->|code| image["aws_lambdamicrovms_image.this"]
  build[module.build_role] --> image
  image -->|run_parameters, runner_policy_json| app[Your app]
  app -->|RunMicrovm| vm1[MicroVM of user A]
  app -->|RunMicrovm| vm2[MicroVM of user B]
  role[module.execution_role] -.-> vm1
  connector["aws_lambdacore_network_connector.this"] -.-> vm1
  vm1 -.-> logs[module.log_group]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_lambdamicrovms_image.this` | Always | `code`, `base_image`, `environment_variables`, `all_os_capabilities`, `description` |
| `module.build_role` ([`security/iam/role`](../../security/iam/role/README.md)) | Unless `build_role.arn` is set | `build_role`, `code`, `ecr_repository_arns` |
| `module.execution_role` | Unless `execution_role.arn` is set | `execution_role`, `logs.create` |
| `aws_lambdacore_network_connector.this`, `module.connector_role` | Off | `network` |
| `module.log_group` ([`observability/cloudwatch/log-group`](../../observability/cloudwatch/log-group/README.md)) | Off | `logs` |
| `terraform_data.region` | Always | Keeps the Region in the names of the roles |

#### Which one to use

| | Lambda function | Lambda MicroVM | EC2 |
| --- | --- | --- | --- |
| Good for | Short work after an event or request | Code that you do not trust, one user or job each, with a state | Software that always runs |
| Shared by users | Yes, one after the other | **No: one MicroVM for each** | As you build it |
| Runs for | Up to 30 minutes | Up to 8 hours, and sleeps when idle | Without a limit |
| Who starts it | An event | **Your app, with an API call** | Terraform |
| Price | For each call | While it runs, less while it sleeps | Each second that it is on |
| Module | `compute/lambda` | This one | `compute/ec2` |

#### How your app uses it

**Terraform prepares the image, and your app starts the MicroVMs.** The app calls `RunMicrovm` for each user or job. Settings such as the longest time and when to sleep belong to that call, not to Terraform.

1. Give the role of your app `runner_policy_json`.
2. Give your app `run_parameters` as an environment variable. It has the image, the role, the network and the logs.
3. Start, use and stop:

```python
import json, os
import boto3, requests

client = boto3.client("lambda-microvms")

vm = client.run_microvm(
    **json.loads(os.environ["MICROVM_RUN_PARAMETERS"]),
    maximumDurationInSeconds=3600,
    idlePolicy={"autoResumeEnabled": True, "maxIdleDurationSeconds": 900, "suspendedDurationSeconds": 1800},
    runHookPayload="session-4711",
)

token = client.create_microvm_auth_token(
    microvmIdentifier=vm["microvmId"], expirationInMinutes=15, allowedPorts=[{"port": 8080}]
)["authToken"]["X-aws-proxy-auth"]

requests.get(f"https://{vm['endpoint']}/health", headers={"X-aws-proxy-auth": token})

client.terminate_microvm(microvmIdentifier=vm["microvmId"])
```

| Setting of the call | Meaning |
| --- | --- |
| `maximumDurationInSeconds` | Ends the MicroVM for sure, at most 28800 (8 hours). **Always set it**, or a forgotten one goes on costing money |
| `idlePolicy` | Sleep after so many seconds without a request (at least 60), and end after so many seconds asleep |
| `runHookPayload` | Values for this one user, up to 4096 characters. Not for secrets: pass the name of a secret |
| `imageVersion` | Pins a version. Without it the newest one runs |

- The MicroVM is `PENDING` at first. Wait with `GetMicrovm` until it is `RUNNING` before the first request.
- An account can start only 5 MicroVMs in a second by default. Try again after a short wait.
- To list all MicroVMs the app also needs `lambda:ListMicrovms` on `*`, which AWS cannot limit to one image. It is not in the policy.

#### The image

Put a `Dockerfile` and your app in a `.zip`. Lambda runs it, starts your app and takes a picture of the running memory. Each MicroVM starts from that picture.

- **Do not make random values, IDs or keys during the build.** All MicroVMs would share them. Make them when the MicroVM starts.
- Programs must be for ARM processors.
- A new `code.key` builds a new version, and running MicroVMs keep the old one. A new file under the same key is not noticed.
- **Build again every month or two.** AWS retires a base image version about 90 days after a newer one comes, and your image then does not start any more. Change `code.key` or `description` to build again.
- AWS keeps 50 versions of an image. Delete old ones with `aws lambda-microvms delete-microvm-image-version`.

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | `providers = { aws = aws.<alias> }` |
| Use it from another account | Not with an image policy: AWS has none. Let the other app assume a role of this account that has `runner_policy_json` |
| Create it in another Region | `providers = { aws = aws.<alias> }`, one call for each Region |
| Copy it to other Regions | Not supported by AWS. Build the image in each Region |

AWS offers MicroVMs in 21 Regions, by its announcements up to November 2026: N. Virginia, Ohio, N. California, Oregon, Canada Central, São Paulo, Ireland, London, Paris, Frankfurt, Stockholm, Spain, Mumbai, Singapore, Sydney, Tokyo, Osaka, Seoul, Hong Kong, Malaysia and Thailand.

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-25.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| **Your KMS key for the image** | `aws lambda-microvms update-microvm-image --kms-key-identifier`. It builds a version that Terraform does not know, and the next change goes back to the key of AWS | Leave it, or wait for the provider |
| Size: 0.5 to 8 GB of memory | The same command with `--resources` | The provider always takes 2 GB and 1 vCPU, which can grow to 4 times that |
| Hooks `/ready`, `/validate`, `/run`, `/suspend`, `/resume`, `/terminate` | The same command with `--hooks` | Without `/ready` make sure that the app is up quickly |
| x86 processors | The same command with `--cpu-configurations`. The docs of the provider name `x86_64`, but it takes only `ARM_64` | Build for ARM |
| Own log group or no logs for the build | The same command with `--logging` | Use `logs` |
| Fixed public addresses for outgoing traffic, tags of the connector | `aws lambda-core update-network-connector` | Use a NAT gateway |

Left out on purpose: **`aws_lambdamicrovms_microvm`**. A MicroVM ends after 8 hours at the latest, and the next `terraform apply` would start a new one. It belongs to a user or a job, so the app starts it.

### Security & Compliance Guardrails

- The build role reads only your `.zip`, its key and the ECR repositories that you name. `ecr:GetAuthorizationToken` needs `*`, because AWS has no resource for it.
- `runner_policy_json` is only for this image. It passes only the execution role, and only to Lambda, and has no right to open a shell.
- Every MicroVM has a public address, but a request needs a token that your app makes. Give a token only the port that the user needs, and a short life.
- **The code in a MicroVM has the rights of the execution role.** Give it as little as you can when you run code of others.
- `INTERNET_EGRESS` lets the code reach the whole internet. With `network` your security group decides.

#### Key policy

| Who | Rights | When |
| --- | --- | --- |
| `logs.<region>.amazonaws.com` | `kms:Encrypt`, `kms:Decrypt`, `kms:ReEncryptFrom`, `kms:ReEncryptTo`, `kms:GenerateDataKey`, `kms:GenerateDataKeyWithoutPlaintext`, `kms:DescribeKey` | With `logs.create` |

The build role gets `kms:Decrypt` on `code.kms_key_arn` in its own policy. The key policy must let IAM policies of the account count, as `security/kms` does.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. |
| Backup and recovery | Nothing to back up: the image is built from your `.zip`. A MicroVM loses its data when it ends, so save results in S3 or a database. |
| KMS encryption | The image is encrypted with a key of AWS, because the provider cannot set yours. The logs use your key by default. |
| Encryption in transit | Only HTTPS from outside. |
| Logs | Off. With `logs.create` one log group for builds and MicroVMs, with 3 days and your key. |
| Alarms and alerts | None: AWS publishes no metrics and documents no events for MicroVMs. The CloudWatch agent in the image can [send your own](https://aws.amazon.com/blogs/compute/collecting-cpu-and-memory-metrics-for-aws-lambda-microvms/). |
| IAM | Up to three small roles. `build_role`, `execution_role`, `network.operator_policy_arns` and `permissions_boundary_arn` change them. |
| Public access | Address on the internet, never without a token. Use the VPC endpoint `lambda-microvm` to reach it privately. |
| High availability | One MicroVM is one machine in one zone. Start a new one when it fails. The connector needs two zones. |
| Secrets | None. |
| Cost | The stored image, and each MicroVM while it runs or sleeps: [prices](https://aws.amazon.com/lambda/pricing/). |

#### If something fails

| Problem | Reason |
| --- | --- |
| The build fails without details | Set `logs.create = true` and look at `/aws/lambda-microvms/<name>` |
| `AccessDenied` at `RunMicrovm` | The app lacks `runner_policy_json`, or a policy of yours blocks `iam:PassRole` |
| No connection to a database | Its security group must let in the one of `network`, and the app must pass `run_parameters` |

#### Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `application`, `environment`, `name` | A new image. Running MicroVMs are not moved |
| `code`, `base_image`, `environment_variables`, `all_os_capabilities`, `description` | A new version of the same image |
| `network` | A new version of the connector. Stop the MicroVMs that use it first |
| `network.for_build` from `true` to `false` | The build may stay in the VPC until AWS gets another value: change the image with the AWS CLI |

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

#### Sandbox test

It has not run in AWS yet. It needs a `.zip` with a Dockerfile in a bucket of the sandbox account:

```bash
terraform test -test-directory=tests/sandbox -var 'sandbox_code_bucket=<bucket>' -var 'sandbox_code_key=<key>'
```

It runs in `us-east-1` and starts no MicroVM. Nothing stays behind.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "runner" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda-microvm?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "runner"
  code        = { bucket = "shop-dev-releases", key = "runner/1.0.0.zip" }
}
```

### Complete Production Example

An image with a private base image, a way into the VPC, logs, more rights for the build and the MicroVMs, and the role and setting of the app that starts them. The `.zip` must be in the bucket before the image is made.

These cannot be combined: `arn` and the other fields of `build_role` or `execution_role`; `network.connector` and the fields that make a new one.

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "runner"

  service_principals = {
    logs = {
      service            = "logs.eu-west-1.amazonaws.com"
      actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      encryption_context = { "aws:logs:arn" = "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/lambda-microvms/shop-prod-runner" }
    }
  }
}

module "releases" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "releases"
  kms_key_arn = module.kms.arn
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "runner"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24" }
    }
  }
}

module "runner_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "runner"
  vpc_id      = module.vpc.id
  egress      = { database = { cidr_ipv4 = "10.0.10.0/23", from_port = 5432, to_port = 5432, description = "PostgreSQL" } }
}

module "runner" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda-microvm?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "runner"
  tags        = { Team = "platform" }
  description = "Runs the code of our customers"
  kms_key_arn = module.kms.arn

  code                  = { bucket = module.releases.ready.name, key = "runner/1.0.0.zip", kms_key_arn = module.kms.arn }
  base_image            = { name = "al2023-1", version = "3" }
  environment_variables = { LOG_LEVEL = "info" }
  all_os_capabilities   = true
  ecr_repository_arns   = ["arn:aws:ecr:eu-west-1:111122223333:repository/shop/runner-base"]

  build_role = { managed_policy_arns = ["arn:aws:iam::aws:policy/AWSCodeArtifactReadOnlyAccess"] }

  execution_role = {
    inline_policies = {
      read-jobs = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect   = "Allow"
          Action   = ["dynamodb:GetItem"]
          Resource = "arn:aws:dynamodb:eu-west-1:111122223333:table/jobs"
        }]
      })
    }
  }

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"

  network = {
    subnet_ids         = module.vpc.subnet_ids["private"]
    security_group_ids = [module.runner_security_group.id]
  }

  logs = { create = true, retention_in_days = 30 }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "runner-app"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { run-microvms = { json = module.runner.runner_policy_json } }
}

output "app_settings" {
  value       = { MICROVM_RUN_PARAMETERS = module.runner.run_parameters }
  description = "Environment variable for the app that starts the MicroVMs."
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of the name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of the name, at most 64 characters together. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `encryption` | `customer_key` or `aws_key`, for the logs. | `string` | `"customer_key"` | No |
| `kms_key_arn` | Your key for the logs. | `string` | `null` | With `logs.create` and `customer_key` |
| `code` | `{ bucket, key, kms_key_arn }`. | `object({...})` | `**Required**` | Yes |
| `description` | Text about this version. | `string` | `null` | No |
| `base_image` | `{ name = "al2023-1", version }`. Null is the newest version. | `object({...})` | `{}` | No |
| `environment_variables` | Settings for all MicroVMs, at most 100. No secrets. | `map(string)` | `{}` | No |
| `all_os_capabilities` | All Linux capabilities inside the MicroVM. | `bool` | `false` | No |
| `ecr_repository_arns` | Private base images of the Dockerfile. | `list(string)` | `[]` | No |
| `build_role` | `{ managed_policy_arns = [], inline_policies = {} }` or `{ arn }`. | `object({...})` | `{}` | No |
| `execution_role` | `{ managed_policy_arns = [], inline_policies = {} }` or `{ arn }`. | `object({...})` | `{}` | No |
| `permissions_boundary_arn` | Boundary of the roles. | `string` | `null` | No |
| `network` | `{ subnet_ids, security_group_ids, ipv6 = false, operator_policy_arns = [], for_build = false }` or `{ connector = { arn }, for_build = false }`. | `object({...})` | `null` | No |
| `logs` | `{ create = false, retention_in_days = 3 }`. | `object({...})` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `id` | Name of the image. | No |
| `arn` | ARN of the image. | No |
| `image_version` | Newest version that works, for an app that pins it. | No |
| `run_parameters` | JSON for `RunMicrovm`, for an environment variable of `compute/lambda` or `compute/ecs`. | No |
| `runner_policy_json` | Policy for `inline_policies` of `security/iam/role`, for the app that starts MicroVMs. | No |
| `execution_role_arn` | Role of the MicroVMs, for policies of buckets and keys. | No |
| `connector_arn` | Network connector, for `network.connector` of another call. | No |
| `log_group_name` | Log group, for subscriptions. Null without logs. | No |
