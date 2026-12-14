## 12. Naming and tagging

This file is the single source for AWS names and tags. Section 3.6 of [03-baseline-features.md](03-baseline-features.md)
points here, and nothing else restates these rules.

### Deterministic naming

Every module renders its base name from the required `application`, `environment` and `name`
inputs (file 02) through one local, with no optional branch:

```hcl
locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
}
```

Sub-resources append a suffix such as `-dlq` or `-public-${each.key}`. Names are never hardcoded and
never carry a project, company or customer label, so the same module is reusable across tenants.

### Length limits and deterministic truncation

AWS sets a different length and character set per resource. Most resources recreate when their name
changes. Plain concatenation is unsafe on the short limits, so a module truncates with a stable hash:

| Resource | Limit | Valid characters | Mitigation |
| --- | :---: | --- | --- |
| `aws_lb`, `aws_lb_target_group` | 1–32 | `^[a-zA-Z0-9-]+$`, no leading or trailing hyphen | Truncate to 27 characters, then `-`, then a 4-character MD5 of the full name |
| `aws_s3_bucket` | 3–63 | lowercase, digits, hyphen, period | Global namespace. Use `bucket_name_override`, or append a deterministic account or region hash |
| `aws_iam_role` | 1–64 | `^[a-zA-Z0-9+=,.@_-]+$` | Truncate the name to 58 characters, then `-`, then a 5-character MD5 of the full name (64 characters in total) |
| `aws_db_instance` | 1–63 | lowercase, digits, hyphen | Truncate to 57 characters plus a 5-character hash |
| `aws_kms_alias` | 1–256 including `alias/` | `^alias/[a-zA-Z0-9/_-]+$`; must not begin with `alias/aws/` | No truncation; validate the rendered alias at plan time. A rename replaces the alias (`name` is ForceNew), not the key, so consumers reference the key ARN |

Truncation keeps a readable prefix and appends a hash, so names that share a prefix cannot collide:

```hcl
locals {
  alb_name_hash      = substr(md5(local.rendered_name), 0, 4)
  alb_truncated_name = length(local.rendered_name) > 32 ? "${substr(local.rendered_name, 0, 27)}-${local.alb_name_hash}" : local.rendered_name
}
```

A module with no truncation rule for a resource must validate the rendered length at plan time, so a
long name fails before apply.

### Mandatory tags

Every module applies these four tags to every resource that accepts `tags`. AWS allows 50 tags per
resource; a module keeps its own tag count at 46 or fewer, leaving headroom for the stack's `default_tags`:

| Tag | Value | Notes |
| --- | --- | --- |
| `Application` | `var.application` | Required input |
| `Environment` | `var.environment` | Validated per file 02 |
| `Name` | `local.rendered_name`, or the sub-resource name | A sub-resource overrides only `Name` |
| `ManagedBy` | `"Terraform"` | Literal, never overridable |

Organization tags such as cost centre or owner are not module inputs. They come from the stack's
provider `default_tags`, and an SCP or tag policy enforces them. Those are the only places they are set.

### Additional tags and merge order

Every module takes `tags = optional(map(string), {})` for caller metadata. Consumer tags merge
first and governance tags last, so a caller can add metadata but cannot overwrite a mandatory tag:

```hcl
locals {
  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)
}
```

- Apply `local.tags` to every resource whose provider schema has a `tags` argument. Do not force tags
  onto a resource that has none.
- Support additional tags on every resource that accepts them, including alarms, KMS keys, queues,
  policies and roles.
- The provider's `default_tags` merge with module tags. If a key collides, the module tag wins.

A sub-resource with a distinct role overrides only `Name`:

```hcl
tags = merge(local.tags, { Name = "${local.rendered_name}-public-${each.key}" })
```

[Documentation index](../../README.md#documentation)
