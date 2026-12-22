# Composition test: API Gateway with inputs unknown at plan

Test fixture for `modules/aws/integration/api-gateway`, not a module to consume. The root
configuration creates a KMS key, two Lambda functions, an ELB listener, an IAM role, an ACM
certificate, a VPC, two subnets and a security group, and passes their computed attributes to the
API module in the same apply. Under the mock provider these attributes stay unknown during plan,
which is what a real first apply sees.

The test checks that:

- the API plans with unknown Lambda invoke ARNs, listener ARN, role ARN, certificate ARN, KMS key
  ARN, VPC ID, subnet IDs and target security group ID (no `for_each` depends on an unknown value);
- the same configuration applies once the values are known, with every deferred check passing.

The negative cases (a subnet outside the VPC, a function or role in another account) are not here:
`terraform test` only expects failures from objects of the root configuration, and those checks
sit inside the API module. The module's unit tests cover the same preconditions with known values.

Run it from this directory with `terraform init` and `terraform test`. It needs no AWS credentials.
