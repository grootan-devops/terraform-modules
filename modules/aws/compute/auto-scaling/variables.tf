variable "application" {
  description = "Application label. First part of every rendered name and the Application tag. Lowercase letters, digits and hyphens, 1 to 32 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,30}[a-z0-9])?$", var.application))
    error_message = "application \"${var.application}\" must be 1 to 32 lowercase letters, digits or hyphens, and must not start or end with a hyphen."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment \"${var.environment}\" is not allowed. Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Name of this scaling configuration. Last part of the rendered name <application>-<environment>-<name>. Lowercase letters, digits and hyphens, 1 to 64 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]{0,62}[a-z0-9])?$", var.name))
    error_message = "name \"${var.name}\" must be 1 to 64 lowercase letters, digits or hyphens, and must not start or end with a hyphen."
  }
}

variable "tags" {
  description = "Caller tags for the scalable target. Merged first; the mandatory Application, Environment, Name and ManagedBy tags win. Policies and scheduled actions take no tags."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags has ${length(var.tags)} keys. With the four mandatory tags the module may set at most 46 tags, so at most 42 additional keys are allowed."
  }
}

variable "target" {
  description = "The one Application Auto Scaling scalable target this module registers. service_namespace and scalable_dimension must be a pair from the Application Auto Scaling API reference. resource_id comes from the scaled resource's owner module (pass a reference, not a string). role_arn defaults to null: Application Auto Scaling uses its service-linked role. elasticmapreduce has no service-linked role and needs role_arn."
  type = object({
    service_namespace  = string
    resource_id        = string
    scalable_dimension = string
    min_capacity       = number
    max_capacity       = number
    role_arn           = optional(string, null)
    suspended_state = optional(object({
      dynamic_scaling_in_suspended  = optional(bool, false)
      dynamic_scaling_out_suspended = optional(bool, false)
      scheduled_scaling_suspended   = optional(bool, false)
    }), null)
  })
  nullable = false

  # V1. ServiceNamespace valid values, Application Auto Scaling API reference (RegisterScalableTarget).
  validation {
    condition = contains([
      "appstream", "cassandra", "comprehend", "custom-resource", "dynamodb", "ec2", "ecs",
      "elasticache", "elasticmapreduce", "kafka", "lambda", "neptune", "rds", "sagemaker", "workspaces",
    ], var.target.service_namespace)
    error_message = "target.service_namespace \"${var.target.service_namespace}\" is not allowed. Allowed values: appstream, cassandra, comprehend, custom-resource, dynamodb, ec2, ecs, elasticache, elasticmapreduce, kafka, lambda, neptune, rds, sagemaker, workspaces."
  }

  # V2. ScalableDimension valid values per namespace, Application Auto Scaling API reference (RegisterScalableTarget).
  validation {
    condition = contains(lookup({
      appstream        = ["appstream:fleet:DesiredCapacity"]
      cassandra        = ["cassandra:table:ReadCapacityUnits", "cassandra:table:WriteCapacityUnits"]
      comprehend       = ["comprehend:document-classifier-endpoint:DesiredInferenceUnits", "comprehend:entity-recognizer-endpoint:DesiredInferenceUnits"]
      custom-resource  = ["custom-resource:ResourceType:Property"]
      dynamodb         = ["dynamodb:table:ReadCapacityUnits", "dynamodb:table:WriteCapacityUnits", "dynamodb:index:ReadCapacityUnits", "dynamodb:index:WriteCapacityUnits"]
      ec2              = ["ec2:spot-fleet-request:TargetCapacity"]
      ecs              = ["ecs:service:DesiredCount"]
      elasticache      = ["elasticache:cache-cluster:Nodes", "elasticache:replication-group:NodeGroups", "elasticache:replication-group:Replicas"]
      elasticmapreduce = ["elasticmapreduce:instancegroup:InstanceCount"]
      kafka            = ["kafka:broker-storage:VolumeSize"]
      lambda           = ["lambda:function:ProvisionedConcurrency"]
      neptune          = ["neptune:cluster:ReadReplicaCount"]
      rds              = ["rds:cluster:ReadReplicaCount"]
      sagemaker        = ["sagemaker:variant:DesiredInstanceCount", "sagemaker:variant:DesiredProvisionedConcurrency", "sagemaker:inference-component:DesiredCopyCount"]
      workspaces       = ["workspaces:workspacespool:DesiredUserSessions"]
    }, var.target.service_namespace, []), var.target.scalable_dimension)
    error_message = "target.scalable_dimension \"${var.target.scalable_dimension}\" is not a dimension of target.service_namespace \"${var.target.service_namespace}\". The dimension must start with \"${var.target.service_namespace}:\" and be one listed for that namespace in the Application Auto Scaling API reference (RegisterScalableTarget), for example ecs:service:DesiredCount, dynamodb:table:ReadCapacityUnits, lambda:function:ProvisionedConcurrency."
  }

  # V3. ResourceId is 1 to 1600 characters (RegisterScalableTarget).
  validation {
    condition     = length(var.target.resource_id) >= 1 && length(var.target.resource_id) <= 1600 && trimspace(var.target.resource_id) == var.target.resource_id
    error_message = "target.resource_id has ${length(var.target.resource_id)} characters. It must be 1 to 1600 characters with no leading or trailing space."
  }

  # V4.
  validation {
    condition     = var.target.min_capacity >= 0 && floor(var.target.min_capacity) == var.target.min_capacity
    error_message = "target.min_capacity ${var.target.min_capacity} must be a whole number >= 0."
  }

  # V5.
  validation {
    condition     = var.target.max_capacity >= 1 && floor(var.target.max_capacity) == var.target.max_capacity && var.target.max_capacity >= var.target.min_capacity
    error_message = "target.max_capacity ${var.target.max_capacity} must be a whole number >= 1 and >= target.min_capacity ${var.target.min_capacity}."
  }

  # V6.
  validation {
    condition     = var.target.role_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.target.role_arn))
    error_message = "target.role_arn \"${coalesce(var.target.role_arn, "null")}\" must be null (service-linked role) or an IAM role ARN (arn:<partition>:iam::<account-id>:role/<name>)."
  }

  # V6a. Amazon EMR has no Application Auto Scaling service-linked role, so RegisterScalableTarget
  # needs RoleARN for elasticmapreduce; without it the target fails only at apply.
  validation {
    condition     = var.target.service_namespace != "elasticmapreduce" || var.target.role_arn != null
    error_message = "target.role_arn is null but target.service_namespace is \"elasticmapreduce\". Amazon EMR has no service-linked role for Application Auto Scaling: set target.role_arn to a role Application Auto Scaling can assume (for example EMR_AutoScaling_DefaultRole)."
  }
}

variable "policies" {
  description = "Scaling policies on the target, keyed by a stable key. Each policy is named <application>-<environment>-<name>-<key>. policy_type is TargetTrackingScaling (default) or StepScaling; set exactly the configuration object that matches it. Renaming a key recreates that policy."
  type = map(object({
    policy_type = optional(string, "TargetTrackingScaling")
    target_tracking_scaling_policy_configuration = optional(object({
      target_value       = number
      disable_scale_in   = optional(bool, false)
      scale_in_cooldown  = optional(number, null)
      scale_out_cooldown = optional(number, null)
      predefined_metric_specification = optional(object({
        predefined_metric_type = string
        resource_label         = optional(string, null)
      }), null)
      customized_metric_specification = optional(object({
        metric_name = optional(string, null)
        namespace   = optional(string, null)
        statistic   = optional(string, null)
        unit        = optional(string, null)
        dimensions  = optional(map(string), {})
        metrics = optional(list(object({
          id          = string
          expression  = optional(string, null)
          label       = optional(string, null)
          return_data = optional(bool, null)
          metric_stat = optional(object({
            stat = string
            unit = optional(string, null)
            metric = object({
              metric_name = string
              namespace   = string
              dimensions  = optional(map(string), {})
            })
          }), null)
        })), [])
      }), null)
    }), null)
    step_scaling_policy_configuration = optional(object({
      adjustment_type          = string
      cooldown                 = optional(number, null)
      metric_aggregation_type  = optional(string, null)
      min_adjustment_magnitude = optional(number, null)
      step_adjustments = list(object({
        scaling_adjustment          = number
        metric_interval_lower_bound = optional(number, null)
        metric_interval_upper_bound = optional(number, null)
      }))
    }), null)
  }))
  default  = {}
  nullable = false

  # V7. PolicyName is at most 256 characters (PutScalingPolicy); the module keeps the rendered name at 255 or fewer.
  validation {
    condition = alltrue([
      for key in keys(var.policies) :
      can(regex("^[A-Za-z0-9_-]{1,200}$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 255
    ])
    error_message = "policies keys [${join(", ", [for key in keys(var.policies) : key if !(can(regex("^[A-Za-z0-9_-]{1,200}$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 255)])}] must be 1 to 200 letters, digits, underscores or hyphens, and the policy name <application>-<environment>-<name>-<key> must be at most 255 characters."
  }

  # V8. PredictiveScaling is not supported by this module.
  validation {
    condition     = alltrue([for key, policy in var.policies : contains(["StepScaling", "TargetTrackingScaling"], policy.policy_type)])
    error_message = "policies [${join(", ", [for key, policy in var.policies : "${key}=${policy.policy_type}" if !contains(["StepScaling", "TargetTrackingScaling"], policy.policy_type)])}] have a policy_type that is not allowed. Allowed values: StepScaling, TargetTrackingScaling."
  }

  # V8a. Policy type support per namespace (PutScalingPolicy, PolicyType): StepScaling is not supported
  # for dynamodb, comprehend, lambda, cassandra, kafka, elasticache or neptune; TargetTrackingScaling is
  # not supported for elasticmapreduce.
  validation {
    condition = alltrue([
      for key, policy in var.policies :
      policy.policy_type == "StepScaling" ? !contains(["cassandra", "comprehend", "dynamodb", "elasticache", "kafka", "lambda", "neptune"], var.target.service_namespace) : (policy.policy_type == "TargetTrackingScaling" ? var.target.service_namespace != "elasticmapreduce" : true)
    ])
    error_message = "policies [${join(", ", [for key, policy in var.policies : "${key}=${policy.policy_type}" if(policy.policy_type == "StepScaling" ? contains(["cassandra", "comprehend", "dynamodb", "elasticache", "kafka", "lambda", "neptune"], var.target.service_namespace) : (policy.policy_type == "TargetTrackingScaling" ? var.target.service_namespace == "elasticmapreduce" : false))])}] are not supported for target.service_namespace \"${var.target.service_namespace}\". StepScaling is not supported for cassandra, comprehend, dynamodb, elasticache, kafka, lambda and neptune; TargetTrackingScaling is not supported for elasticmapreduce."
  }

  # V9. Exactly the configuration object that matches policy_type is set.
  validation {
    condition = alltrue([
      for key, policy in var.policies :
      policy.policy_type == "StepScaling" ? (policy.step_scaling_policy_configuration != null && policy.target_tracking_scaling_policy_configuration == null) : (policy.target_tracking_scaling_policy_configuration != null && policy.step_scaling_policy_configuration == null)
    ])
    error_message = "policies [${join(", ", [for key, policy in var.policies : key if !(policy.policy_type == "StepScaling" ? (policy.step_scaling_policy_configuration != null && policy.target_tracking_scaling_policy_configuration == null) : (policy.target_tracking_scaling_policy_configuration != null && policy.step_scaling_policy_configuration == null))])}] must set exactly one configuration: target_tracking_scaling_policy_configuration for TargetTrackingScaling, step_scaling_policy_configuration for StepScaling."
  }

  # V10.
  validation {
    condition = alltrue([
      for key, policy in var.policies :
      policy.target_tracking_scaling_policy_configuration == null ? true : (
        policy.target_tracking_scaling_policy_configuration.target_value > 0 &&
        coalesce(policy.target_tracking_scaling_policy_configuration.scale_in_cooldown, 0) >= 0 &&
        coalesce(policy.target_tracking_scaling_policy_configuration.scale_out_cooldown, 0) >= 0
      )
    ])
    error_message = "policies [${join(", ", [for key, policy in var.policies : key if(policy.target_tracking_scaling_policy_configuration == null ? false : !(policy.target_tracking_scaling_policy_configuration.target_value > 0 && coalesce(policy.target_tracking_scaling_policy_configuration.scale_in_cooldown, 0) >= 0 && coalesce(policy.target_tracking_scaling_policy_configuration.scale_out_cooldown, 0) >= 0))])}] need target_value > 0, and scale_in_cooldown and scale_out_cooldown >= 0 when set."
  }

  # V11. resource_label only with ALBRequestCountPerTarget, which applies only to ECS services and Spot
  # Fleets (PredefinedMetricSpecification, API reference). Format app/<lb>/<id>/targetgroup/<tg>/<id>.
  validation {
    condition = alltrue([
      for key, policy in var.policies :
      try(policy.target_tracking_scaling_policy_configuration.predefined_metric_specification, null) == null ? true : (
        policy.target_tracking_scaling_policy_configuration.predefined_metric_specification.predefined_metric_type == "ALBRequestCountPerTarget" ? (
          contains(["ecs", "ec2"], var.target.service_namespace) &&
          can(regex("^app/[^/]+/[^/]+/targetgroup/[^/]+/[^/]+$", policy.target_tracking_scaling_policy_configuration.predefined_metric_specification.resource_label))
        ) : policy.target_tracking_scaling_policy_configuration.predefined_metric_specification.resource_label == null
      )
    ])
    error_message = "policies [${join(", ", [for key, policy in var.policies : key if(try(policy.target_tracking_scaling_policy_configuration.predefined_metric_specification, null) == null ? false : !(policy.target_tracking_scaling_policy_configuration.predefined_metric_specification.predefined_metric_type == "ALBRequestCountPerTarget" ? (contains(["ecs", "ec2"], var.target.service_namespace) && can(regex("^app/[^/]+/[^/]+/targetgroup/[^/]+/[^/]+$", policy.target_tracking_scaling_policy_configuration.predefined_metric_specification.resource_label))) : policy.target_tracking_scaling_policy_configuration.predefined_metric_specification.resource_label == null))])}]: resource_label is required with predefined_metric_type ALBRequestCountPerTarget (format app/<lb-name>/<lb-id>/targetgroup/<tg-name>/<tg-id>) and not allowed with any other type. ALBRequestCountPerTarget applies only to target.service_namespace ecs or ec2 (given \"${var.target.service_namespace}\")."
  }

  # V11a. A target tracking policy uses exactly one metric source. A customized metric is either a
  # single metric (metric_name, namespace, statistic) or metric math (metrics), not both.
  validation {
    condition = alltrue([
      for key, policy in var.policies :
      policy.target_tracking_scaling_policy_configuration == null ? true : (
        (policy.target_tracking_scaling_policy_configuration.predefined_metric_specification == null) != (policy.target_tracking_scaling_policy_configuration.customized_metric_specification == null) &&
        (policy.target_tracking_scaling_policy_configuration.customized_metric_specification == null ? true : (
          length(policy.target_tracking_scaling_policy_configuration.customized_metric_specification.metrics) == 0 ? (
            policy.target_tracking_scaling_policy_configuration.customized_metric_specification.metric_name != null &&
            policy.target_tracking_scaling_policy_configuration.customized_metric_specification.namespace != null &&
            contains(["Average", "Minimum", "Maximum", "SampleCount", "Sum"], coalesce(policy.target_tracking_scaling_policy_configuration.customized_metric_specification.statistic, "none"))
            ) : (
            policy.target_tracking_scaling_policy_configuration.customized_metric_specification.metric_name == null &&
            policy.target_tracking_scaling_policy_configuration.customized_metric_specification.namespace == null &&
            policy.target_tracking_scaling_policy_configuration.customized_metric_specification.statistic == null &&
            length(policy.target_tracking_scaling_policy_configuration.customized_metric_specification.dimensions) == 0
          )
        ))
      )
    ])
    error_message = "policies [${join(", ", [
      for key, policy in var.policies : key
      if policy.target_tracking_scaling_policy_configuration == null ? false : !(
        (policy.target_tracking_scaling_policy_configuration.predefined_metric_specification == null) != (policy.target_tracking_scaling_policy_configuration.customized_metric_specification == null) &&
        (policy.target_tracking_scaling_policy_configuration.customized_metric_specification == null ? true : (
          length(policy.target_tracking_scaling_policy_configuration.customized_metric_specification.metrics) == 0 ? (
            policy.target_tracking_scaling_policy_configuration.customized_metric_specification.metric_name != null &&
            policy.target_tracking_scaling_policy_configuration.customized_metric_specification.namespace != null &&
            contains(["Average", "Minimum", "Maximum", "SampleCount", "Sum"], coalesce(policy.target_tracking_scaling_policy_configuration.customized_metric_specification.statistic, "none"))
            ) : (
            policy.target_tracking_scaling_policy_configuration.customized_metric_specification.metric_name == null &&
            policy.target_tracking_scaling_policy_configuration.customized_metric_specification.namespace == null &&
            policy.target_tracking_scaling_policy_configuration.customized_metric_specification.statistic == null &&
            length(policy.target_tracking_scaling_policy_configuration.customized_metric_specification.dimensions) == 0
          )
        ))
      )
    ])}] (target tracking): each must set exactly one of predefined_metric_specification and customized_metric_specification. A customized metric sets either metric_name, namespace and statistic (Average, Minimum, Maximum, SampleCount or Sum), or a non-empty metrics list with no metric_name, namespace, statistic or dimensions."
  }

  # V12. Step adjustments (provider argument reference).
  validation {
    condition = alltrue([
      for key, policy in var.policies :
      policy.step_scaling_policy_configuration == null ? true : (
        length(policy.step_scaling_policy_configuration.step_adjustments) >= 1 &&
        alltrue([
          for step in policy.step_scaling_policy_configuration.step_adjustments :
          (step.metric_interval_lower_bound == null || step.metric_interval_upper_bound == null) ? true : step.metric_interval_upper_bound > step.metric_interval_lower_bound
        ])
      )
    ])
    error_message = "policies [${join(", ", [for key, policy in var.policies : key if(policy.step_scaling_policy_configuration == null ? false : !(length(policy.step_scaling_policy_configuration.step_adjustments) >= 1 && alltrue([for step in policy.step_scaling_policy_configuration.step_adjustments : (step.metric_interval_lower_bound == null || step.metric_interval_upper_bound == null) ? true : step.metric_interval_upper_bound > step.metric_interval_lower_bound])))])}] need at least one step_adjustments entry, and metric_interval_upper_bound > metric_interval_lower_bound where both are set."
  }

  # V12a. Step scaling enums and ranges (StepScalingPolicyConfiguration, API reference):
  # MinAdjustmentMagnitude applies only to PercentChangeInCapacity.
  validation {
    condition = alltrue([
      for key, policy in var.policies :
      policy.step_scaling_policy_configuration == null ? true : (
        contains(["ChangeInCapacity", "ExactCapacity", "PercentChangeInCapacity"], policy.step_scaling_policy_configuration.adjustment_type) &&
        contains(["Average", "Minimum", "Maximum"], coalesce(policy.step_scaling_policy_configuration.metric_aggregation_type, "Average")) &&
        coalesce(policy.step_scaling_policy_configuration.cooldown, 0) >= 0 &&
        (policy.step_scaling_policy_configuration.min_adjustment_magnitude == null ? true : (
          policy.step_scaling_policy_configuration.adjustment_type == "PercentChangeInCapacity" &&
          policy.step_scaling_policy_configuration.min_adjustment_magnitude >= 1
        ))
      )
    ])
    error_message = "policies [${join(", ", [
      for key, policy in var.policies : key
      if policy.step_scaling_policy_configuration == null ? false : !(
        contains(["ChangeInCapacity", "ExactCapacity", "PercentChangeInCapacity"], policy.step_scaling_policy_configuration.adjustment_type) &&
        contains(["Average", "Minimum", "Maximum"], coalesce(policy.step_scaling_policy_configuration.metric_aggregation_type, "Average")) &&
        coalesce(policy.step_scaling_policy_configuration.cooldown, 0) >= 0 &&
        (policy.step_scaling_policy_configuration.min_adjustment_magnitude == null ? true : (
          policy.step_scaling_policy_configuration.adjustment_type == "PercentChangeInCapacity" &&
          policy.step_scaling_policy_configuration.min_adjustment_magnitude >= 1
        ))
      )
    ])}] (step scaling): adjustment_type must be ChangeInCapacity, ExactCapacity or PercentChangeInCapacity; metric_aggregation_type must be Average, Minimum or Maximum when set; cooldown must be >= 0 when set; min_adjustment_magnitude must be >= 1 and is allowed only with PercentChangeInCapacity."
  }
}

variable "scheduled_actions" {
  description = "Scheduled actions on the target, keyed by action name (the key is the scheduled action name). schedule is at(...), rate(...) or cron(...). Set min_capacity, max_capacity or both, as whole numbers. start_time and end_time are RFC 3339."
  type = map(object({
    schedule     = string
    timezone     = optional(string, null)
    start_time   = optional(string, null)
    end_time     = optional(string, null)
    min_capacity = optional(number, null)
    max_capacity = optional(number, null)
  }))
  default  = {}
  nullable = false

  # V13. ScheduledActionName is 1 to 256 characters (PutScheduledAction).
  validation {
    condition     = alltrue([for key in keys(var.scheduled_actions) : can(regex("^[A-Za-z0-9_-]{1,256}$", key))])
    error_message = "scheduled_actions keys [${join(", ", [for key in keys(var.scheduled_actions) : key if !can(regex("^[A-Za-z0-9_-]{1,256}$", key))])}] must be 1 to 256 letters, digits, underscores or hyphens."
  }

  # V14.
  validation {
    condition     = alltrue([for key, action in var.scheduled_actions : can(regex("^(at|rate|cron)\\(.+\\)$", action.schedule)) && length(action.schedule) <= 1600])
    error_message = "scheduled_actions [${join(", ", [for key, action in var.scheduled_actions : key if !(can(regex("^(at|rate|cron)\\(.+\\)$", action.schedule)) && length(action.schedule) <= 1600)])}] need a schedule of the form at(yyyy-mm-ddThh:mm:ss), rate(<value> <unit>) or cron(<fields>), at most 1600 characters."
  }

  # V15. timezone applies only to at and cron expressions (PutScheduledAction).
  validation {
    condition     = alltrue([for key, action in var.scheduled_actions : action.timezone == null ? true : can(regex("^(at|cron)\\(", action.schedule))])
    error_message = "scheduled_actions [${join(", ", [for key, action in var.scheduled_actions : key if(action.timezone == null ? false : !can(regex("^(at|cron)\\(", action.schedule)))])}] set timezone on a schedule that is not at(...) or cron(...). timezone applies only to at and cron schedules."
  }

  # V16. Capacities are whole numbers, as on the target (V4, V5).
  validation {
    condition = alltrue([
      for key, action in var.scheduled_actions :
      (action.min_capacity != null || action.max_capacity != null) &&
      (action.min_capacity == null ? true : action.min_capacity >= 0 && floor(action.min_capacity) == action.min_capacity) &&
      (action.max_capacity == null ? true : action.max_capacity >= 0 && floor(action.max_capacity) == action.max_capacity) &&
      ((action.min_capacity == null || action.max_capacity == null) ? true : action.max_capacity >= action.min_capacity)
    ])
    error_message = "scheduled_actions [${join(", ", [for key, action in var.scheduled_actions : key if !((action.min_capacity != null || action.max_capacity != null) && (action.min_capacity == null ? true : action.min_capacity >= 0 && floor(action.min_capacity) == action.min_capacity) && (action.max_capacity == null ? true : action.max_capacity >= 0 && floor(action.max_capacity) == action.max_capacity) && ((action.min_capacity == null || action.max_capacity == null) ? true : action.max_capacity >= action.min_capacity))])}] must set min_capacity, max_capacity or both, each a whole number >= 0, with max_capacity >= min_capacity when both are set."
  }

  # V17.
  validation {
    condition = alltrue([
      for key, action in var.scheduled_actions :
      try(
        (action.start_time == null ? true : can(timeadd(action.start_time, "0s"))) &&
        (action.end_time == null ? true : can(timeadd(action.end_time, "0s"))) &&
        ((action.start_time == null || action.end_time == null) ? true : timecmp(action.start_time, action.end_time) < 0),
        false
      )
    ])
    error_message = "scheduled_actions [${join(", ", [for key, action in var.scheduled_actions : key if !try((action.start_time == null ? true : can(timeadd(action.start_time, "0s"))) && (action.end_time == null ? true : can(timeadd(action.end_time, "0s"))) && ((action.start_time == null || action.end_time == null) ? true : timecmp(action.start_time, action.end_time) < 0), false)])}] need start_time and end_time in RFC 3339 format (for example 2027-01-01T00:00:00Z), with start_time before end_time when both are set."
  }
}
