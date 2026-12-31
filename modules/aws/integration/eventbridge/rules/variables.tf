variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces everything here."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces everything here."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change replaces everything here."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 62
    error_message = "The name <application>-<environment>-<name> must be at most 62 characters: a rule name has 64, and the label is added. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the rules, the classic bus, the roles, the log group and the alarms. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "encryption" {
  description = "Encryption of the classic bus, its rules and logs, and of the archives: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. There is no off. The default bus itself is not changed here."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key when there is a classic_bus or an archive, and not allowed otherwise, because rules on a bus that exists already use the key of that bus."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key" && (var.classic_bus != null || length(var.archives) > 0)) == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key and there is a classic_bus or an archive to encrypt. Got encryption \"${var.encryption}\", ${var.classic_bus == null ? "no classic_bus" : "a classic_bus"}, ${length(var.archives)} archives and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "bus_name" {
  description = "Bus that exists already and gets the rules and archives: default (the bus with the events of AWS services) or the name of a classic or partner bus. Use classic_bus to create one. A change replaces all rules."
  type        = string
  default     = "default"
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9/_.-]{1,256}$", var.bus_name))
    error_message = "bus_name must be the name of an event bus, not an ARN: 1 to 256 letters, digits and / _ . -. Got \"${var.bus_name}\"."
  }

  validation {
    condition     = var.classic_bus == null || var.bus_name == "default"
    error_message = "bus_name is for a bus that exists already. Leave it out with classic_bus. Got \"${var.bus_name}\"."
  }
}

variable "classic_bus" {
  description = "Creates a bus of the classic kind for your own events, off by default. New apps should use integration/eventbridge/event-bus. dead_letter_queue = { arn } keeps events that could not be encrypted. partner_event_source connects a SaaS partner, and is then also the name of the bus. A removed classic_bus deletes the bus and all its rules."
  type = object({
    description          = optional(string, null)
    dead_letter_queue    = optional(object({ arn = string }), null)
    partner_event_source = optional(string, null)
  })
  default = null

  validation {
    condition     = length(coalesce(try(var.classic_bus.description, null), "-")) <= 512
    error_message = "classic_bus.description must be at most 512 characters."
  }

  validation {
    condition     = try(var.classic_bus.dead_letter_queue, null) == null || (var.encryption == "customer_key" && can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}$", var.classic_bus.dead_letter_queue.arn)))
    error_message = "classic_bus.dead_letter_queue.arn must be the ARN of a standard SQS queue, not FIFO, and needs encryption customer_key: AWS sends only events there that your key could not encrypt."
  }

  validation {
    condition     = try(var.classic_bus.partner_event_source, null) == null || can(regex("^aws[.]partner(/[A-Za-z0-9_.-]+){2,}$", var.classic_bus.partner_event_source))
    error_message = "classic_bus.partner_event_source must be the name that the partner gave you, such as aws.partner/example.com/12345. Got \"${try(coalesce(var.classic_bus.partner_event_source, "null"), "null")}\"."
  }
}

variable "publishers" {
  description = "Who outside this account may send events to the classic_bus, by your own label of letters and digits, off by default. Either arn, the IAM ARN of an account (:root), role or user, or organization_id for every account of your organization. sources allows only events with these source names."
  type = map(object({
    arn             = optional(string, null)
    organization_id = optional(string, null)
    sources         = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.publishers) == 0 || var.classic_bus != null
    error_message = "publishers need a classic_bus: the module never changes the policy of a bus that it did not create."
  }

  validation {
    condition     = alltrue([for label, publisher in var.publishers : publisher != null && can(regex("^[A-Za-z0-9]{1,64}$", label))])
    error_message = "publishers need labels of 1 to 64 letters and digits, and no null. Got ${join(", ", keys(var.publishers))}."
  }

  validation {
    condition     = alltrue([for publisher in values(var.publishers) : try((publisher.arn == null) != (publisher.organization_id == null), true)])
    error_message = "publishers[*] need exactly one of arn and organization_id. Wrong: ${join(", ", [for label, publisher in var.publishers : label if !try((publisher.arn == null) != (publisher.organization_id == null), true)])}."
  }

  validation {
    condition     = alltrue([for publisher in values(var.publishers) : try(publisher.arn, null) == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", publisher.arn))])
    error_message = "publishers[*].arn must be the IAM ARN of an account (:root), role or user. * is not accepted. Wrong: ${join(", ", [for label, publisher in var.publishers : label if !(try(publisher.arn, null) == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|(role|user)/[A-Za-z0-9+=,.@_/-]+)$", publisher.arn)))])}."
  }

  validation {
    condition     = alltrue([for publisher in values(var.publishers) : try(publisher.organization_id, null) == null || can(regex("^o-[a-z0-9]{10,32}$", publisher.organization_id))])
    error_message = "publishers[*].organization_id must look like o-a1b2c3d4e5. Got ${jsonencode({ for label, publisher in var.publishers : label => try(publisher.organization_id, null) })}."
  }

  validation {
    condition     = alltrue([for publisher in values(var.publishers) : try(alltrue([for source in publisher.sources : length(source) > 0 && !startswith(source, "aws.")]), publisher == null)])
    error_message = "publishers[*].sources must be names of your own apps. AWS lets nobody send events with a source that starts with aws. Got ${jsonencode({ for label, publisher in var.publishers : label => try(publisher.sources, null) })}."
  }
}

variable "archives" {
  description = "Copies of the events of this bus, so that you can send them again, by your own label. Off by default: AWS bills what is stored. pattern keeps only matching events. retention_days is 7 by default, and 0 keeps them forever. A change from days back to 0 needs an AWS CLI command, see the README. A new label or bus makes a new, empty archive."
  type = map(object({
    description    = optional(string, null)
    pattern        = optional(string, null)
    retention_days = optional(number, 7)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, archive in var.archives : archive != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-${label}") <= 48])
    error_message = "archives must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-<label> is at most 48 characters. Got ${join(", ", keys(var.archives))}."
  }

  validation {
    condition     = alltrue([for archive in values(var.archives) : length(coalesce(try(archive.description, null), "-")) <= 512])
    error_message = "archives[*].description must be at most 512 characters."
  }

  validation {
    condition     = alltrue([for archive in values(var.archives) : try(archive.pattern, null) == null || try(length(keys(jsondecode(archive.pattern))) > 0 && length(archive.pattern) <= 4096, false)])
    error_message = "archives[*].pattern must be an event pattern as JSON, such as jsonencode({ source = [\"shop.orders\"] }), with at most 4096 characters. Wrong: ${join(", ", [for label, archive in var.archives : label if !(try(archive.pattern, null) == null || try(length(keys(jsondecode(archive.pattern))) > 0 && length(archive.pattern) <= 4096, false))])}."
  }

  validation {
    condition     = alltrue([for archive in values(var.archives) : try(archive.retention_days >= 0 && floor(archive.retention_days) == archive.retention_days, archive == null)])
    error_message = "archives[*].retention_days must be a whole number of days, or 0 for forever. Got ${jsonencode({ for label, archive in var.archives : label => try(archive.retention_days, null) })}."
  }
}

variable "global_endpoint" {
  description = "One address for producers that moves to a bus with the same name in another Region when the Route 53 health check fails, off by default. secondary_bus_arn is that bus, health_check_arn your health check. replication = true (default) copies every event to both Regions, which AWS bills, and moves back by itself. managed_policy_arns and permissions_boundary_arn extend the role for it, or role = { arn } uses your own."
  type = object({
    secondary_bus_arn        = string
    health_check_arn         = string
    description              = optional(string, null)
    replication              = optional(bool, true)
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default = null

  validation {
    condition     = var.global_endpoint == null || can(regex("^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:event-bus/[A-Za-z0-9/_.-]+$", var.global_endpoint.secondary_bus_arn))
    error_message = "global_endpoint.secondary_bus_arn must be the ARN of a default or classic event bus (:event-bus/). A new custom event bus (:event-busv2/) cannot have a global endpoint."
  }

  validation {
    condition     = var.global_endpoint == null || can(regex("^arn:aws[a-z-]*:route53:::healthcheck/[a-z0-9-]+$", var.global_endpoint.health_check_arn))
    error_message = "global_endpoint.health_check_arn must be the ARN of a Route 53 health check, such as arn:aws:route53:::healthcheck/<ID>."
  }

  validation {
    condition     = length(coalesce(try(var.global_endpoint.description, null), "-")) <= 512
    error_message = "global_endpoint.description must be at most 512 characters."
  }

  validation {
    condition     = try(var.global_endpoint.role, null) == null || (can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.global_endpoint.role.arn)) && try(length(var.global_endpoint.managed_policy_arns) == 0 && var.global_endpoint.permissions_boundary_arn == null, false))
    error_message = "global_endpoint.role.arn must be the ARN of an IAM role, without managed_policy_arns and permissions_boundary_arn, which are only for the role that the module creates."
  }
}

variable "api_destinations" {
  description = "HTTPS addresses outside AWS that a target of type api-destination can call, by your own label. connection_arn is an EventBridge connection that you made by hand, with the login: the module never sees it. method is POST by default. calls_per_second is 300 by default. * in url takes path_values of the target."
  type = map(object({
    connection_arn   = string
    url              = string
    method           = optional(string, "POST")
    calls_per_second = optional(number, 300)
    description      = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, destination in var.api_destinations : destination != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-${label}") <= 64])
    error_message = "api_destinations must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-<label> is at most 64 characters. Got ${join(", ", keys(var.api_destinations))}."
  }

  validation {
    condition     = alltrue([for destination in values(var.api_destinations) : destination == null || can(regex("^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:connection/[A-Za-z0-9_.-]+/[0-9a-f-]+$", destination.connection_arn))])
    error_message = "api_destinations[*].connection_arn must be the ARN of an EventBridge connection, such as arn:aws:events:<region>:<account>:connection/<name>/<ID>."
  }

  validation {
    condition     = alltrue([for destination in values(var.api_destinations) : destination == null || can(regex("^https://[^@ ]+$", destination.url)) && try(length(destination.url) <= 2048, false)])
    error_message = "api_destinations[*].url must start with https://, without a user or password, and have at most 2048 characters. Wrong: ${join(", ", [for label, destination in var.api_destinations : label if !(destination == null || can(regex("^https://[^@ ]+$", destination.url)) && try(length(destination.url) <= 2048, false))])}."
  }

  validation {
    condition     = alltrue([for destination in values(var.api_destinations) : destination == null || try(contains(["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"], destination.method), false)])
    error_message = "api_destinations[*].method must be DELETE, GET, HEAD, OPTIONS, PATCH, POST or PUT. Got ${jsonencode({ for label, destination in var.api_destinations : label => try(destination.method, null) })}."
  }

  validation {
    condition     = alltrue([for destination in values(var.api_destinations) : destination == null || try(destination.calls_per_second >= 1 && floor(destination.calls_per_second) == destination.calls_per_second, false)])
    error_message = "api_destinations[*].calls_per_second must be a whole number from 1. Got ${jsonencode({ for label, destination in var.api_destinations : label => try(destination.calls_per_second, null) })}."
  }

  validation {
    condition     = alltrue([for destination in values(var.api_destinations) : length(coalesce(try(destination.description, null), "-")) <= 512])
    error_message = "api_destinations[*].description must be at most 512 characters."
  }
}

variable "rules" {
  description = "Rules by your own label. pattern is an event pattern as JSON, from jsonencode({...}). targets, by label, are 0 to 5 receivers with type and arn, or api_destination for a label of api_destinations. Schedules are not accepted: use integration/eventbridge/scheduler. See the README for the fields of each type of target."
  type = map(object({
    pattern          = optional(string, null)
    description      = optional(string, null)
    enabled          = optional(bool, true)
    read_only_events = optional(bool, false)
    targets = optional(map(object({
      type            = string
      arn             = optional(string, null)
      api_destination = optional(string, null)
      use_role        = optional(bool, false)
      kms_key_arn     = optional(string, null)
      pass_role_arns  = optional(list(string), [])
      input           = optional(string, null)
      input_path      = optional(string, null)
      input_transformer = optional(object({
        paths    = optional(map(string), {})
        template = string
      }), null)
      retry = optional(object({
        max_age_seconds = optional(number, 86400)
        max_attempts    = optional(number, 185)
      }), {})
      dead_letter_queue = optional(object({ arn = string }), null)
      sqs               = optional(object({ message_group_id = string }), null)
      kinesis           = optional(object({ partition_key_path = string }), null)
      http = optional(object({
        headers     = optional(map(string), {})
        path_values = optional(list(string), [])
        query       = optional(map(string), {})
      }), null)
      batch = optional(object({
        job_definition_arn = string
        job_name           = string
        array_size         = optional(number, null)
        attempts           = optional(number, null)
      }), null)
      ecs = optional(object({
        task_definition_arn = string
        task_count          = optional(number, 1)
        launch_type         = optional(string, null)
        platform_version    = optional(string, null)
        capacity_providers = optional(map(object({
          weight = optional(number, 1)
          base   = optional(number, 0)
        })), {})
        network = optional(object({
          subnet_ids         = list(string)
          security_group_ids = optional(list(string), [])
          assign_public_ip   = optional(bool, false)
        }), null)
        group                 = optional(string, null)
        tags                  = optional(map(string), {})
        propagate_tags        = optional(bool, false)
        managed_tags          = optional(bool, false)
        execute_command       = optional(bool, false)
        placement_constraints = optional(list(object({ type = string, expression = optional(string, null) })), [])
        placement_strategies  = optional(list(object({ type = string, field = optional(string, null) })), [])
      }), null)
      run_command = optional(object({
        instance_ids  = optional(list(string), [])
        instance_tags = optional(map(list(string)), {})
      }), null)
      redshift = optional(object({
        database   = string
        sql        = string
        db_user    = optional(string, null)
        secret_arn = optional(string, null)
        send_event = optional(bool, false)
      }), null)
      sagemaker = optional(object({ parameters = map(string) }), null)
      appsync   = optional(object({ api_arn = string, mutation = string }), null)
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, rule in var.rules : rule != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-${label}") <= 64])
    error_message = "rules must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-<label> is at most 64 characters. Got ${join(", ", keys(var.rules))}."
  }

  validation {
    condition     = alltrue([for rule in values(var.rules) : rule == null || try(length(keys(jsondecode(rule.pattern))) > 0 && length(rule.pattern) <= 4096, false)])
    error_message = "rules[*].pattern is needed, as JSON such as jsonencode({ source = [\"aws.ec2\"] }), with at most 4096 characters. rate(), cron() and schedule_expression are not accepted: scheduled rules are legacy, use integration/eventbridge/scheduler. Wrong: ${join(", ", [for label, rule in var.rules : label if !(rule == null || try(length(keys(jsondecode(rule.pattern))) > 0 && length(rule.pattern) <= 4096, false))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.rules) : try(length(setsubtract(keys(jsondecode(rule.pattern)), ["$or", "account", "detail", "detail-type", "id", "region", "replay-name", "resources", "source", "time", "version"])) == 0, true)])
    error_message = "rules[*].pattern can have these fields at the top: source, detail-type, detail, account, region, resources, time, id, version, replay-name and $or. Fields of the event itself go into detail. Wrong: ${join(", ", flatten([for label, rule in var.rules : [for field in try(setsubtract(keys(jsondecode(rule.pattern)), ["$or", "account", "detail", "detail-type", "id", "region", "replay-name", "resources", "source", "time", "version"]), []) : "${label}: ${field}"]]))}."
  }

  validation {
    condition     = alltrue([for rule in values(var.rules) : length(coalesce(try(rule.description, null), "-")) <= 512])
    error_message = "rules[*].description must be at most 512 characters."
  }

  validation {
    condition     = !anytrue([for rule in values(var.rules) : try(rule.read_only_events, false)]) || (!startswith(var.bus_name, "aws.partner/") && try(var.classic_bus.partner_event_source, null) == null)
    error_message = "rules[*].read_only_events works on the default bus and on classic buses, not on the bus of a partner."
  }

  validation {
    condition     = alltrue([for rule in values(var.rules) : rule == null || try(length(rule.targets) <= 5 && alltrue([for label, target in rule.targets : target != null && can(regex("^[a-z][a-z0-9-]{0,63}$", label))]), false)])
    error_message = "rules[*].targets take at most 5 entries (AWS does not raise this), without null, and labels of 1 to 64 lowercase letters, digits and -, that start with a letter. Wrong: ${join(", ", [for label, rule in var.rules : label if !(rule == null || try(length(rule.targets) <= 5 && alltrue([for name, target in rule.targets : target != null && can(regex("^[a-z][a-z0-9-]{0,63}$", name))]), false))])}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(contains(keys(local.target_types), target.type), target == null))]])) == 0
    error_message = "rules[*].targets[*].type must be one of ${join(", ", keys(local.target_types))}. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(contains(keys(local.target_types), target.type), target == null))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try((target.arn == null) != (target.api_destination == null), true) && try(target.api_destination == null || (target.type == "api-destination" && contains(keys(var.api_destinations), target.api_destination)), true))]])) == 0
    error_message = "rules[*].targets[*] need either arn, or api_destination with a label of api_destinations and the type api-destination. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try((target.arn == null) != (target.api_destination == null), true) && try(target.api_destination == null || (target.type == "api-destination" && contains(keys(var.api_destinations), target.api_destination)), true))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.arn, null) == null || can(regex("^arn:aws[a-z-]*:${local.target_types[target.type].arn}$", target.arn)))]])) == 0
    error_message = "rules[*].targets[*].arn does not fit to the type. The README shows the ARN of each type. An SNS topic must be a standard topic. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.arn, null) == null || can(regex("^arn:aws[a-z-]*:${local.target_types[target.type].arn}$", target.arn)))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(length([for value in [target.input, target.input_path, target.input_transformer == null ? null : "set"] : value if value != null]) <= 1, true))]])) == 0
    error_message = "rules[*].targets[*] take at most one of input, input_path and input_transformer. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(length([for value in [target.input, target.input_path, target.input_transformer == null ? null : "set"] : value if value != null]) <= 1, true))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !((try(target.input, null) == null || (can(jsondecode(target.input)) && try(length(target.input) <= 8192, false))) && length(coalesce(try(target.input_path, null), "$")) <= 256 && startswith(coalesce(try(target.input_path, null), "$"), "$"))]])) == 0
    error_message = "rules[*].targets[*].input must be JSON with at most 8192 characters: write a text as jsonencode(\"text\"). input_path must start with $ and have at most 256 characters. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !((try(target.input, null) == null || (can(jsondecode(target.input)) && try(length(target.input) <= 8192, false))) && length(coalesce(try(target.input_path, null), "$")) <= 256 && startswith(coalesce(try(target.input_path, null), "$"), "$"))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.input_transformer, null) == null || try(length(target.input_transformer.template) >= 1 && length(target.input_transformer.template) <= 8192 && length(target.input_transformer.paths) <= 100 && alltrue([for name, path in target.input_transformer.paths : can(regex("^[A-Za-z0-9_-]{1,256}$", name)) && !startswith(lower(name), "aws") && startswith(path, "$") && length(path) <= 256]), false))]])) == 0
    error_message = "rules[*].targets[*].input_transformer needs a template of 1 to 8192 characters and at most 100 paths. Names of paths have letters, digits, _ and -, and must not start with AWS. Paths start with $. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.input_transformer, null) == null || try(length(target.input_transformer.template) >= 1 && length(target.input_transformer.template) <= 8192 && length(target.input_transformer.paths) <= 100 && alltrue([for name, path in target.input_transformer.paths : can(regex("^[A-Za-z0-9_-]{1,256}$", name)) && !startswith(lower(name), "aws") && startswith(path, "$") && length(path) <= 256]), false))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.type != "log-group" || (target.input == null && target.input_path == null), true))]])) == 0
    error_message = "rules[*].targets[*] of type log-group take no input and no input_path, only an input_transformer with timestamp and message. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.type != "log-group" || (target.input == null && target.input_path == null), true))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.type != "run-command" || (target.input_path == null && target.input_transformer == null), true))]])) == 0
    error_message = "rules[*].targets[*] of type run-command get the parameters of the document in input, not with input_path or input_transformer. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.type != "run-command" || (target.input_path == null && target.input_transformer == null), true))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.retry.max_age_seconds >= 60 && target.retry.max_age_seconds <= 86400 && floor(target.retry.max_age_seconds) == target.retry.max_age_seconds && target.retry.max_attempts >= 0 && target.retry.max_attempts <= 185 && floor(target.retry.max_attempts) == target.retry.max_attempts, target == null))]])) == 0
    error_message = "rules[*].targets[*].retry takes max_age_seconds from 60 to 86400 and max_attempts from 0 to 185, as whole numbers. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.retry.max_age_seconds >= 60 && target.retry.max_age_seconds <= 86400 && floor(target.retry.max_age_seconds) == target.retry.max_age_seconds && target.retry.max_attempts >= 0 && target.retry.max_attempts <= 185 && floor(target.retry.max_attempts) == target.retry.max_attempts, target == null))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.dead_letter_queue, null) == null || can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}$", target.dead_letter_queue.arn)))]])) == 0
    error_message = "rules[*].targets[*].dead_letter_queue.arn must be the ARN of a standard SQS queue, not FIFO. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.dead_letter_queue, null) == null || can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}$", target.dead_letter_queue.arn)))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(!target.use_role || local.target_types[target.type].role || length(local.target_types[target.type].actions) > 0, true))]])) == 0
    error_message = "rules[*].targets[*].use_role is not possible for a log-group: CloudWatch Logs works only with a policy of the log group. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(!target.use_role || local.target_types[target.type].role || length(local.target_types[target.type].actions) > 0, true))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.kms_key_arn, null) == null || (can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", target.kms_key_arn)) && try(contains(["event-bus", "kinesis", "redshift"], target.type) || (contains(["sns", "sqs"], target.type) && target.use_role), false)))]])) == 0
    error_message = "rules[*].targets[*].kms_key_arn must be the ARN of the KMS key of the target, and is only for kinesis, for a new Custom Event Bus (event-bus), for the secret of redshift, and for sns and sqs with use_role. Without a role, EventBridge itself needs the right in the key policy. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.kms_key_arn, null) == null || (can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", target.kms_key_arn)) && try(contains(["event-bus", "kinesis", "redshift"], target.type) || (contains(["sns", "sqs"], target.type) && target.use_role), false)))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(length(target.pass_role_arns) == 0 || (contains(["ecs", "ssm-automation"], target.type) && alltrue([for arn in target.pass_role_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])), target == null))]])) == 0
    error_message = "rules[*].targets[*].pass_role_arns must be ARNs of IAM roles, and is only for ecs (the roles of the task) and ssm-automation (the role that the document takes on). Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(length(target.pass_role_arns) == 0 || (contains(["ecs", "ssm-automation"], target.type) && alltrue([for arn in target.pass_role_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])), target == null))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(alltrue([for type, settings in { sqs = ["sqs"], kinesis = ["kinesis"], http = ["api-destination", "api-gateway"], batch = ["batch"], ecs = ["ecs"], run_command = ["run-command"], redshift = ["redshift"], sagemaker = ["sagemaker-pipeline"], appsync = ["appsync"] } : try(target[type], null) == null || try(contains(settings, target.type), true)]))]])) == 0
    error_message = "rules[*].targets[*] take only the settings of their own type: sqs, kinesis, http (api-destination and api-gateway), batch, ecs, run_command, redshift, sagemaker (sagemaker-pipeline) and appsync. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(alltrue([for type, settings in { sqs = ["sqs"], kinesis = ["kinesis"], http = ["api-destination", "api-gateway"], batch = ["batch"], ecs = ["ecs"], run_command = ["run-command"], redshift = ["redshift"], sagemaker = ["sagemaker-pipeline"], appsync = ["appsync"] } : try(target[type], null) == null || try(contains(settings, target.type), true)]))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(!contains(["appsync", "batch", "ecs", "redshift", "run-command"], target.type) || target[replace(target.type, "-", "_")] != null, true))]])) == 0
    error_message = "rules[*].targets[*] of type appsync, batch, ecs, redshift and run-command need the settings of the same name. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(!contains(["appsync", "batch", "ecs", "redshift", "run-command"], target.type) || target[replace(target.type, "-", "_")] != null, true))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.sqs, null) == null ? !endswith(try(coalesce(target.arn, "-"), "-"), ".fifo") : can(regex("^[^ ]{1,100}$", target.sqs.message_group_id)))]])) == 0
    error_message = "rules[*].targets[*].sqs.message_group_id has 1 to 100 characters, and a FIFO queue needs it. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.sqs, null) == null ? !endswith(try(coalesce(target.arn, "-"), "-"), ".fifo") : can(regex("^[^ ]{1,100}$", target.sqs.message_group_id)))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.kinesis, null) == null || can(regex("^[$][^ ]{0,255}$", target.kinesis.partition_key_path)))]])) == 0
    error_message = "rules[*].targets[*].kinesis.partition_key_path must be a path into the event, such as $.detail.customer, with at most 256 characters. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.kinesis, null) == null || can(regex("^[$][^ ]{0,255}$", target.kinesis.partition_key_path)))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.http, null) == null || try(alltrue([for name, value in target.http.headers : can(regex("^[0-9A-Za-z!#$%&'*+.^_`|~-]{1,512}$", name)) && length(value) <= 512 && !can(regex("^(x-amz|x-amzn)", lower(name))) && !contains(["authorization", "connection", "content-encoding", "content-length", "host", "max-forwards", "proxy-authorization", "range", "te", "trailer", "transfer-encoding", "upgrade", "user-agent", "via", "www-authenticate", "x-api-key", "x-forwarded-for"], lower(name))]) && alltrue([for name, value in target.http.query : length(name) >= 1 && length(name) <= 512 && length(value) <= 512]) && alltrue([for value in target.http.path_values : length(trimspace(value)) > 0]), false))]])) == 0
    error_message = "rules[*].targets[*].http takes headers and query values of at most 512 characters and path_values that are not empty. AWS sets some headers itself, such as Host. A login such as Authorization or x-api-key belongs into the connection, because it would be in the Terraform state here. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.http, null) == null || try(alltrue([for name, value in target.http.headers : can(regex("^[0-9A-Za-z!#$%&'*+.^_`|~-]{1,512}$", name)) && length(value) <= 512 && !can(regex("^(x-amz|x-amzn)", lower(name))) && !contains(["authorization", "connection", "content-encoding", "content-length", "host", "max-forwards", "proxy-authorization", "range", "te", "trailer", "transfer-encoding", "upgrade", "user-agent", "via", "www-authenticate", "x-api-key", "x-forwarded-for"], lower(name))]) && alltrue([for name, value in target.http.query : length(name) >= 1 && length(name) <= 512 && length(value) <= 512]) && alltrue([for value in target.http.path_values : length(trimspace(value)) > 0]), false))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.batch, null) == null || try(can(regex("^arn:aws[a-z-]*:batch:[a-z0-9-]+:[0-9]{12}:job-definition/[A-Za-z0-9_-]{1,128}(:[0-9]+)?$", target.batch.job_definition_arn)) && can(regex("^[A-Za-z0-9_$.-]{1,128}$", target.batch.job_name)) && (target.batch.array_size == null || try(target.batch.array_size >= 2 && target.batch.array_size <= 10000 && floor(target.batch.array_size) == target.batch.array_size, false)) && (target.batch.attempts == null || try(target.batch.attempts >= 1 && target.batch.attempts <= 10 && floor(target.batch.attempts) == target.batch.attempts, false)), false))]])) == 0
    error_message = "rules[*].targets[*].batch needs the ARN of a job definition and a job_name of 1 to 128 letters, digits, _ and -. array_size is 2 to 10000, attempts 1 to 10. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.batch, null) == null || try(can(regex("^arn:aws[a-z-]*:batch:[a-z0-9-]+:[0-9]{12}:job-definition/[A-Za-z0-9_-]{1,128}(:[0-9]+)?$", target.batch.job_definition_arn)) && can(regex("^[A-Za-z0-9_$.-]{1,128}$", target.batch.job_name)) && (target.batch.array_size == null || try(target.batch.array_size >= 2 && target.batch.array_size <= 10000 && floor(target.batch.array_size) == target.batch.array_size, false)) && (target.batch.attempts == null || try(target.batch.attempts >= 1 && target.batch.attempts <= 10 && floor(target.batch.attempts) == target.batch.attempts, false)), false))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.ecs, null) == null || try(can(regex("^arn:aws[a-z-]*:ecs:[a-z0-9-]+:[0-9]{12}:task-definition/[A-Za-z0-9_-]{1,255}(:[0-9]+)?$", target.ecs.task_definition_arn)) && target.ecs.task_count >= 1 && floor(target.ecs.task_count) == target.ecs.task_count && length(coalesce(target.ecs.group, "-")) <= 255, false))]])) == 0
    error_message = "rules[*].targets[*].ecs needs the ARN of a task definition, with or without a revision, a whole task_count from 1, and a group of at most 255 characters. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.ecs, null) == null || try(can(regex("^arn:aws[a-z-]*:ecs:[a-z0-9-]+:[0-9]{12}:task-definition/[A-Za-z0-9_-]{1,255}(:[0-9]+)?$", target.ecs.task_definition_arn)) && target.ecs.task_count >= 1 && floor(target.ecs.task_count) == target.ecs.task_count && length(coalesce(target.ecs.group, "-")) <= 255, false))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.ecs, null) == null || try((target.ecs.launch_type == null || contains(["EC2", "EXTERNAL", "FARGATE"], coalesce(target.ecs.launch_type, "-"))) && (target.ecs.launch_type == null || length(target.ecs.capacity_providers) == 0) && (target.ecs.launch_type != "FARGATE" || target.ecs.network != null) && length(target.ecs.capacity_providers) <= 6 && alltrue([for provider in values(target.ecs.capacity_providers) : provider.weight >= 0 && provider.weight <= 1000 && provider.base >= 0 && provider.base <= 100000]) && length([for provider in values(target.ecs.capacity_providers) : provider if provider.base > 0]) <= 1, false))]])) == 0
    error_message = "rules[*].targets[*].ecs takes launch_type EC2, EXTERNAL or FARGATE, or at most 6 capacity_providers with weight 0 to 1000 and base 0 to 100000 for one of them, not both. FARGATE needs network. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.ecs, null) == null || try((target.ecs.launch_type == null || contains(["EC2", "EXTERNAL", "FARGATE"], coalesce(target.ecs.launch_type, "-"))) && (target.ecs.launch_type == null || length(target.ecs.capacity_providers) == 0) && (target.ecs.launch_type != "FARGATE" || target.ecs.network != null) && length(target.ecs.capacity_providers) <= 6 && alltrue([for provider in values(target.ecs.capacity_providers) : provider.weight >= 0 && provider.weight <= 1000 && provider.base >= 0 && provider.base <= 100000]) && length([for provider in values(target.ecs.capacity_providers) : provider if provider.base > 0]) <= 1, false))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.ecs.network, null) == null || try(length(target.ecs.network.subnet_ids) >= 1 && length(target.ecs.network.subnet_ids) <= 16 && length(target.ecs.network.security_group_ids) <= 5 && (!target.ecs.network.assign_public_ip || target.ecs.launch_type == "FARGATE"), false))]])) == 0
    error_message = "rules[*].targets[*].ecs.network needs 1 to 16 subnet_ids and at most 5 security_group_ids. assign_public_ip works only with launch_type FARGATE. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.ecs.network, null) == null || try(length(target.ecs.network.subnet_ids) >= 1 && length(target.ecs.network.subnet_ids) <= 16 && length(target.ecs.network.security_group_ids) <= 5 && (!target.ecs.network.assign_public_ip || target.ecs.launch_type == "FARGATE"), false))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.ecs, null) == null || try((target.ecs.platform_version == null || (can(regex("^(LATEST|[0-9]+[.][0-9]+[.][0-9]+)$", target.ecs.platform_version)) && target.ecs.launch_type == "FARGATE")) && length(target.ecs.placement_constraints) <= 10 && length(target.ecs.placement_strategies) <= 5 && alltrue([for constraint in target.ecs.placement_constraints : constraint.type == "memberOf" ? constraint.expression != null : constraint.type == "distinctInstance" && constraint.expression == null]) && alltrue([for strategy in target.ecs.placement_strategies : strategy.type == "random" ? strategy.field == null : contains(["binpack", "spread"], strategy.type) && strategy.field != null]) && (target.ecs.launch_type != "FARGATE" || length(target.ecs.placement_constraints) + length(target.ecs.placement_strategies) == 0), false))]])) == 0
    error_message = "rules[*].targets[*].ecs takes platform_version such as 1.4.0 only with FARGATE. placement_constraints (at most 10: distinctInstance, or memberOf with expression) and placement_strategies (at most 5: random, or binpack and spread with field) do not work with FARGATE. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.ecs, null) == null || try((target.ecs.platform_version == null || (can(regex("^(LATEST|[0-9]+[.][0-9]+[.][0-9]+)$", target.ecs.platform_version)) && target.ecs.launch_type == "FARGATE")) && length(target.ecs.placement_constraints) <= 10 && length(target.ecs.placement_strategies) <= 5 && alltrue([for constraint in target.ecs.placement_constraints : constraint.type == "memberOf" ? constraint.expression != null : constraint.type == "distinctInstance" && constraint.expression == null]) && alltrue([for strategy in target.ecs.placement_strategies : strategy.type == "random" ? strategy.field == null : contains(["binpack", "spread"], strategy.type) && strategy.field != null]) && (target.ecs.launch_type != "FARGATE" || length(target.ecs.placement_constraints) + length(target.ecs.placement_strategies) == 0), false))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.run_command, null) == null || try((length(target.run_command.instance_ids) == 0) != (length(target.run_command.instance_tags) == 0) && length(target.run_command.instance_ids) <= 50 && length(target.run_command.instance_tags) <= 5 && alltrue([for id in target.run_command.instance_ids : can(regex("^(i|mi)-[0-9a-f]{8,17}$", id))]) && alltrue([for tag, values in target.run_command.instance_tags : length(tag) >= 1 && length(tag) <= 124 && length(values) >= 1 && length(values) <= 50]), false))]])) == 0
    error_message = "rules[*].targets[*].run_command needs either 1 to 50 instance_ids, or 1 to 5 instance_tags with 1 to 50 values each. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.run_command, null) == null || try((length(target.run_command.instance_ids) == 0) != (length(target.run_command.instance_tags) == 0) && length(target.run_command.instance_ids) <= 50 && length(target.run_command.instance_tags) <= 5 && alltrue([for id in target.run_command.instance_ids : can(regex("^(i|mi)-[0-9a-f]{8,17}$", id))]) && alltrue([for tag, values in target.run_command.instance_tags : length(tag) >= 1 && length(tag) <= 124 && length(values) >= 1 && length(values) <= 50]), false))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.redshift, null) == null || try(length(target.redshift.database) >= 1 && length(target.redshift.database) <= 64 && length(target.redshift.sql) >= 1 && length(target.redshift.sql) <= 100000 && (target.redshift.secret_arn == null || can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[^ ]+$", target.redshift.secret_arn))) && length(coalesce(target.redshift.db_user, "-")) <= 128 && (strcontains(target.arn, ":cluster:") ? (target.redshift.db_user == null) != (target.redshift.secret_arn == null) : target.redshift.db_user == null), false))]])) == 0
    error_message = "rules[*].targets[*].redshift needs database (at most 64 characters) and sql (at most 100000). A cluster needs either db_user or secret_arn, a serverless workgroup takes secret_arn or nothing. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.redshift, null) == null || try(length(target.redshift.database) >= 1 && length(target.redshift.database) <= 64 && length(target.redshift.sql) >= 1 && length(target.redshift.sql) <= 100000 && (target.redshift.secret_arn == null || can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[^ ]+$", target.redshift.secret_arn))) && length(coalesce(target.redshift.db_user, "-")) <= 128 && (strcontains(target.arn, ":cluster:") ? (target.redshift.db_user == null) != (target.redshift.secret_arn == null) : target.redshift.db_user == null), false))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.sagemaker, null) == null || try(length(target.sagemaker.parameters) <= 200 && alltrue([for name, value in target.sagemaker.parameters : can(regex("^[A-Za-z0-9](-*[A-Za-z0-9])*$", name)) && length(name) <= 256 && length(value) <= 1024]), false))]])) == 0
    error_message = "rules[*].targets[*].sagemaker.parameters take at most 200 names of letters, digits and -, with values of at most 1024 characters. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.sagemaker, null) == null || try(length(target.sagemaker.parameters) <= 200 && alltrue([for name, value in target.sagemaker.parameters : can(regex("^[A-Za-z0-9](-*[A-Za-z0-9])*$", name)) && length(name) <= 256 && length(value) <= 1024]), false))]]))}."
  }

  validation {
    condition     = length(flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.appsync, null) == null || try(can(regex("^arn:aws[a-z-]*:appsync:[a-z0-9-]+:[0-9]{12}:apis/[a-z0-9]+$", target.appsync.api_arn)) && startswith(trimspace(target.appsync.mutation), "mutation"), false))]])) == 0
    error_message = "rules[*].targets[*].appsync needs api_arn, such as arn:aws:appsync:<region>:<account>:apis/<ID>, and a mutation that starts with the word mutation. Wrong targets: ${join(", ", flatten([for rule_label, rule in var.rules : [for label, target in try(rule.targets, {}) : "${rule_label}/${label}" if !(try(target.appsync, null) == null || try(can(regex("^arn:aws[a-z-]*:appsync:[a-z0-9-]+:[0-9]{12}:apis/[a-z0-9]+$", target.appsync.api_arn)) && startswith(trimspace(target.appsync.mutation), "mutation"), false))]]))}."
  }
}

variable "role" {
  description = "Your own role that reaches the targets, as { arn }. It must trust events.amazonaws.com. By default the module makes one, only when a target needs it, with rights only for these targets."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role. Got \"${try(coalesce(var.role.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.role == null || length(var.managed_policy_arns) == 0 && var.permissions_boundary_arn == null
    error_message = "managed_policy_arns and permissions_boundary_arn belong to the role of the module. Leave them out together with role."
  }
}

variable "managed_policy_arns" {
  description = "More policies for the role that reaches the targets, as ARNs."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies. Got ${jsonencode(var.managed_policy_arns)}."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits what the role that reaches the targets can do."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "bus_logs" {
  description = "Logs of the classic_bus in CloudWatch Logs, off by default. level is ERROR (default), INFO (also each event and rule) or TRACE (every step). include_detail = true also writes the content of the events. retention_in_days is 3 by default."
  type = object({
    create            = optional(bool, false)
    level             = optional(string, "ERROR")
    include_detail    = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !try(var.bus_logs.create, false) || var.classic_bus != null
    error_message = "bus_logs need a classic_bus: the Terraform provider cannot turn on the logs of the default bus. The README has the command."
  }

  validation {
    condition     = try(contains(["ERROR", "INFO", "TRACE"], var.bus_logs.level), false)
    error_message = "bus_logs.level must be ERROR, INFO or TRACE. Got \"${try(coalesce(var.bus_logs.level, "null"), "null")}\"."
  }

  validation {
    condition     = try(contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.bus_logs.retention_in_days), false)
    error_message = "bus_logs.retention_in_days must be a retention that CloudWatch Logs offers, such as 1, 3, 7, 14, 30, 90 or 365, or 0 for forever. Got ${try(coalesce(var.bus_logs.retention_in_days, "null"), "null")}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms for each rule, off by default. Keys: <rule>_failed_invocations, <rule>_dead_letter_messages and <rule>_lost_events (both only with a dead_letter_queue), and <rule>_invocations, which exists only with a threshold. disabled skips single keys. thresholds are counts in 5 minutes, and an alarm starts above them."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or the ARN of a standard SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition = length(setsubtract(try(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), []), flatten([
      for label, rule in var.rules : [for type in ["failed_invocations", "dead_letter_messages", "lost_events", "invocations"] : "${label}_${type}" if !contains(["dead_letter_messages", "lost_events"], type) || anytrue([for target in values(rule.targets) : target.dead_letter_queue != null])]
    ]))) == 0
    error_message = "alarms.disabled and thresholds take <rule>_failed_invocations, <rule>_invocations, and with a dead_letter_queue <rule>_dead_letter_messages and <rule>_lost_events. Got ${join(", ", try(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), []))}."
  }

  validation {
    condition     = alltrue([for threshold in values(try(coalesce(var.alarms.thresholds, {}), {})) : try(threshold >= 0, false)])
    error_message = "alarms.thresholds must be 0 or more. Got ${jsonencode(var.alarms.thresholds)}."
  }
}
