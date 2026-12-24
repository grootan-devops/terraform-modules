# AWS Application Recovery Controller Module

Moves the traffic of an app away from a problem. Three tools of Amazon Application Recovery Controller (ARC) in one module: out of a broken
**zone** (free, by itself), into another **Region** step by step, and with **switches** that work even when a Region is down.

With only the required inputs it creates nothing and costs nothing.

### Architecture & Managed Resources

```mermaid
flowchart LR
  lb[network/alb, network/nlb, compute/ec2, compute/eks/cluster] -->|resource_arn| auto["aws_arczonalshift_zonal_autoshift_configuration.this"]
  alarms[observability/cloudwatch/alarm] -->|outcome_alarm_arns| auto
  alarms -->|alarms, triggers| plan["aws_arcregionswitch_plan.this[key]"]
  role["module.role[key], security/iam/role"] -->|execution_role| plan
  plan -->|steps| apps[ECS, EKS, Auto Scaling, Aurora, RDS, Lambda]
  plan -->|health_check_ids| zone[network/route53/zone]
  cluster["aws_route53recoverycontrolconfig_cluster.this"] --> panel["control panels and routing controls"]
  panel -->|routing_control_arns| zone
  plan -->|routing_controls| panel
  events["aws_cloudwatch_event_rule.alert[label]"] --> topic[integration/sns]
```

| Resource | Created | Controlled by |
| --- | --- | --- |
| `aws_arczonalshift_zonal_autoshift_configuration.this["<key>"]` | One per entry | `zonal_autoshift` |
| `aws_arczonalshift_autoshift_observer_notification_status.this` | Off | `autoshift_notifications` |
| `aws_arcregionswitch_plan.this["<key>"]` | One per entry. **Paid** | `region_switch_plans` |
| `module.role["<key>"]`, a role of [`security/iam/role`](../../security/iam/role/README.md) | One per plan without `role` | `region_switch_plans` |
| `aws_route53recoverycontrolconfig_cluster.this` | Off. **Paid by the hour** | `routing_control_cluster.create` |
| `aws_route53recoverycontrolconfig_control_panel.this`, `_routing_control.this`, `_safety_rule.this` | One per entry | `control_panels` |
| `aws_cloudwatch_event_rule.alert`, `aws_cloudwatch_event_target.alert` | One per entry | `alerts` |

#### Which one do I need?

| Problem | Use | Who decides | Price |
| --- | --- | --- | --- |
| One Availability Zone is broken | `zonal_autoshift` | AWS | Free |
| A Region is broken, and the app must start in another one | `region_switch_plans` | A person or an alarm | Fixed, per plan and month |
| Traffic must move even when a whole Region and its APIs are down | `routing_control_cluster` and `control_panels` | A person | **High and fixed, per hour** |
| Only DNS must fail over, by a health check | Not this module: `failover` in [`network/route53/zone`](../route53/zone/README.md) | Route 53 | Per health check |

Start with `zonal_autoshift`. Add a plan when the app really runs in two Regions. AWS recommends the `health_check` step of a plan for most apps, and routing controls only
for the most critical ones.

#### Zonal autoshift

1. The app needs enough servers in every zone to live without one of them.
2. Allow zonal shift at the resource: `zonal_shift_enabled` in `network/alb` and `network/nlb`, `ha.zonal_shift` in `compute/eks/cluster`. An Auto Scaling group must
   allow it too.
3. Add an entry with an alarm that shows if your users suffer.

**AWS tests it every week for about 30 minutes**, by moving real traffic out of one zone. If an outcome alarm fires, the test ends as failed. Say when it may run with `allowed_windows`
or `blocked_windows`, in UTC. `enabled = false` keeps the tests and turns only the automatic shift off.

#### Region switch: the steps

Each step has a `name` and exactly one of these. `parallel` holds up to 20 of them that run together.

| Kind | Does |
| --- | --- |
| `approval` | Waits until somebody with `role_arn` says yes |
| `health_check` | Moves DNS to the new Region. See [below](#connect-the-dns-records) |
| `routing_controls` | Turns switches of `control_panels` on or off, by `<panel>/<control>` or ARN |
| `ecs`, `eks`, `auto_scaling` | Makes the new Region as large as the old one. `target_percent` is 100 |
| `aurora_global`, `documentdb_global`, `neptune_global` | Makes the database of the new Region the main one |
| `aurora_instance_scaling`, `aurora_serverless_scaling` | Makes the database of the new Region as strong as the old one |
| `rds_promote_replica`, `rds_switchover_replica`, `rds_create_replica` | Promotes, switches (Oracle) or makes a read replica. The last one only after a recovery |
| `lambda` | Runs a function of yours |
| `event_sources` | Turns the triggers of a function on or off |
| `plan` | Runs another plan. Two levels at most |

- **Planned or unplanned:** the person who starts a plan says which. Fields with `unplanned` say what changes then, such as `failover_unplanned` or `skip_unplanned`.
  `failover_unplanned = true` can lose the last data that was not copied yet. A trigger always starts a planned run.
- **Workflows:** `activePassive` needs `activate`, one for both Regions or one for each. `activeActive` also needs `deactivate`. `postRecovery` repairs the old Region.
- **Another account:** every resource takes `cross_account_role` and `external_id`.
- **Triggers:** the alarm needs `type = "trigger"`. Put it in another Region than the one that it watches.
- **Test it.** Run the plan on a normal day. A plan that nobody has run is not a plan.

#### Connect the DNS records

AWS makes two health checks for each `health_check` step, one for each Region, and you put them on your records.

1. Apply this module. AWS needs some minutes to make the health checks.
2. Apply again. Now `health_check_ids["<plan>"]["<record name>/<Region>"]` has their IDs.
3. Use them as `health_check_id` of two records in `network/route53/zone`, as in the complete example. Keep the TTL at 60 seconds or less.

**In a new stack the first apply can fail at the records with "Invalid index"**, because the health checks are not there yet. Wait some minutes and apply again.
A change of `zone_id` or `record_name` makes new health checks.

#### Routing controls

- A new control is `Off`, so its health check is unhealthy. **Turn the right ones on before you put the health checks on your records**, or the name has no healthy answer.
- Terraform makes the switches and never changes their state. In an emergency use an address of `cluster_endpoints`, not the console:

```bash
aws route53-recovery-cluster update-routing-control-state \
  --routing-control-arn <ARN> --routing-control-state On \
  --region <Region of the endpoint> --endpoint-url <endpoint>
```

- Keep the ARNs and all five endpoints in a place that you can reach when AWS is down.
- `safety_rules` refuse a change that would turn everything off. With `gating_controls`, one switch protects the others.

#### One for many, or one each?

**One cluster serves all apps**: up to 300 controls in 50 panels. Create it once with `create = true`, and pass its `cluster_arn` as `routing_control_cluster.arn` in every other call. An account can
have two. A Region switch plan belongs to one app; a parent plan can run several.

#### Plans

| Feature | Input | Price |
| --- | --- | --- |
| Zonal shift, zonal autoshift | `zonal_autoshift` | Free |
| Region switch | `region_switch_plans` | Fixed, for each plan and month |
| Routing controls | `routing_control_cluster` | Fixed, for each hour of the cluster. The controls have no price on the AWS page |

The default costs nothing. To go back, remove the entry: the payment stops when the resource is deleted. Prices:
[ARC pricing](https://aws.amazon.com/application-recovery-controller/pricing/).

#### Accounts and Regions

| Need | How |
| --- | --- |
| Create it in another account | One call for each account: `providers = { aws = aws.<alias> }` |
| Use it from another account | A plan and a cluster can be shared with `security/ram`. A plan uses resources of other accounts with `cross_account_role` |
| Create it in another Region | `zonal_autoshift`, `autoshift_notifications` and `alerts` are Regional: one call for each Region. Plans and routing controls are global: only one call |
| Copy it to other Regions | Not needed: AWS keeps a plan in both of its Regions, and a cluster in five |

#### What this module cannot set

Checked with provider 6.75.0 on 2026-12-24.

| Setting | How to set it | Recommendation |
| --- | --- | --- |
| Step with Systems Manager Run Command | Console or API (`SSMSendCommand`) | Use `lambda` |
| State of a routing control | CLI, as above | On purpose: Terraform must not move traffic |
| Start, approve or stop a plan, a zonal shift now | Console or CLI | |

Not covered: the readiness check of ARC. AWS closed it to new customers.

#### What Terraform does not show

- The state of routing controls, and which Region is active.
- Warnings of a plan. Turn on the alert `plan_warning`: AWS checks each plan at least every 30 minutes.

### Security & Compliance Guardrails

- **The role of a plan has only the rights that its steps need**, for the ARNs that you name. `*` is used only for actions where AWS asks for it: reading Auto Scaling groups, targets,
  metrics, tasks and databases, ECS scaling targets, quotas, and making a read replica. Alarms need `alarm:*` in their Region, because AWS reads composite alarms that way.
- `quota_checks = "request"` also lets the plan ask AWS for higher quotas. `warn` only reads.
- A trigger never starts by itself unless you write it.
- EKS needs one more step: add `role_arns` to the access entries of both clusters, with the policy `AmazonArcRegionSwitchScalingPolicy`.
- A report bucket in another account, or with your own key, must allow the role too.

#### Baseline features

| Feature | Behaviour |
| --- | --- |
| Deletion protection | Not offered by AWS. |
| Backup | Not applicable: the plans are in your code. |
| Encryption | Not supported: ARC has no KMS setting. |
| Encryption in transit | All calls use HTTPS. |
| Logging | ARC writes no log of its own. Use `report` for a PDF of each run, and CloudTrail. |
| Alarms | ARC publishes no metric that this module could use. `alerts` cover its events. |
| IAM | One role for each plan, see above. `managed_policy_arns`, `permissions_boundary_arn` or an own `role`. |
| Public access | None. |
| High availability | A plan runs in the Region that you move to. A cluster has endpoints in five Regions. |
| Secrets | None. A `payload` of `lambda` is in the state: put no secret in it. |
| Cost | Free by default. See [Plans](#plans). |

#### Alerts

| Event | You get a message when |
| --- | --- |
| `autoshift` | AWS starts or ends an autoshift |
| `practice_run`, `practice_run_failed` | A weekly test starts or ends, or only when it fails or is interrupted |
| `manual_shift` | Somebody moves traffic out of a zone by hand |
| `plan_execution` | A plan or one of its steps starts, ends or fails |
| `plan_warning` | A plan would not work, for example because a right is missing |

The topic must not be FIFO. Its policy and its key must allow `events.amazonaws.com`, as in the complete example. Zone events cover the whole Region: AWS does not document how they name a
resource. `autoshift_notifications = true` also sends an event when none of your resources moves.

## Requirements & Providers

| Name | Version |
| --- | --- |
| terraform | `>= 1.17.0` |
| aws (`hashicorp/aws`) | `>= 6.75.0` |

Checked on 2026-12-24: no resource or argument used here is deprecated in provider 6.75.0. AWS writes that Region switch, routing controls, zonal shift and zonal autoshift do not change; only the readiness check is
in maintenance. The sandbox test has not run in AWS yet.

## Usage Examples

### Minimal Working Example

```hcl
provider "aws" {
  region = "eu-west-1"
}

module "recovery" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/arc?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "recovery"

  zonal_autoshift = {
    web = {
      resource_arn       = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/0123456789abcdef"
      outcome_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:shop-dev-web-errors"]
    }
  }
}
```

### Complete Production Example

A shop in Ireland and Virginia: autoshift for its load balancer, a plan with approval, database, containers, a test and DNS, and routing controls for payments. The ARNs of the app are placeholders.
**This example costs money by the hour, because it creates a cluster.**

These cannot be combined: `routing_control_cluster.create` and `.arn`; `allowed_windows` and `blocked_windows`; two kinds in one step; `parallel` inside `parallel`; `asserted_controls` and
`gating_controls` in one rule.

```hcl
provider "aws" {
  region = "eu-west-1"
}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "recovery"

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-recovery-alerts" }
    }
  }

}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "recovery-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "on_call_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "on-call"

  trusted_principals = {
    on_call = { account_ids = ["111122223333"], require_mfa = true }
  }

  inline_policies = {
    approve-recovery = {
      statements = {
        Approve = {
          actions   = ["arc-region-switch:ApprovePlanExecutionStep"]
          resources = ["arn:aws:arc-region-switch::111122223333:plan/shop-prod-recovery-shop:*"]
        }
      }
    }
  }
}

module "zone" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application = "shop"
  environment = "prod"
  name        = "public"
  domain_name = "example.com"
  type        = "public"
}

module "recovery" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/arc?ref=<version>"

  application             = "shop"
  environment             = "prod"
  name                    = "recovery"
  tags                    = { Team = "platform" }
  autoshift_notifications = true

  zonal_autoshift = {
    web = {
      resource_arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-prod-web/0123456789abcdef"
      outcome_alarm_arns  = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:shop-prod-web-errors"]
      blocking_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:shop-prod-release-running"]
      allowed_windows     = ["Tue:09:00-Tue:15:00", "Thu:09:00-Thu:15:00"]
      blocked_dates       = ["2027-11-26"]
    }
  }

  region_switch_plans = {
    shop = {
      description           = "Moves the shop between Ireland and Virginia"
      regions               = ["eu-west-1", "us-east-1"]
      primary_region        = "eu-west-1"
      recovery_time_minutes = 30
      quota_checks          = "warn"

      alarms = {
        ireland = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:shop-prod-web-errors" }
        outage  = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-prod-website-down", type = "trigger" }
      }

      triggers = {
        outage = {
          description           = "The website does not answer, seen from Virginia"
          action                = "activate"
          target_region         = "us-east-1"
          conditions            = { outage = "red" }
          minimum_delay_minutes = 120
        }
      }

      report = { bucket_name = "shop-prod-recovery-reports", prefix = "region-switch" }

      workflows = {
        failover = {
          description = "The same steps for both Regions"
          action      = "activate"
          steps = [
            {
              name            = "ask"
              description     = "A person of the on-call team says yes"
              timeout_minutes = 30
              approval        = { role_arn = module.on_call_role.arn }
            },
            {
              name = "prepare"
              parallel = [
                {
                  name = "database"
                  aurora_global = {
                    global_cluster_id  = "shop-prod-orders"
                    failover_unplanned = true
                    cluster_arns = {
                      "eu-west-1" = "arn:aws:rds:eu-west-1:111122223333:cluster:shop-prod-orders"
                      "us-east-1" = "arn:aws:rds:us-east-1:111122223333:cluster:shop-prod-orders"
                    }
                  }
                },
                {
                  name = "containers"
                  ecs = {
                    wait_for_healthy_targets = true
                    services = [
                      { cluster_arn = "arn:aws:ecs:eu-west-1:111122223333:cluster/shop-prod", service_arn = "arn:aws:ecs:eu-west-1:111122223333:service/shop-prod/web" },
                      { cluster_arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop-prod", service_arn = "arn:aws:ecs:us-east-1:111122223333:service/shop-prod/web" },
                    ]
                  }
                },
              ]
            },
            {
              name = "smoke-test"
              lambda = {
                skip_unplanned = true
                functions = [
                  { arn = "arn:aws:lambda:eu-west-1:111122223333:function:shop-prod-smoke-test" },
                  { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-smoke-test" },
                ]
              }
            },
            {
              name         = "traffic"
              health_check = { zone_id = module.zone.id, record_name = "shop.example.com", record_sets = { "eu-west-1" = "ireland", "us-east-1" = "virginia" } }
            },
          ]
        }
      }
    }
  }

  routing_control_cluster = { create = true, network_type = "IPV4" }

  control_panels = {
    payments = {
      controls = ["ireland", "virginia", "maintenance"]
      safety_rules = {
        one-region-on = { threshold = 1, asserted_controls = ["ireland", "virginia"] }
        maintenance   = { type = "OR", gating_controls = ["maintenance"], target_controls = ["ireland", "virginia"] }
      }
    }
  }

  alerts = {
    zones = { sns_topic_arn = module.alerts.arn, events = ["autoshift", "practice_run_failed", "manual_shift"] }
    plans = { sns_topic_arn = module.alerts.arn, events = ["plan_execution", "plan_warning"] }
  }
}

module "records" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = "shop"
  environment   = "prod"
  name          = "shop"
  domain_name   = "example.com"
  type          = "public"
  existing_zone = { id = module.zone.id }

  health_checks = {
    payments_ireland  = { routing_control = { arn = module.recovery.routing_control_arns["payments/ireland"] } }
    payments_virginia = { routing_control = { arn = module.recovery.routing_control_arns["payments/virginia"] } }
  }

  records = {
    shop_ireland = {
      description     = "Shop in Ireland, moved by the Region switch plan"
      name            = "shop"
      type            = "A"
      ttl             = 60
      values          = ["203.0.113.10"]
      set_identifier  = "ireland"
      routing         = { failover = "PRIMARY" }
      health_check_id = module.recovery.health_check_ids["shop"]["shop.example.com/eu-west-1"]
    }
    shop_virginia = {
      description     = "Shop in Virginia, moved by the Region switch plan"
      name            = "shop"
      type            = "A"
      ttl             = 60
      values          = ["203.0.113.20"]
      set_identifier  = "virginia"
      routing         = { failover = "SECONDARY" }
      health_check_id = module.recovery.health_check_ids["shop"]["shop.example.com/us-east-1"]
    }
    payments_ireland = {
      description  = "Payments in Ireland, on while the routing control is On"
      name         = "payments"
      type         = "A"
      ttl          = 60
      values       = ["203.0.113.30"]
      routing      = { failover = "PRIMARY" }
      health_check = "payments_ireland"
    }
    payments_virginia = {
      description  = "Payments in Virginia, on while the routing control is On"
      name         = "payments"
      type         = "A"
      ttl          = 60
      values       = ["203.0.113.40"]
      routing      = { failover = "SECONDARY" }
      health_check = "payments_virginia"
    }
  }
}
```

## Inputs Specification

| Name | Description | Type | Default | Required |
| --- | --- | --- | --- | --- |
| `application` | First part of every name. | `string` | `**Required**` | Yes |
| `environment` | `dev`, `staging` or `prod`. Changes no default. | `string` | `**Required**` | Yes |
| `name` | Last part of every name. | `string` | `**Required**` | Yes |
| `tags` | Extra tags, at most 46. | `map(string)` | `{}` | No |
| `zonal_autoshift` | Key to `{ resource_arn, outcome_alarm_arns, blocking_alarm_arns = [], allowed_windows = [], blocked_windows = [], blocked_dates = [], enabled = true }`. | `map(object({...}))` | `{}` | No |
| `autoshift_notifications` | Events for every autoshift in the Region. One setting for the account and Region. | `bool` | `null` | No |
| `region_switch_plans` | Key to `{ regions, primary_region, recovery_approach = "activePassive", workflows, alarms, triggers, report, quota_checks = "off", recovery_time_minutes, role, plan_name, description }`. Paid. | `map(object({...}))` | `{}` | No |
| `managed_policy_arns` | More policies for each role of the module. | `list(string)` | `[]` | No |
| `permissions_boundary_arn` | Boundary for each role of the module. | `string` | `null` | No |
| `routing_control_cluster` | `{ create = false, arn, network_type = "IPV4" }`. `create` is paid by the hour. | `object({...})` | `{}` | No |
| `control_panels` | Key to `{ controls, safety_rules = { <name> = { type = "ATLEAST", threshold, inverted = false, wait_period_ms = 5000, asserted_controls, gating_controls, target_controls } } }`. | `map(object({...}))` | `{}` | No |
| `alerts` | Label to `{ sns_topic_arn, events = ["autoshift", "practice_run_failed"], enabled = true }`. | `map(object({...}))` | `{}` | No |

## Outputs Specification

| Name | Description | Sensitive |
| --- | --- | --- |
| `region_switch_plan_arns` | Key to ARN. For `plan` steps and `security/ram`. | No |
| `role_arns` | Key to the role of the plan. For EKS access entries, keys and other accounts. | No |
| `health_check_ids` | Plan to `<record name>/<Region>` to ID. For `health_check_id` in `network/route53/zone`. | No |
| `cluster_arn` | For `routing_control_cluster.arn` of other calls. | No |
| `cluster_endpoints` | Region to endpoint. For your runbook. | No |
| `routing_control_arns` | `<panel>/<control>` to ARN. For `routing_control` in `network/route53/zone`. | No |
| `alert_rule_arns` | Label to the ARN of its rule. For the policy of the SNS topic. | No |

## Lifecycle and Recreation

| Change | Effect |
| --- | --- |
| `regions`, `recovery_approach`, or the name of a plan | A new plan with new health checks. Put the new IDs on your records |
| Steps, alarms, triggers | In place |
| `resource_arn` of an autoshift | A new configuration |
| Name of a control, panel or cluster | Changes the switch. Check the state afterwards |
| Controls or type of a safety rule | A new rule: a moment without it |
| Deleting a plan | Deletes its health checks. **Take them off your records first** |

### What can fail

| You see | Cause | Do |
| --- | --- | --- |
| `Invalid index` at `health_check_ids` | The health checks are not ready | Wait some minutes, apply again |
| AWS refuses an autoshift entry | The resource does not allow zonal shift | Turn it on at the load balancer or cluster |
| Plan warning about rights | An EKS access entry, a bucket or key policy, or a role in another account | See [guardrails](#security--compliance-guardrails) |
| A cluster cannot be deleted | It still has panels | Remove `control_panels` first |
| No service-linked role | The first autoshift in an account | Allow `iam:CreateServiceLinkedRole` for `practice-run.arc-zonal-shift.amazonaws.com` |

AWS quotas: 10 plans for each account and 100 steps for each plan, 2 clusters, 50 panels for each cluster, 100 controls and 20 rules for each panel. The module checks only those of one plan and one panel.

### Sandbox test

`tests/sandbox` makes a plan with an approval and a DNS step, then looks for its health checks. How to run it:
[module standard, file 07](../../../../docs/module-standard/07-verification-and-rollout.md#run-the-sandbox-test).

- Pass `-var 'sandbox_regions=["eu-west-1", "us-east-1"]'` and `-var sandbox_zone_id=<ID of a zone in the account>`.
- **The plan is billed.** The test makes no cluster, because that costs money by the hour. Try routing controls and autoshift by hand.

## AWS References

- What fits: https://docs.aws.amazon.com/r53recovery/latest/dg/compare-capabilities.html
- Zonal autoshift: https://docs.aws.amazon.com/r53recovery/latest/dg/arc-zonal-autoshift.how-it-works.html
- Region switch: https://docs.aws.amazon.com/r53recovery/latest/dg/region-switch-plans.html
- DNS step: https://docs.aws.amazon.com/r53recovery/latest/dg/route53-health-check-block.html
- Rights for each step: https://docs.aws.amazon.com/r53recovery/latest/dg/security_iam_region_switch_execution_blocks.html
- Routing controls: https://docs.aws.amazon.com/r53recovery/latest/dg/routing-control.html
- Readiness check, closed: https://docs.aws.amazon.com/r53recovery/latest/dg/arc-readiness-availability-change.html
