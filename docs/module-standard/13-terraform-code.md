# 13. Terraform code

How to write variables, outputs and meta-arguments. Some rules live elsewhere: which inputs exist in file
02, which outputs in file 04, `for_each` in file 05, file layout and validation rules in file 08.

## 13.0 No comments

- Write no comments in `.tf` and `.tftest.hcl` files. That covers resources, variables, locals, outputs,
  examples and tests, and the code blocks in a README.
- Say it with the code instead: a clear name, the `description` of a variable or output, the
  `error_message` of a check, and the name of a test `run`.
- What a caller or maintainer must still know goes in the module README.
- The one exception is a scanner directive such as `#trivy:ignore:<rule>`, because the tool reads it (file
  07). Its reason goes in the README.

## 13.1 Variables

```hcl
variable "tags" {
  description = "Additional tags. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws:, which AWS reserves."
  }
}
```

| Field | Rule |
| --- | --- |
| `description` | Always. Say what the value is, what the default does, and whether a change replaces the resource. |
| `type` | Always, as exact as possible. Never `any`. |
| `default` | Only on an optional input. A required input has none. |
| `nullable = false` | Always, unless `null` means something, such as "use the service default". |
| `validation` | Wherever a wrong value is possible (file 08 section 8.9). Skip it only when `type` already rules out every wrong value, as with `bool`. |
| `sensitive = true` | On secret values. It hides them in the CLI only; they are still in state. |
| `ephemeral = true` | On secrets passed to a `_wo` argument (file 08 section 8.3). |

Terraform builds `error_message` even when the check passes. If the variable can be null, guard it there
too, for example `${coalesce(var.custom_key_store_id, "null")}`. Without the guard, every caller that
leaves the input unset gets an error.

## 13.2 Outputs

```hcl
output "arn" {
  description = "ARN of the key. Pass this to the kms_key_arn input of other modules."
  value       = aws_kms_key.this.arn
  depends_on  = [aws_kms_key_policy.this]
}
```

| Field | Rule |
| --- | --- |
| `description` | Always. Say what the value is and when it can be null. |
| `value` | Always. One attribute or a map, never a whole resource. |
| `depends_on` | Optional. Only when the value is known before the resource is ready to use, as above: the key exists before its policy does. |
| `sensitive = true` | On secret values. |
| `ephemeral = true` | On a secret that must not reach state. |
| `precondition` | Rarely. Prefer a check on the input or the resource. |

Terraform 1.15 and later also have these. The latest version is the minimum for new modules (file 06), so
they are available:

| Field | Rule |
| --- | --- |
| Output `type` | Set it on new modules. |
| Variable `const` | Only for a value needed during `terraform init`, such as a module version. |
| `deprecated` | Not used: an old input or output is removed, not kept (file 05). |

## 13.3 Where a check goes

Use the first one that can do the job. The earlier the check, the clearer the error.

| Check | Use it for |
| --- | --- |
| Variable `validation` | Anything the inputs alone can decide, including two inputs together |
| `precondition` on the resource | A rule that needs a data source or a computed value, such as the account, Region or partition |
| `postcondition` on a data source | Something the caller owns and passes in, such as an enabled KMS key |

A failed postcondition on a resource reports the problem after AWS has already changed it, so do not use
one for something you can check earlier.

## 13.4 Meta-arguments

| Code | Rule |
| --- | --- |
| `depends_on` | Only when Terraform cannot see the dependency, for example an IAM policy that must exist before the service uses the role. Say why in the README. Avoid it on a `module` block: it can delay every data source in that module until apply. |
| `providers` | Not needed for one default provider. Pass it to create a module's resources in another Region or account: `providers = { aws = aws.us_east_1 }`. |
| `ignore_changes` | Only for an attribute that something outside Terraform changes by design, such as `desired_size` under autoscaling. Name the attribute, and say in the README what changes it. Never `all`, and never for encryption, access, network exposure or tags. |
| `create_before_destroy` | When a replacement would cause an outage and two copies can exist at once, so the name must not be fixed. |
| `replace_triggered_by` | Only when AWS needs a replacement that the provider does not plan by itself. |
| `prevent_destroy` | Never in a module: a caller cannot turn it off. Use deletion protection (file 03 section 3.8). |

**An input that is not set can become 0 or `false`.** The provider sends some arguments always, so `null` does not mean "the default of AWS". Example: a missing waiting time of `aws_appautoscaling_policy` was sent
as 0 seconds. Read the expand function in the source of the provider. When it sends the value anyway, give the input the default of AWS, and test it.

**A `check` block with a value that is known only after the apply** prints a warning at every first plan, and `terraform test` counts it as a failure. Use a `precondition` or `postcondition` then.

**A check that compares AWS with the code needs a way out.** AWS may write a value in another form. Give the caller an input that names what is not compared, and put the line to copy into the error message.
Example: `uncompared_settings` in `ai/agentcore/agent`.

**Empty lists.** Some arguments of the provider refuse an empty list. Two optional lists in one block fail as soon as only one is set, so send `null` for an empty
one: `skipped_ip_range_list = length(var.trusted) == 0 ? null : var.trusted`. Test each of the two alone.

**Exception for databases, caches and tables.** A changed input must never replace them, because the data would be gone:

- `ignore_changes` on each argument that would force a replacement, also the name and the key, together with a `postcondition` that stops the
  plan when the input differs from what is running. Without the `postcondition` the input would be ignored without a word, so it is not allowed.
- `create_before_destroy` with a fixed name, so that a replacement that cannot be stopped at plan fails with "already exists" and the old one stays.
- A name never comes straight from a data source, also not the Region in the name of a role. With `depends_on` on the module, the data source is
  read later, the name is unknown at plan, and AWS makes the role and everything that uses it again. Keep the Region in a `terraform_data`
  resource with `ignore_changes = [input]`, and use its `output`. `database/dax` shows it.
- Never look up the module's own resource with a data source. With `depends_on` on the module or a name of the same run, every plan would fail.
