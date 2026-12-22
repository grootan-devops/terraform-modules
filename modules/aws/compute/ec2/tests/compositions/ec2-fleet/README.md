# Composition test: ec2-fleet

A test root, not a module for callers. It wires `security/kms`, `network/vpc` and `compute/ec2` the
way a stack does: the key is created first with statements KP1 and KP2 for the Auto Scaling
service-linked role (`key_user_arns` and `grant_user_arns`), and its `arn` is passed to the EC2
module as `kms_key_arn`. The VPC's `id` and `subnet_ids["private"]` feed `network`. A literal target
group ARN stands in for `network/alb`, which is not built yet.

`tests/ec2_fleet.tftest.hcl` is plan-only with a mock provider (no AWS calls, account
`111122223333`). `override_during = plan` makes the mocked computed values known at plan, so the
test needs Terraform 1.11 or later. Real child modules: `security/kms`, `security/iam/role` and
`observability/cloudwatch/alarm`. Overridden: `network/vpc` (mocked subnet IDs are random strings
that cannot pass the EC2 subnet ID checks; the VPC module has its own tests) and `storage/backup`
(Task 1.4, not validated yet).

It checks that:

- the private subnets reach the group and the module security group is created;
- the instance role comes from `security/iam/role`;
- the real alarm module accepts the four alarm keys;
- the backup selection tag equals the rendered name on the volume tag specification;
- `autoscaling_group_name` and `launch_template_id` are available;
- the key policy names the service-linked role and not the instance role, so there is no
  dependency cycle and no same-apply principal risk.

Because the key is created in the same plan, Terraform defers the EC2 module's inline key check
(`data.aws_kms_key`, its postconditions and the `kms_key_arn` output) to apply; a plan-only run
cannot see them (spec R16). The unit test covers the check and the key on every mapping.

The launch template's interface security groups, every EBS mapping's key and the alarm dimensions
are internal to the module and are asserted in its unit test.

Run it in a scratch copy that keeps the repository layout (the module sources are relative
paths), never in the working tree:

```bash
cd <scratch>/modules/aws/compute/ec2/tests/compositions/ec2-fleet
terraform init -backend=false -input=false
terraform test
```
