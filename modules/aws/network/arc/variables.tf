variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes the control panels, plans and roles again."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits, _ and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "<application>-<environment>-<name> must be at most 200 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 and the module adds 4). Got ${length(var.tags)}."
  }

  validation {
    condition     = length([for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)]) == 0
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)])}."
  }
}

variable "region_switch_plans" {
  description = "Region switch: moves an app from one Region to another, step by step, by a label. Each plan has a fixed monthly price. regions has two Regions. recovery_approach is activePassive (default, with primary_region) or activeActive. workflows say what happens: action activate, deactivate or postRecovery, region (left out: one workflow for both) and steps in order. Each step has a name, timeout_minutes and exactly one kind, such as approval, lambda, ecs, aurora_global or health_check, or parallel with steps that run together. The README lists every kind. alarms and triggers start a plan by itself, report writes a PDF to a bucket, and quota_checks is off, warn or request. The module makes a role with only the rights that the steps need, or takes role = { arn }. The name is at most 32 characters; plan_name sets another one."
  type = map(object({
    plan_name             = optional(string, null)
    description           = optional(string, null)
    regions               = list(string)
    recovery_approach     = optional(string, "activePassive")
    primary_region        = optional(string, null)
    recovery_time_minutes = optional(number, null)
    quota_checks          = optional(string, "off")
    role                  = optional(object({ arn = string }), null)
    alarms = optional(map(object({
      arn                = string
      type               = optional(string, "applicationHealth")
      cross_account_role = optional(string, null)
      external_id        = optional(string, null)
    })), {})
    triggers = optional(map(object({
      action                = string
      target_region         = string
      conditions            = map(string)
      minimum_delay_minutes = optional(number, 60)
      description           = optional(string, null)
    })), {})
    report = optional(object({
      bucket_name  = string
      prefix       = optional(string, null)
      bucket_owner = optional(string, null)
      kms_key_arn  = optional(string, null)
    }), null)
    workflows = map(object({
      action      = string
      region      = optional(string, null)
      description = optional(string, null)
      steps = list(object({
        name            = string
        description     = optional(string, null)
        timeout_minutes = optional(number, null)
        approval        = optional(object({ role_arn = string }), null)
        plan = optional(object({
          arn                = string
          cross_account_role = optional(string, null)
          external_id        = optional(string, null)
        }), null)
        lambda = optional(object({
          functions = list(object({
            arn                = string
            payload            = optional(string, null)
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }))
          run_in         = optional(string, "activatingRegion")
          retry_minutes  = optional(number, 5)
          skip_unplanned = optional(bool, false)
        }), null)
        event_sources = optional(object({
          action         = string
          skip_unplanned = optional(bool, false)
          mappings = map(object({
            arn                = string
            function_arn       = string
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }))
        }), null)
        auto_scaling = optional(object({
          groups = list(object({
            arn                = string
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }))
          target_percent            = optional(number, 100)
          capacity_from             = optional(string, "sampledMaxInLast24Hours")
          wait_for_healthy_targets  = optional(bool, false)
          minimum_percent_unplanned = optional(number, null)
        }), null)
        ecs = optional(object({
          services = list(object({
            cluster_arn        = string
            service_arn        = string
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }))
          target_percent            = optional(number, 100)
          capacity_from             = optional(string, "sampledMaxInLast24Hours")
          wait_for_healthy_targets  = optional(bool, false)
          minimum_percent_unplanned = optional(number, null)
        }), null)
        eks = optional(object({
          clusters = list(object({
            arn                = string
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }))
          api_version = optional(string, "apps/v1")
          kind        = optional(string, "Deployment")
          workloads = list(object({
            namespace = string
            regions = map(object({
              name     = string
              hpa_name = optional(string, null)
            }))
          }))
          target_percent            = optional(number, 100)
          capacity_from             = optional(string, "sampledMaxInLast24Hours")
          minimum_percent_unplanned = optional(number, null)
        }), null)
        aurora_global = optional(object({
          global_cluster_id  = string
          cluster_arns       = map(string)
          behavior           = optional(string, "switchoverOnly")
          failover_unplanned = optional(bool, false)
          cross_account_role = optional(string, null)
          external_id        = optional(string, null)
        }), null)
        documentdb_global = optional(object({
          global_cluster_id  = string
          cluster_arns       = map(string)
          behavior           = optional(string, "switchoverOnly")
          failover_unplanned = optional(bool, false)
          cross_account_role = optional(string, null)
          external_id        = optional(string, null)
        }), null)
        neptune_global = optional(object({
          global_cluster_id  = string
          cluster_arns       = map(string)
          behavior           = optional(string, "switchoverOnly")
          failover_unplanned = optional(bool, false)
          cross_account_role = optional(string, null)
          external_id        = optional(string, null)
        }), null)
        aurora_instance_scaling = optional(object({
          global_cluster_id  = string
          cluster_arns       = map(string)
          instance_arns      = map(string)
          cross_account_role = optional(string, null)
          external_id        = optional(string, null)
        }), null)
        aurora_serverless_scaling = optional(object({
          global_cluster_id  = string
          cluster_arns       = map(string)
          target_percent     = optional(number, 100)
          cross_account_role = optional(string, null)
          external_id        = optional(string, null)
        }), null)
        rds_promote_replica = optional(object({
          instance_arns      = map(string)
          cross_account_role = optional(string, null)
          external_id        = optional(string, null)
        }), null)
        rds_create_replica = optional(object({
          instance_arns      = map(string)
          cross_account_role = optional(string, null)
          external_id        = optional(string, null)
        }), null)
        rds_switchover_replica = optional(object({
          instance_arns      = map(string)
          promote_unplanned  = optional(bool, false)
          cross_account_role = optional(string, null)
          external_id        = optional(string, null)
        }), null)
        routing_controls = optional(object({
          regions            = map(map(string))
          cross_account_role = optional(string, null)
          external_id        = optional(string, null)
        }), null)
        health_check = optional(object({
          zone_id            = string
          record_name        = string
          record_sets        = optional(map(string), {})
          cross_account_role = optional(string, null)
          external_id        = optional(string, null)
        }), null)
        parallel = optional(list(object({
          name            = string
          description     = optional(string, null)
          timeout_minutes = optional(number, null)
          approval        = optional(object({ role_arn = string }), null)
          plan = optional(object({
            arn                = string
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }), null)
          lambda = optional(object({
            functions = list(object({
              arn                = string
              payload            = optional(string, null)
              cross_account_role = optional(string, null)
              external_id        = optional(string, null)
            }))
            run_in         = optional(string, "activatingRegion")
            retry_minutes  = optional(number, 5)
            skip_unplanned = optional(bool, false)
          }), null)
          event_sources = optional(object({
            action         = string
            skip_unplanned = optional(bool, false)
            mappings = map(object({
              arn                = string
              function_arn       = string
              cross_account_role = optional(string, null)
              external_id        = optional(string, null)
            }))
          }), null)
          auto_scaling = optional(object({
            groups = list(object({
              arn                = string
              cross_account_role = optional(string, null)
              external_id        = optional(string, null)
            }))
            target_percent            = optional(number, 100)
            capacity_from             = optional(string, "sampledMaxInLast24Hours")
            wait_for_healthy_targets  = optional(bool, false)
            minimum_percent_unplanned = optional(number, null)
          }), null)
          ecs = optional(object({
            services = list(object({
              cluster_arn        = string
              service_arn        = string
              cross_account_role = optional(string, null)
              external_id        = optional(string, null)
            }))
            target_percent            = optional(number, 100)
            capacity_from             = optional(string, "sampledMaxInLast24Hours")
            wait_for_healthy_targets  = optional(bool, false)
            minimum_percent_unplanned = optional(number, null)
          }), null)
          eks = optional(object({
            clusters = list(object({
              arn                = string
              cross_account_role = optional(string, null)
              external_id        = optional(string, null)
            }))
            api_version = optional(string, "apps/v1")
            kind        = optional(string, "Deployment")
            workloads = list(object({
              namespace = string
              regions = map(object({
                name     = string
                hpa_name = optional(string, null)
              }))
            }))
            target_percent            = optional(number, 100)
            capacity_from             = optional(string, "sampledMaxInLast24Hours")
            minimum_percent_unplanned = optional(number, null)
          }), null)
          aurora_global = optional(object({
            global_cluster_id  = string
            cluster_arns       = map(string)
            behavior           = optional(string, "switchoverOnly")
            failover_unplanned = optional(bool, false)
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }), null)
          documentdb_global = optional(object({
            global_cluster_id  = string
            cluster_arns       = map(string)
            behavior           = optional(string, "switchoverOnly")
            failover_unplanned = optional(bool, false)
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }), null)
          neptune_global = optional(object({
            global_cluster_id  = string
            cluster_arns       = map(string)
            behavior           = optional(string, "switchoverOnly")
            failover_unplanned = optional(bool, false)
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }), null)
          aurora_instance_scaling = optional(object({
            global_cluster_id  = string
            cluster_arns       = map(string)
            instance_arns      = map(string)
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }), null)
          aurora_serverless_scaling = optional(object({
            global_cluster_id  = string
            cluster_arns       = map(string)
            target_percent     = optional(number, 100)
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }), null)
          rds_promote_replica = optional(object({
            instance_arns      = map(string)
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }), null)
          rds_create_replica = optional(object({
            instance_arns      = map(string)
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }), null)
          rds_switchover_replica = optional(object({
            instance_arns      = map(string)
            promote_unplanned  = optional(bool, false)
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }), null)
          routing_controls = optional(object({
            regions            = map(map(string))
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }), null)
          health_check = optional(object({
            zone_id            = string
            record_name        = string
            record_sets        = optional(map(string), {})
            cross_account_role = optional(string, null)
            external_id        = optional(string, null)
          }), null)
        })), null)
      }))
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || !can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]{0,30}[a-zA-Z0-9])?$", coalesce(value.plan_name, "${var.application}-${var.environment}-${var.name}-${key}")))]) == 0
    error_message = "region_switch_plans keys must have only lowercase letters, digits and -, and the name <application>-<environment>-<name>-<key> at most 32 letters, digits and -. Set plan_name for a shorter one. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || !can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]{0,30}[a-zA-Z0-9])?$", coalesce(value.plan_name, "${var.application}-${var.environment}-${var.name}-${key}")))])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length(value.regions) != 2 || length(distinct(value.regions)) != 2 || length([for region in value.regions : region if !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", region))]) > 0]) == 0
    error_message = "region_switch_plans[*].regions needs two different Regions. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length(value.regions) != 2 || length(distinct(value.regions)) != 2 || length([for region in value.regions : region if !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", region))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if !contains(["activePassive", "activeActive"], value.recovery_approach) || !try(value.primary_region == null ? value.recovery_approach == "activeActive" : contains(value.regions, value.primary_region), false)]) == 0
    error_message = "region_switch_plans[*].recovery_approach must be activePassive or activeActive. activePassive needs primary_region, one of regions. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if !contains(["activePassive", "activeActive"], value.recovery_approach) || !try(value.primary_region == null ? value.recovery_approach == "activeActive" : contains(value.regions, value.primary_region), false)])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if !try(value.recovery_time_minutes == null ? true : value.recovery_time_minutes >= 1 && value.recovery_time_minutes <= 10080, false) || !contains(["off", "warn", "request"], value.quota_checks)]) == 0
    error_message = "region_switch_plans[*].recovery_time_minutes must be from 1 to 10080, and quota_checks off, warn or request. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if !try(value.recovery_time_minutes == null ? true : value.recovery_time_minutes >= 1 && value.recovery_time_minutes <= 10080, false) || !contains(["off", "warn", "request"], value.quota_checks)])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if value.role != null && !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", value.role.arn))]) == 0
    error_message = "region_switch_plans[*].role.arn must be the ARN of an IAM role. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if value.role != null && !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", value.role.arn))])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for alarm in values(value.alarms) : alarm if !can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+$", alarm.arn)) || !contains(["applicationHealth", "trigger"], alarm.type)]) > 0]) == 0
    error_message = "region_switch_plans[*].alarms need the ARN of a CloudWatch alarm, and type applicationHealth or trigger. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for alarm in values(value.alarms) : alarm if !can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+$", alarm.arn)) || !contains(["applicationHealth", "trigger"], alarm.type)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for trigger in values(value.triggers) : trigger if !contains(["activate", "deactivate", "postRecovery"], trigger.action) || !contains(value.regions, trigger.target_region) || length(trigger.conditions) < 1 || length(trigger.conditions) > 10 || trigger.minimum_delay_minutes < 0]) > 0]) == 0
    error_message = "region_switch_plans[*].triggers need action activate, deactivate or postRecovery, target_region from regions, and 1 to 10 conditions. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for trigger in values(value.triggers) : trigger if !contains(["activate", "deactivate", "postRecovery"], trigger.action) || !contains(value.regions, trigger.target_region) || length(trigger.conditions) < 1 || length(trigger.conditions) > 10 || trigger.minimum_delay_minutes < 0]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length(flatten([for trigger in values(value.triggers) : [for alarm, state in trigger.conditions : alarm if !try(value.alarms[alarm].type == "trigger", false) || !contains(["red", "green"], state)]])) > 0]) == 0
    error_message = "region_switch_plans[*].triggers[*].conditions must map a key of alarms with type trigger to red (in alarm) or green (OK). Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length(flatten([for trigger in values(value.triggers) : [for alarm, state in trigger.conditions : alarm if !try(value.alarms[alarm].type == "trigger", false) || !contains(["red", "green"], state)]])) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if !try(value.report == null ? true : can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", value.report.bucket_name)) && (value.report.bucket_owner == null || can(regex("^[0-9]{12}$", value.report.bucket_owner))) && (value.report.prefix == null || can(regex("^[^/ ][^ ]*[^/ ]$", value.report.prefix))), false)]) == 0
    error_message = "region_switch_plans[*].report needs bucket_name without dots, prefix without a slash at its start or end, and bucket_owner with 12 digits. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if !try(value.report == null ? true : can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", value.report.bucket_name)) && (value.report.bucket_owner == null || can(regex("^[0-9]{12}$", value.report.bucket_owner))) && (value.report.prefix == null || can(regex("^[^/ ][^ ]*[^/ ]$", value.report.prefix))), false)])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length(value.workflows) == 0 || length([for workflow in values(value.workflows) : workflow if !contains(["activate", "deactivate", "postRecovery"], workflow.action) || !(workflow.region == null || contains(value.regions, coalesce(workflow.region, "-"))) || length(workflow.steps) == 0]) > 0]) == 0
    error_message = "region_switch_plans[*].workflows need action activate, deactivate or postRecovery, region from regions or none, and at least one step. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length(value.workflows) == 0 || length([for workflow in values(value.workflows) : workflow if !contains(["activate", "deactivate", "postRecovery"], workflow.action) || !(workflow.region == null || contains(value.regions, coalesce(workflow.region, "-"))) || length(workflow.steps) == 0]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for workflow in values(value.workflows) : workflow if workflow.action == "activate"]) == 0 || (value.recovery_approach == "activeActive") != (length([for workflow in values(value.workflows) : workflow if workflow.action == "deactivate"]) > 0)]) == 0
    error_message = "region_switch_plans[*].workflows need an activate workflow. activeActive also needs a deactivate workflow, and activePassive has none. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for workflow in values(value.workflows) : workflow if workflow.action == "activate"]) == 0 || (value.recovery_approach == "activeActive") != (length([for workflow in values(value.workflows) : workflow if workflow.action == "deactivate"]) > 0)])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length(distinct([for workflow in values(value.workflows) : "${workflow.action} ${coalesce(workflow.region, "both")}"])) != length(value.workflows)]) == 0
    error_message = "region_switch_plans[*].workflows have the same action and region twice. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length(distinct([for workflow in values(value.workflows) : "${workflow.action} ${coalesce(workflow.region, "both")}"])) != length(value.workflows)])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length(flatten([for workflow in values(value.workflows) : [for step in workflow.steps : step.name if length([for given in [step.approval != null, step.plan != null, step.lambda != null, step.event_sources != null, step.auto_scaling != null, step.ecs != null, step.eks != null, step.aurora_global != null, step.documentdb_global != null, step.neptune_global != null, step.aurora_instance_scaling != null, step.aurora_serverless_scaling != null, step.rds_promote_replica != null, step.rds_create_replica != null, step.rds_switchover_replica != null, step.routing_controls != null, step.health_check != null, step.parallel != null] : given if given]) != 1 || step.parallel != null && try(length(step.parallel) < 1 || length(step.parallel) > 20, false)]])) > 0]) == 0
    error_message = "Each step needs exactly one kind: approval, plan, lambda, event_sources, auto_scaling, ecs, eks, aurora_global, documentdb_global, neptune_global, aurora_instance_scaling, aurora_serverless_scaling, rds_promote_replica, rds_create_replica, rds_switchover_replica, routing_controls, health_check or parallel with 1 to 20 steps. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length(flatten([for workflow in values(value.workflows) : [for step in workflow.steps : step.name if length([for given in [step.approval != null, step.plan != null, step.lambda != null, step.event_sources != null, step.auto_scaling != null, step.ecs != null, step.eks != null, step.aurora_global != null, step.documentdb_global != null, step.neptune_global != null, step.aurora_instance_scaling != null, step.aurora_serverless_scaling != null, step.rds_promote_replica != null, step.rds_create_replica != null, step.rds_switchover_replica != null, step.routing_controls != null, step.health_check != null, step.parallel != null] : given if given]) != 1 || step.parallel != null && try(length(step.parallel) < 1 || length(step.parallel) > 20, false)]])) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length(flatten([for workflow in values(value.workflows) : [for step in workflow.steps : [for inner in coalesce(step.parallel, []) : inner.name if length([for given in [inner.approval != null, inner.plan != null, inner.lambda != null, inner.event_sources != null, inner.auto_scaling != null, inner.ecs != null, inner.eks != null, inner.aurora_global != null, inner.documentdb_global != null, inner.neptune_global != null, inner.aurora_instance_scaling != null, inner.aurora_serverless_scaling != null, inner.rds_promote_replica != null, inner.rds_create_replica != null, inner.rds_switchover_replica != null, inner.routing_controls != null, inner.health_check != null] : given if given]) != 1]]])) > 0]) == 0
    error_message = "Each step inside parallel needs exactly one kind, and cannot be parallel itself. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length(flatten([for workflow in values(value.workflows) : [for step in workflow.steps : [for inner in coalesce(step.parallel, []) : inner.name if length([for given in [inner.approval != null, inner.plan != null, inner.lambda != null, inner.event_sources != null, inner.auto_scaling != null, inner.ecs != null, inner.eks != null, inner.aurora_global != null, inner.documentdb_global != null, inner.neptune_global != null, inner.aurora_instance_scaling != null, inner.aurora_serverless_scaling != null, inner.rds_promote_replica != null, inner.rds_create_replica != null, inner.rds_switchover_replica != null, inner.routing_controls != null, inner.health_check != null] : given if given]) != 1]]])) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length(flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]])) > 100 || length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step if step.health_check != null]) > 25]) == 0
    error_message = "region_switch_plans allow 100 steps for each plan, and 25 of them health_check. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length(flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]])) > 100 || length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step if step.health_check != null]) > 25])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.timeout_minutes == null ? true : step.timeout_minutes >= 1, false) || (step.plan != null && step.timeout_minutes != null)]) > 0]) == 0
    error_message = "timeout_minutes of a step must be 1 or more, and does not work with plan. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.timeout_minutes == null ? true : step.timeout_minutes >= 1, false) || (step.plan != null && step.timeout_minutes != null)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if step.approval != null && !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", step.approval.role_arn))]) > 0]) == 0
    error_message = "approval.role_arn must be the ARN of the IAM role that may approve. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if step.approval != null && !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", step.approval.role_arn))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.lambda == null ? true : length(step.lambda.functions) >= 1 && length(step.lambda.functions) <= 2 && contains(["activatingRegion", "deactivatingRegion", "activeRegion", "inactiveRegion"], step.lambda.run_in) && step.lambda.retry_minutes > 0 && alltrue([for function in step.lambda.functions : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:.+$", function.arn))]), false)]) > 0]) == 0
    error_message = "lambda needs one or two functions with their ARN, one for each Region, run_in activatingRegion, deactivatingRegion, activeRegion or inactiveRegion, and retry_minutes above 0. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.lambda == null ? true : length(step.lambda.functions) >= 1 && length(step.lambda.functions) <= 2 && contains(["activatingRegion", "deactivatingRegion", "activeRegion", "inactiveRegion"], step.lambda.run_in) && step.lambda.retry_minutes > 0 && alltrue([for function in step.lambda.functions : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:.+$", function.arn))]), false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.event_sources == null ? true : contains(["enable", "disable"], step.event_sources.action) && length(step.event_sources.mappings) >= 1 && length(step.event_sources.mappings) <= 2 && alltrue([for mapping in values(step.event_sources.mappings) : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:event-source-mapping:.+$", mapping.arn))]), false)]) > 0]) == 0
    error_message = "event_sources needs action enable or disable, and mappings with the ARN of an event source mapping for each Region. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.event_sources == null ? true : contains(["enable", "disable"], step.event_sources.action) && length(step.event_sources.mappings) >= 1 && length(step.event_sources.mappings) <= 2 && alltrue([for mapping in values(step.event_sources.mappings) : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:event-source-mapping:.+$", mapping.arn))]), false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.auto_scaling == null ? true : length(step.auto_scaling.groups) == 2 && contains(["sampledMaxInLast24Hours", "autoscalingMaxInLast24Hours"], step.auto_scaling.capacity_from) && alltrue([for group in step.auto_scaling.groups : can(regex("^arn:aws[a-z-]*:autoscaling:", group.arn))]), false)]) > 0]) == 0
    error_message = "auto_scaling needs two groups, one for each Region, and capacity_from sampledMaxInLast24Hours or autoscalingMaxInLast24Hours. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.auto_scaling == null ? true : length(step.auto_scaling.groups) == 2 && contains(["sampledMaxInLast24Hours", "autoscalingMaxInLast24Hours"], step.auto_scaling.capacity_from) && alltrue([for group in step.auto_scaling.groups : can(regex("^arn:aws[a-z-]*:autoscaling:", group.arn))]), false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.ecs == null ? true : length(step.ecs.services) == 2 && contains(["sampledMaxInLast24Hours", "containerInsightsMaxInLast24Hours"], step.ecs.capacity_from) && alltrue([for service in step.ecs.services : can(regex("^arn:aws[a-z-]*:ecs:.+:service/.+$", service.service_arn)) && can(regex("^arn:aws[a-z-]*:ecs:.+:cluster/.+$", service.cluster_arn))]), false)]) > 0]) == 0
    error_message = "ecs needs two services, one for each Region, and capacity_from sampledMaxInLast24Hours or containerInsightsMaxInLast24Hours. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.ecs == null ? true : length(step.ecs.services) == 2 && contains(["sampledMaxInLast24Hours", "containerInsightsMaxInLast24Hours"], step.ecs.capacity_from) && alltrue([for service in step.ecs.services : can(regex("^arn:aws[a-z-]*:ecs:.+:service/.+$", service.service_arn)) && can(regex("^arn:aws[a-z-]*:ecs:.+:cluster/.+$", service.cluster_arn))]), false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.eks == null ? true : length(step.eks.clusters) == 2 && length(step.eks.workloads) >= 1 && contains(["sampledMaxInLast24Hours", "autoscalingMaxInLast24Hours"], step.eks.capacity_from) && alltrue([for cluster in step.eks.clusters : can(regex("^arn:aws[a-z-]*:eks:.+:cluster/.+$", cluster.arn))]) && alltrue([for workload in step.eks.workloads : length(workload.regions) == 2]), false)]) > 0]) == 0
    error_message = "eks needs two clusters, one for each Region, workloads with both Regions, and capacity_from sampledMaxInLast24Hours or autoscalingMaxInLast24Hours. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.eks == null ? true : length(step.eks.clusters) == 2 && length(step.eks.workloads) >= 1 && contains(["sampledMaxInLast24Hours", "autoscalingMaxInLast24Hours"], step.eks.capacity_from) && alltrue([for cluster in step.eks.clusters : can(regex("^arn:aws[a-z-]*:eks:.+:cluster/.+$", cluster.arn))]) && alltrue([for workload in step.eks.workloads : length(workload.regions) == 2]), false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if length([for database in [step.aurora_global, step.documentdb_global, step.neptune_global] : database if !try(database == null ? true : length(database.cluster_arns) == 2 && contains(["switchoverOnly", "failover"], database.behavior), false)]) > 0]) > 0]) == 0
    error_message = "aurora_global, documentdb_global and neptune_global need cluster_arns for both Regions, and behavior switchoverOnly or failover. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if length([for database in [step.aurora_global, step.documentdb_global, step.neptune_global] : database if !try(database == null ? true : length(database.cluster_arns) == 2 && contains(["switchoverOnly", "failover"], database.behavior), false)]) > 0]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.routing_controls == null ? true : length(step.routing_controls.regions) >= 1 && alltrue(flatten([for controls in values(step.routing_controls.regions) : [for state in values(controls) : contains(["On", "Off"], state)]])), false)]) > 0]) == 0
    error_message = "routing_controls.regions must map each Region to routing controls with the state On or Off. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.routing_controls == null ? true : length(step.routing_controls.regions) >= 1 && alltrue(flatten([for controls in values(step.routing_controls.regions) : [for state in values(controls) : contains(["On", "Off"], state)]])), false)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if length(flatten([for controls in values(try(step.routing_controls.regions, {})) : [for control in keys(controls) : control if !startswith(control, "arn:") && !contains(flatten([for panel_key, panel in var.control_panels : [for name in panel.controls : "${panel_key}/${name}"]]), control)]])) > 0]) > 0]) == 0
    error_message = "routing_controls.regions must name controls as <panel>/<control> of control_panels, or by the ARN of a routing control. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if length(flatten([for controls in values(try(step.routing_controls.regions, {})) : [for control in keys(controls) : control if !startswith(control, "arn:") && !contains(flatten([for panel_key, panel in var.control_panels : [for name in panel.controls : "${panel_key}/${name}"]]), control)]])) > 0]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.health_check == null ? true : can(regex("^Z[A-Z0-9]{1,31}$", step.health_check.zone_id)) && length(step.health_check.record_name) >= 1, false)]) > 0]) == 0
    error_message = "health_check needs zone_id, the ID of a hosted zone, and record_name. Invalid keys: ${join(", ", [for key, value in var.region_switch_plans : key if length([for step in flatten([for workflow in values(value.workflows) : [for step in workflow.steps : concat([step], coalesce(step.parallel, []))]]) : step.name if !try(step.health_check == null ? true : can(regex("^Z[A-Z0-9]{1,31}$", step.health_check.zone_id)) && length(step.health_check.record_name) >= 1, false)]) > 0])}."
  }
}

variable "managed_policy_arns" {
  description = "ARNs of more policies for each role that the module makes for a plan, for example for a key of your own."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits each role that the module makes. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "zonal_autoshift" {
  description = "Zonal autoshift: AWS moves traffic away from a zone with a problem, free of charge, by a label. resource_arn is a load balancer, an Auto Scaling group or an EKS cluster that allows zonal shift. AWS tests it every week for 30 minutes, so it needs outcome_alarm_arns, alarms that show if the app suffers. blocking_alarm_arns stop a test. allowed_windows or blocked_windows, such as Mon:09:00-Mon:17:00, and blocked_dates, such as 2027-01-31, say when to test, in UTC. enabled = false keeps the tests and turns the automatic shift off."
  type = map(object({
    resource_arn        = string
    outcome_alarm_arns  = list(string)
    blocking_alarm_arns = optional(list(string), [])
    allowed_windows     = optional(list(string), [])
    blocked_windows     = optional(list(string), [])
    blocked_dates       = optional(list(string), [])
    enabled             = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.zonal_autoshift : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || !can(regex("^arn:aws[a-z-]*:(elasticloadbalancing|autoscaling|eks):[a-z0-9-]+:[0-9]{12}:.+$", value.resource_arn))]) == 0
    error_message = "zonal_autoshift keys must have only lowercase letters, digits and -, and resource_arn must be the ARN of a load balancer, an Auto Scaling group or an EKS cluster. Invalid keys: ${join(", ", [for key, value in var.zonal_autoshift : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || !can(regex("^arn:aws[a-z-]*:(elasticloadbalancing|autoscaling|eks):[a-z0-9-]+:[0-9]{12}:.+$", value.resource_arn))])}."
  }

  validation {
    condition     = length([for key, value in var.zonal_autoshift : key if length(value.outcome_alarm_arns) < 1 || length(value.outcome_alarm_arns) > 10 || length(value.blocking_alarm_arns) > 10 || length([for arn in concat(value.outcome_alarm_arns, value.blocking_alarm_arns) : arn if !can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+$", arn))]) > 0]) == 0
    error_message = "zonal_autoshift needs 1 to 10 outcome_alarm_arns and at most 10 blocking_alarm_arns, all ARNs of CloudWatch alarms. Invalid keys: ${join(", ", [for key, value in var.zonal_autoshift : key if length(value.outcome_alarm_arns) < 1 || length(value.outcome_alarm_arns) > 10 || length(value.blocking_alarm_arns) > 10 || length([for arn in concat(value.outcome_alarm_arns, value.blocking_alarm_arns) : arn if !can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+$", arn))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.zonal_autoshift : key if length(value.allowed_windows) > 0 && length(value.blocked_windows) > 0]) == 0
    error_message = "zonal_autoshift takes allowed_windows or blocked_windows, not both. Invalid keys: ${join(", ", [for key, value in var.zonal_autoshift : key if length(value.allowed_windows) > 0 && length(value.blocked_windows) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.zonal_autoshift : key if length(value.allowed_windows) > 15 || length(value.blocked_windows) > 15 || length([for window in concat(value.allowed_windows, value.blocked_windows) : window if !can(regex("^(Mon|Tue|Wed|Thu|Fri|Sat|Sun):([01][0-9]|2[0-3]):[0-5][0-9]-(Mon|Tue|Wed|Thu|Fri|Sat|Sun):([01][0-9]|2[0-3]):[0-5][0-9]$", window))]) > 0]) == 0
    error_message = "zonal_autoshift windows must look like Mon:09:00-Mon:17:00, at most 15. Invalid keys: ${join(", ", [for key, value in var.zonal_autoshift : key if length(value.allowed_windows) > 15 || length(value.blocked_windows) > 15 || length([for window in concat(value.allowed_windows, value.blocked_windows) : window if !can(regex("^(Mon|Tue|Wed|Thu|Fri|Sat|Sun):([01][0-9]|2[0-3]):[0-5][0-9]-(Mon|Tue|Wed|Thu|Fri|Sat|Sun):([01][0-9]|2[0-3]):[0-5][0-9]$", window))]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.zonal_autoshift : key if length(value.blocked_dates) > 15 || length([for date in value.blocked_dates : date if !can(formatdate("YYYY", "${date}T00:00:00Z"))]) > 0]) == 0
    error_message = "zonal_autoshift[*].blocked_dates must be dates such as 2027-01-31, at most 15. Invalid keys: ${join(", ", [for key, value in var.zonal_autoshift : key if length(value.blocked_dates) > 15 || length([for date in value.blocked_dates : date if !can(formatdate("YYYY", "${date}T00:00:00Z"))]) > 0])}."
  }
}

variable "autoshift_notifications" {
  description = "Events for every autoshift of AWS in this Region, also when none of your resources moves. This is one setting for the account and Region, so set it in one call only. Null leaves it alone. Removing it does not turn it off: set false first."
  type        = bool
  default     = null
}

variable "routing_control_cluster" {
  description = "The cluster for control_panels: five endpoints in five Regions that answer also when a Region is down. create = true costs a high fixed price for each hour. One cluster serves many apps, so make it once and pass its cluster_arn as arn everywhere else. network_type is IPV4 or DUALSTACK."
  type = object({
    create       = optional(bool, false)
    arn          = optional(string, null)
    network_type = optional(string, "IPV4")
  })
  default  = {}
  nullable = false

  validation {
    condition     = !(var.routing_control_cluster.create && var.routing_control_cluster.arn != null)
    error_message = "routing_control_cluster takes create or arn, not both."
  }

  validation {
    condition     = var.routing_control_cluster.arn == null ? true : can(regex("^arn:aws[a-z-]*:route53-recovery-control::[0-9]{12}:cluster/.+$", var.routing_control_cluster.arn))
    error_message = "routing_control_cluster.arn must be the ARN of a cluster. Got \"${coalesce(var.routing_control_cluster.arn, "null")}\"."
  }

  validation {
    condition     = contains(["IPV4", "DUALSTACK"], var.routing_control_cluster.network_type)
    error_message = "routing_control_cluster.network_type must be IPV4 or DUALSTACK. Got \"${var.routing_control_cluster.network_type}\"."
  }
}

variable "control_panels" {
  description = "On and off switches for traffic, in groups, by a label. controls are the names of the switches, such as one for each Region; they start as Off. safety_rules stop mistakes: with asserted_controls, a change is refused unless enough of them stay On; with gating_controls and target_controls, the targets can change only while the gates are On. type is ATLEAST with threshold, AND or OR; inverted turns it around; wait_period_ms is 5000. Use a switch with routing_control of health_checks in network/route53/zone."
  type = map(object({
    controls = set(string)
    safety_rules = optional(map(object({
      type              = optional(string, "ATLEAST")
      threshold         = optional(number, null)
      inverted          = optional(bool, false)
      wait_period_ms    = optional(number, 5000)
      asserted_controls = optional(set(string), [])
      gating_controls   = optional(set(string), [])
      target_controls   = optional(set(string), [])
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.control_panels) == 0 || var.routing_control_cluster.create || var.routing_control_cluster.arn != null
    error_message = "control_panels need routing_control_cluster with create = true or arn."
  }

  validation {
    condition     = length([for key, value in var.control_panels : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length([for name in concat(tolist(value.controls), keys(value.safety_rules)) : name if !can(regex("^[a-z][a-z0-9-]*$", name)) || length("${var.application}-${var.environment}-${var.name}-${key}-${name}") > 64]) > 0]) == 0
    error_message = "control_panels, controls and safety_rules names must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-<panel>-<control> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.control_panels : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length([for name in concat(tolist(value.controls), keys(value.safety_rules)) : name if !can(regex("^[a-z][a-z0-9-]*$", name)) || length("${var.application}-${var.environment}-${var.name}-${key}-${name}") > 64]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.control_panels : key if length(value.controls) < 1 || length(value.controls) > 100 || length(value.safety_rules) > 20]) == 0
    error_message = "control_panels need 1 to 100 controls and at most 20 safety_rules. Invalid keys: ${join(", ", [for key, value in var.control_panels : key if length(value.controls) < 1 || length(value.controls) > 100 || length(value.safety_rules) > 20])}."
  }

  validation {
    condition     = length([for key, value in var.control_panels : key if length([for rule in values(value.safety_rules) : rule if(length(rule.asserted_controls) > 0) == (length(rule.gating_controls) > 0) || (length(rule.gating_controls) > 0) != (length(rule.target_controls) > 0)]) > 0]) == 0
    error_message = "control_panels[*].safety_rules need asserted_controls, or gating_controls together with target_controls. Invalid keys: ${join(", ", [for key, value in var.control_panels : key if length([for rule in values(value.safety_rules) : rule if(length(rule.asserted_controls) > 0) == (length(rule.gating_controls) > 0) || (length(rule.gating_controls) > 0) != (length(rule.target_controls) > 0)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.control_panels : key if length([for rule in values(value.safety_rules) : rule if length(setsubtract(setunion(rule.asserted_controls, rule.gating_controls, rule.target_controls), value.controls)) > 0]) > 0]) == 0
    error_message = "control_panels[*].safety_rules can name only controls of the same panel. Invalid keys: ${join(", ", [for key, value in var.control_panels : key if length([for rule in values(value.safety_rules) : rule if length(setsubtract(setunion(rule.asserted_controls, rule.gating_controls, rule.target_controls), value.controls)) > 0]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.control_panels : key if length([for rule in values(value.safety_rules) : rule if !contains(["ATLEAST", "AND", "OR"], rule.type) || (rule.type == "ATLEAST") != (rule.threshold != null) || !try(rule.threshold == null ? true : rule.threshold >= 1 && rule.threshold <= length(rule.asserted_controls) + length(rule.gating_controls), false) || rule.wait_period_ms < 0]) > 0]) == 0
    error_message = "control_panels[*].safety_rules[*].type must be ATLEAST with a threshold from 1 to the number of its controls, or AND or OR without one. Invalid keys: ${join(", ", [for key, value in var.control_panels : key if length([for rule in values(value.safety_rules) : rule if !contains(["ATLEAST", "AND", "OR"], rule.type) || (rule.type == "ATLEAST") != (rule.threshold != null) || !try(rule.threshold == null ? true : rule.threshold >= 1 && rule.threshold <= length(rule.asserted_controls) + length(rule.gating_controls), false) || rule.wait_period_ms < 0]) > 0])}."
  }
}

variable "alerts" {
  description = "Messages to an SNS topic, by a label, off by default. events: autoshift, practice_run (every test), practice_run_failed, manual_shift, plan_execution and plan_warning. Plan events cover only the plans of this call. AWS does not document how zone events name a resource, so those cover the whole Region. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["autoshift", "practice_run_failed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-arc-${key}") > 64]) == 0
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-arc-<key> at most 64 characters. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length("${var.application}-${var.environment}-${var.name}-arc-${key}") > 64])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))]) == 0
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, value in var.alerts : key if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", value.sns_topic_arn))])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["autoshift", "practice_run", "practice_run_failed", "manual_shift", "plan_execution", "plan_warning"])) > 0]) == 0
    error_message = "alerts[*].events must be autoshift, practice_run, practice_run_failed, manual_shift, plan_execution or plan_warning. Invalid keys: ${join(", ", [for key, value in var.alerts : key if length(value.events) == 0 || length(setsubtract(value.events, ["autoshift", "practice_run", "practice_run_failed", "manual_shift", "plan_execution", "plan_warning"])) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.alerts : key if length(setintersection(value.events, ["plan_execution", "plan_warning"])) > 0 && length(var.region_switch_plans) == 0]) == 0
    error_message = "alerts with plan_execution or plan_warning need a plan in region_switch_plans. Invalid keys: ${join(", ", [for key, value in var.alerts : key if length(setintersection(value.events, ["plan_execution", "plan_warning"])) > 0 && length(var.region_switch_plans) == 0])}."
  }
}
