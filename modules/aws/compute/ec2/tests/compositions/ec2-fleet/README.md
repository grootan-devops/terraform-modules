# Composition test: ec2-fleet

A test root, not a module for callers. It connects `security/kms`, `network/vpc` and `compute/ec2` as a stack does: the key allows the Auto Scaling role of AWS, and the private subnets go to the group.

The test only plans, with a mock provider, so nothing is called in AWS. The outputs of `network/vpc` are fixed values, because mocked subnet IDs are random. The modules `security/kms`, `security/iam/role` and `observability/cloudwatch/alarm` are real.

It checks that the subnets reach the group, that the role comes from `security/iam/role`, that the alarm module takes the alarms, and that the key does not depend on the servers.

Run it in a copy that keeps the layout of the repository, never in the working tree:

```bash
cd <copy>/modules/aws/compute/ec2/tests/compositions/ec2-fleet
terraform init -backend=false -input=false
terraform test
```
