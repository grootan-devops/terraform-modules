# 4. Outputs

Every module exports `id` and `arn`. Add another output only when another module takes that value as an
input.

| Output | When |
| --- | --- |
| `id` | Always |
| `arn` | Always |
| Anything else | Only when another module needs it as an input |

Examples of outputs that pass this test:

| Output | Passed to |
| --- | --- |
| `subnet_ids`, `id` from `network/vpc` | Databases, load balancers, compute |
| `role_arn` from a module that creates a role | The key policy or resource policy that must allow the role |
| `consumer_policy_json` from `integration/sqs` | `security/iam/role` |
| `endpoint` from a database | The environment variables of a Lambda function or container |
| `alarm_arns` | A composite alarm. Every module with `alarms` has it, and the gate checks this |

- Do not output a value the caller already has: an input such as `kms_key_arn`, or a name built from
  `application`, `environment` and `name`.
- If the module manages several main resources, `id` and `arn` become the maps `ids` and `arns`, with
  the same keys as the input map.
- If AWS gives the resource no ARN or no ID, leave that output out and say so in the README.
- In the README's outputs table, name the module or input that uses each output other than `id` and `arn`.
- Fields to set on each output: file 13 section 13.2.
- Adding an output later is safe. Removing one breaks callers, so when in doubt leave it out.
