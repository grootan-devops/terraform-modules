# AWS SageMaker AI Module

Creates an Amazon SageMaker AI domain and a real-time inference endpoint, both inside the caller's
VPC. The domain runs in `VpcOnly` mode and the endpoint model runs with network isolation on by
default. Both encrypt their storage with the caller's customer managed KMS key. Each part is
optional: `domain.create` and `endpoint.create` switch them on separately.

Spec: [docs/superpowers/specs/aws/ml-sagemaker-ai.md](../../../../docs/superpowers/specs/aws/ml-sagemaker-ai.md).

### Architecture & Managed Resources

| Resource | Switch | Purpose |
| --- | --- | --- |
| `aws_sagemaker_domain` | `domain.create` | Studio domain, VpcOnly, home EFS encrypted, retained on delete |
| `aws_sagemaker_model` | `endpoint.create` | Container image, model artifact, VPC configuration |
| `aws_sagemaker_endpoint_configuration` | `endpoint.create` | One `AllTraffic` variant, KMS for volumes |
| `aws_sagemaker_endpoint` | `endpoint.create` | Real-time endpoint |
| Alarms (`observability/cloudwatch/alarm`) | `alarms.create` | `endpoint_5xx`, `endpoint_model_latency` |

- Owned: the resources above. Referenced: subnets, security groups, the VPC, both IAM roles, the KMS
  key, the SNS topic and the model bucket.
- Primary outputs `id`, `arn` and `name` describe the domain when it exists, otherwise the endpoint.
  `domain_id`, `endpoint_name` and `endpoint_arn` are always available for the specific resource.
- Names: `<application>-<environment>-<name>`, at most 56 characters. The model and configuration
  names add `-model` and `-config`.
- Tags: the four mandatory tags and `tags` on every resource.
- Alarm keys: `endpoint_5xx` (default threshold 0 errors per 5 minutes) and `endpoint_model_latency`
  (default 60000000 microseconds, average over three 5-minute periods). `disabled` and `thresholds`
  take these keys. Alarms need `endpoint.create = true` and `alarms.sns_topic_arn`.
- Region: the stack's provider.
- HA: the endpoint runs `instance_count` instances; set 2 or more and place subnets in at least two
  AZs for AZ failure tolerance. The domain is regional.
- Logging: endpoint container logs go to `/aws/sagemaker/Endpoints/<endpoint name>`, created by
  SageMaker. The module does not own that log group, so the caller sets its retention. This is the
  exemption from section 3.7.
- Backup: none. Models and home storage are regenerable artifacts or user data kept by EFS retention;
  the team owns the model bucket's versioning.

### Security & Compliance Guardrails

- `kms_key_arn` is required and checked inline (enabled, customer managed, `SYMMETRIC_DEFAULT`,
  `ENCRYPT_DECRYPT`, same account). Aliases are rejected.
- `network` is required. The module creates no internet gateway, NAT gateway or public endpoint.
  Security groups must allow only the callers that need the endpoint or the domain.
- `endpoint.enable_network_isolation` defaults to `true`, which stops the container making outbound
  calls. Turn it off only when the container must reach a service, and then route it through the VPC.
- Endpoint container environment is plain configuration. Do not put secrets in
  `endpoint.model.environment`: it is stored in the model and in state. Read secrets from Secrets
  Manager inside the container with its execution role.
- Execution roles are the caller's. Each role needs a trust policy for `sagemaker.amazonaws.com`.
  The endpoint role needs read on the model bucket, `ecr:GetDownloadUrlForLayer` and related pull
  actions, `logs:*` for its log group, and `kms:Decrypt` plus `kms:CreateGrant` on the key.
- Key policy statements for the caller's `security/kms` key: principal `sagemaker.amazonaws.com`
  with `kms:CreateGrant`, `kms:Decrypt`, `kms:DescribeKey`, `kms:Encrypt`, `kms:GenerateDataKey*`,
  `kms:ReEncrypt*`, conditioned on `aws:SourceAccount`. The execution roles need the same actions
  on the key, granted by the key policy or their IAM policy.
- Sources: [SageMaker AI developer guide](https://docs.aws.amazon.com/sagemaker/latest/dg/whatis.html),
  [Connect a domain in VPC-only mode](https://docs.aws.amazon.com/sagemaker/latest/dg/onboard-vpc.html),
  [Network isolation](https://docs.aws.amazon.com/sagemaker/latest/dg/mkt-algo-model-internet-free.html),
  [SageMaker quotas](https://docs.aws.amazon.com/general/latest/gr/sagemaker.html).
- Plan-time checks: ID formats for VPC, subnets and security groups, IAM role ARNs, ECR image and
  S3 `.tar.gz` URI, instance type and count, rendered name length, and that at least one resource is
  created.

#### Known caveats

- **IAM eventual consistency.** An execution role created in the same apply as the domain or model
  can fail with an invalid-principal error. Re-run the apply once the role exists.
- **Quotas.** Instance quotas per type and per account, and the domain count per Region, are not
  checked at plan time. Check them in the Service Quotas console.
- **Endpoint changes.** Changing the model or instance type makes a new endpoint configuration and
  updates the endpoint in place; a change to `name` replaces the endpoint.

## Requirements & Providers

<!-- Generated from versions.tf -->

| Name | Version |
| --- | --- |
| terraform | >= 1.17.0 |
| aws (hashicorp/aws) | >= 6.75.0 |

## Usage Examples

### Minimal Working Example

```hcl
module "sagemaker" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ml/sagemaker-ai?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "ml"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  network = {
    vpc_id             = "vpc-0a1b2c3d4e5f60708"
    subnet_ids         = ["subnet-0a1b2c3d", "subnet-1a2b3c4d"]
    security_group_ids = ["sg-0a1b2c3d"]
  }

  domain = {
    create             = true
    execution_role_arn = "arn:aws:iam::111122223333:role/sagemaker-domain"
  }
}
```

### Complete Production Example

See [examples/complete/main.tf](examples/complete/main.tf).

## Inputs Specification

<!-- Generated from variables.tf -->

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| application | First part of the rendered name. Letters, digits, hyphens. | `string` | **Required** | Yes |
| environment | dev, staging or prod. | `string` | **Required** | Yes |
| name | Second part of the rendered name; the whole name is at most 56 characters. | `string` | **Required** | Yes |
| kms_key_arn | Key ARN for domain storage and endpoint volumes. | `string` | **Required** | Yes |
| network | `vpc_id`, `subnet_ids`, `security_group_ids`. | `object({ vpc_id, subnet_ids, security_group_ids })` | **Required** | Yes |
| domain | Domain switch, auth mode and default execution role. | `object({ create, auth_mode, execution_role_arn })` | `{}` | No |
| endpoint | Endpoint switch, roles, instance settings, network isolation and model. | `object({ create, execution_role_arn, instance_type, instance_count, enable_network_isolation, model })` | `{}` | No |
| alarms | Endpoint alarms switch, SNS topic, disabled keys and thresholds. | `object({ create, sns_topic_arn, disabled, thresholds })` | `{}` | No |
| tags | Caller tags (at most 46). | `map(string)` | `{}` | No |

## Outputs Specification

<!-- Generated from outputs.tf -->

| Name | Description | Sensitive |
| --- | --- | --- |
| id | Primary resource ID: domain, else endpoint. | No |
| arn | Primary resource ARN: domain, else endpoint. | No |
| name | Rendered name. | No |
| domain_id | Domain ID; null when no domain. | No |
| endpoint_name | Endpoint name; null when no endpoint. | No |
| endpoint_arn | Endpoint ARN; null when no endpoint. | No |
| kms_key_arn | Caller's key ARN, read back. | No |
| alarm_arns | Map of alarm key to ARN. | No |
