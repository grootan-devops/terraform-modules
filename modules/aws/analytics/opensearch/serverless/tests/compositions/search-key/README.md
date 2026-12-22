# Composition test: search-key

Plan-only check that `security/kms` and `network/vpc` can feed `analytics/opensearch/serverless`
in one stack, with a `security/iam/role` writer that takes the module's `data_plane_policy_json`.
The key ARN, the `aoss-data` interface endpoint ID and the writer role ARN are unknown at plan, so
the module's plan-time checks on them (key ARN pattern, VPC endpoint ID pattern, role ARN pattern,
the inline key check) must defer instead of failing, and the data access policy's `for_each` must
stay known.

Run it from this directory in a scratch copy, never in the working tree:

```sh
terraform init -backend=false
terraform test
```

The test uses a mock provider and makes no AWS calls.
