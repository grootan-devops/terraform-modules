variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change renames the guardrail in place and makes new model profiles with new ARNs."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change renames the guardrail in place and makes new model profiles with new ARNs."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change renames the guardrail in place and makes new model profiles with new ARNs."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }
}

variable "tags" {
  description = "Additional tags of the guardrail, the model profiles and the alarms. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries, because AWS allows 50 and the module adds 4. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 +=._:/@-]{0,256}$", value)) && !startswith(lower(key), "aws:")])
    error_message = "tags take letters, digits, spaces and + = . _ : / @ - in keys (1 to 128) and values (at most 256), and no key that starts with aws:. Got ${jsonencode(var.tags)}."
  }
}

variable "encryption" {
  description = "customer_key encrypts the guardrail with your key, aws_key with a key of AWS. AWS has no off. Model profiles have no key, so this does nothing with guardrail = null."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key in the Region of the guardrail. Needed with customer_key, left out with aws_key and with guardrail = null. Make it with security/kms. Not a key ID: AWS returns the ARN, and every plan would show a change."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not a key ID or an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key" && var.guardrail != null) == (var.kms_key_arn != null)
    error_message = "Set kms_key_arn with encryption = customer_key and a guardrail. Leave it out with aws_key and with guardrail = null. Got kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\" and encryption \"${var.encryption}\"."
  }
}

variable "guardrail" {
  description = "The guardrail. {} blocks harmful content and prompt attacks. null makes none, only the model profiles. input is what the user sends, output what the model answers; each is block, mask (only personal_data and patterns), detect (report only) or off (not checked). See the README for every field."
  type = object({
    name                   = optional(string)
    description            = optional(string)
    blocked_input_message  = optional(string, "This request was blocked by a safety rule.")
    blocked_output_message = optional(string, "This answer was blocked by a safety rule.")
    tier                   = optional(string, "CLASSIC")
    cross_region = optional(object({
      profile = string
      regions = optional(set(string), [])
    }))
    content_filters = optional(map(object({
      input           = optional(string, "block")
      output          = optional(string)
      strength        = optional(string, "HIGH")
      output_strength = optional(string)
      content         = optional(set(string), ["TEXT"])
    })), {})
    denied_topics = optional(map(object({
      definition = string
      examples   = set(string)
    })), {})
    blocked_words = optional(object({
      words  = set(string)
      input  = optional(string, "block")
      output = optional(string, "block")
    }))
    profanity = optional(object({
      input  = optional(string, "block")
      output = optional(string, "block")
    }))
    personal_data = optional(map(object({
      input  = optional(string, "block")
      output = optional(string, "block")
    })), {})
    patterns = optional(map(object({
      regex       = string
      description = optional(string)
      input       = optional(string, "block")
      output      = optional(string, "block")
    })), {})
    grounding_check = optional(object({
      grounding = optional(number)
      relevance = optional(number)
    }))
    publish_version     = optional(bool, true)
    version_description = optional(string, "Published by Terraform")
  })
  default = {}

  validation {
    condition     = var.guardrail == null ? true : can(regex("^[0-9A-Za-z_-]{1,50}$", coalesce(var.guardrail.name, "${var.application}-${var.environment}-${var.name}")))
    error_message = "The name of a guardrail has 1 to 50 letters, digits, - and _. Shorten the name or set guardrail.name. Got \"${try(coalesce(var.guardrail.name, "${var.application}-${var.environment}-${var.name}"), "null")}\"."
  }

  validation {
    condition     = var.guardrail == null ? true : var.guardrail.description == null ? true : length(var.guardrail.description) >= 1 && length(var.guardrail.description) <= 200
    error_message = "guardrail.description must have 1 to 200 characters. Got ${try(length(var.guardrail.description), 0)}."
  }

  validation {
    condition     = var.guardrail == null ? true : alltrue([for message in [var.guardrail.blocked_input_message, var.guardrail.blocked_output_message] : length(message) >= 1 && length(message) <= 500])
    error_message = "guardrail.blocked_input_message and blocked_output_message must have 1 to 500 characters. Got ${try(length(var.guardrail.blocked_input_message), 0)} and ${try(length(var.guardrail.blocked_output_message), 0)}."
  }

  validation {
    condition     = var.guardrail == null ? true : contains(["CLASSIC", "STANDARD"], var.guardrail.tier)
    error_message = "guardrail.tier must be CLASSIC or STANDARD. Got \"${try(var.guardrail.tier, "null")}\"."
  }

  validation {
    condition     = try(var.guardrail.cross_region, null) == null ? true : var.guardrail.tier == "STANDARD"
    error_message = "guardrail.cross_region works only with tier = STANDARD. The CLASSIC tier stays in your Region."
  }

  validation {
    condition     = try(var.guardrail.cross_region, null) == null ? true : can(regex("^[a-z][a-z-]*\\.guardrail\\.v[0-9]+:[0-9]+$", var.guardrail.cross_region.profile)) && alltrue([for region in var.guardrail.cross_region.regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))])
    error_message = "guardrail.cross_region.profile must be an ID such as eu.guardrail.v1:0, and regions names such as eu-west-1. Got \"${try(var.guardrail.cross_region.profile, "null")}\" and ${try(jsonencode(var.guardrail.cross_region.regions), "null")}."
  }

  validation {
    condition     = length(setsubtract(try(keys(var.guardrail.content_filters), []), ["HATE", "INSULTS", "MISCONDUCT", "PROMPT_ATTACK", "SEXUAL", "VIOLENCE"])) == 0 && alltrue([for filter in try(values(var.guardrail.content_filters), []) : filter != null])
    error_message = "guardrail.content_filters takes HATE, INSULTS, MISCONDUCT, PROMPT_ATTACK, SEXUAL and VIOLENCE, and no null. Turn one off with input = \"off\" and output = \"off\". Got ${try(join(", ", keys(var.guardrail.content_filters)), "null")}."
  }

  validation {
    condition = alltrue([
      for filter in try(values(var.guardrail.content_filters), []) : try(
        contains(["LOW", "MEDIUM", "HIGH"], filter.strength) &&
        contains(["LOW", "MEDIUM", "HIGH"], coalesce(filter.output_strength, filter.strength)) &&
        length(filter.content) > 0 && length(setsubtract(filter.content, ["TEXT", "IMAGE"])) == 0
      , false)
    ])
    error_message = "guardrail.content_filters: strength and output_strength must be LOW, MEDIUM or HIGH, and content TEXT, IMAGE or both. Got ${try(jsonencode(var.guardrail.content_filters), "null")}."
  }

  validation {
    condition     = try(var.guardrail.content_filters["PROMPT_ATTACK"], null) == null ? true : coalesce(var.guardrail.content_filters["PROMPT_ATTACK"].output, "off") == "off" && var.guardrail.content_filters["PROMPT_ATTACK"].output_strength == null
    error_message = "guardrail.content_filters.PROMPT_ATTACK checks only the input. Leave out output and output_strength."
  }

  validation {
    condition = alltrue([
      for side in flatten([
        [for filter in try(values(var.guardrail.content_filters), []) : try([filter.input, coalesce(filter.output, "block")], [])],
        [for rule in [try(var.guardrail.blocked_words, null), try(var.guardrail.profanity, null)] : rule == null ? [] : [rule.input, rule.output]],
      ]) : contains(["block", "detect", "off"], side)
    ])
    error_message = "input and output of content_filters, blocked_words and profanity must be block, detect or off. mask works only for personal_data and patterns."
  }

  validation {
    condition     = alltrue([for rule in concat(try(values(var.guardrail.personal_data), []), try(values(var.guardrail.patterns), [])) : try(contains(["block", "mask", "detect", "off"], rule.input) && contains(["block", "mask", "detect", "off"], rule.output) && !(rule.input == "off" && rule.output == "off"), false)])
    error_message = "input and output of personal_data and patterns must be block, mask, detect or off, and not both off: leave out the entry instead."
  }

  validation {
    condition     = alltrue([for rule in [try(var.guardrail.blocked_words, null), try(var.guardrail.profanity, null)] : rule == null ? true : !(rule.input == "off" && rule.output == "off")])
    error_message = "guardrail.blocked_words and profanity must not have input and output both off. Leave them out instead."
  }

  validation {
    condition     = length(try(var.guardrail.denied_topics, {})) <= 30 && alltrue([for name in try(keys(var.guardrail.denied_topics), []) : can(regex("^[0-9A-Za-z_ !?.-]{1,100}$", name))])
    error_message = "guardrail.denied_topics allows 30 topics, with names of 1 to 100 letters, digits, spaces and - _ ! ? . characters. Got ${try(join(", ", keys(var.guardrail.denied_topics)), "null")}."
  }

  validation {
    condition     = alltrue([for topic in try(values(var.guardrail.denied_topics), []) : try(length(topic.definition) >= 1 && length(topic.definition) <= (var.guardrail.tier == "STANDARD" ? 1000 : 200), false)])
    error_message = "guardrail.denied_topics[*].definition must have 1 to 200 characters, or up to 1000 with tier = STANDARD. Got ${try(jsonencode({ for name, topic in var.guardrail.denied_topics : name => length(topic.definition) }), "null")}."
  }

  validation {
    condition     = alltrue([for topic in try(values(var.guardrail.denied_topics), []) : try(length(topic.examples) >= 1 && length(topic.examples) <= 5 && alltrue([for example in topic.examples : length(example) >= 1 && length(example) <= 100]), false)])
    error_message = "guardrail.denied_topics[*].examples needs 1 to 5 sentences of 1 to 100 characters. Got ${try(jsonencode({ for name, topic in var.guardrail.denied_topics : name => topic.examples }), "null")}."
  }

  validation {
    condition     = try(var.guardrail.blocked_words, null) == null ? true : length(var.guardrail.blocked_words.words) >= 1 && length(var.guardrail.blocked_words.words) <= 10000 && length(distinct([for word in var.guardrail.blocked_words.words : lower(word)])) == length(var.guardrail.blocked_words.words)
    error_message = "guardrail.blocked_words.words needs 1 to 10000 words, each only once: AWS does not look at capital letters. Got ${try(length(var.guardrail.blocked_words.words), 0)}."
  }

  validation {
    condition     = alltrue([for word in try(var.guardrail.blocked_words.words, []) : length(word) <= 100 && can(regex("^\\S+( \\S+){0,2}$", word))])
    error_message = "guardrail.blocked_words.words must be phrases of one to three words with single spaces, at most 100 characters. Not allowed: ${jsonencode([for word in try(var.guardrail.blocked_words.words, []) : word if !(length(word) <= 100 && can(regex("^\\S+( \\S+){0,2}$", word)))])}."
  }

  validation {
    condition     = length(setsubtract(try(keys(var.guardrail.personal_data), []), local.personal_data_types)) == 0
    error_message = "guardrail.personal_data has unknown types: ${join(", ", setsubtract(try(keys(var.guardrail.personal_data), []), local.personal_data_types))}. Allowed: ${join(", ", local.personal_data_types)}."
  }

  validation {
    condition     = length(try(var.guardrail.patterns, {})) <= 30 && alltrue([for name, pattern in try(var.guardrail.patterns, {}) : try(length(name) >= 1 && length(name) <= 100 && length(pattern.regex) >= 1 && length(pattern.regex) <= 500 && length(coalesce(pattern.description, "none")) <= 1000, false)])
    error_message = "guardrail.patterns allows 30 patterns, with names of 1 to 100, a regex of 1 to 500 and a description of up to 1000 characters. Got ${try(jsonencode({ for name, pattern in var.guardrail.patterns : name => length(pattern.regex) }), "null")}."
  }

  validation {
    condition     = alltrue([for pattern in try(values(var.guardrail.patterns), []) : !can(regex("\\(\\?(=|!|<=|<!)", pattern.regex))])
    error_message = "guardrail.patterns[*].regex must not look ahead or back with (?=, (?!, (?<= or (?<!. AWS does not support it."
  }

  validation {
    condition     = try(var.guardrail.grounding_check, null) == null ? true : length(compact([var.guardrail.grounding_check.grounding, var.guardrail.grounding_check.relevance])) > 0 && alltrue([for threshold in [var.guardrail.grounding_check.grounding, var.guardrail.grounding_check.relevance] : threshold == null ? true : threshold >= 0 && threshold <= 0.99])
    error_message = "guardrail.grounding_check needs grounding, relevance or both, from 0 to 0.99. Got ${try(jsonencode(var.guardrail.grounding_check), "null")}."
  }

  validation {
    condition = var.guardrail == null ? true : anytrue(concat(
      [for type in ["HATE", "INSULTS", "MISCONDUCT", "PROMPT_ATTACK", "SEXUAL", "VIOLENCE"] : !(try(var.guardrail.content_filters[type].input, "block") == "off" && (type == "PROMPT_ATTACK" || try(coalesce(var.guardrail.content_filters[type].output, "block"), "block") == "off"))],
      [length(var.guardrail.denied_topics) > 0],
      var.guardrail.tier == "STANDARD" ? [] : [length(var.guardrail.personal_data) > 0, length(var.guardrail.patterns) > 0, var.guardrail.blocked_words != null, var.guardrail.profanity != null, var.guardrail.grounding_check != null]
    ))
    error_message = "A guardrail needs at least one rule, and tier = STANDARD at least one content filter or denied topic, because only these have a tier. For no guardrail set guardrail = null."
  }

  validation {
    condition     = var.guardrail == null ? true : length(var.guardrail.version_description) >= 1 && length(var.guardrail.version_description) <= 180
    error_message = "guardrail.version_description must have 1 to 180 characters. The module adds a short code of the rules. Got ${try(length(var.guardrail.version_description), 0)}."
  }
}

variable "models" {
  description = "Model profiles (application inference profiles), by label. An app calls the model with the ARN of the profile, and the tags of the profile show its cost. model_arn is a foundation model of your Region, or a cross-Region profile of AWS in your account. A change of the label, model_arn or description makes a new profile with a new ARN."
  type = map(object({
    model_arn   = string
    description = optional(string)
    tags        = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, model in var.models : model != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label))])
    error_message = "models labels must have lowercase letters, digits and single -, and entries must not be null. Got ${join(", ", keys(var.models))}."
  }

  validation {
    condition     = alltrue([for label in keys(var.models) : length("${var.application}-${var.environment}-${var.name}-${label}") <= 57 && !strcontains("${var.application}-${var.environment}-${var.name}", "--")])
    error_message = "The name <application>-<environment>-<name>-<label> of a model profile must have at most 57 characters and no --, because the module adds 7 characters. Got ${join(", ", [for label in keys(var.models) : "${var.application}-${var.environment}-${var.name}-${label}"])}."
  }

  validation {
    condition     = alltrue([for model in values(var.models) : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:(:foundation-model|[0-9]{12}:inference-profile)/[a-zA-Z0-9:.-]+$", model.model_arn))])
    error_message = "models[*].model_arn must be arn:aws:bedrock:<region>::foundation-model/<model ID> or arn:aws:bedrock:<region>:<account>:inference-profile/<profile ID>. A profile of your own (application-inference-profile) cannot be the source. Got ${jsonencode([for model in values(var.models) : try(model.model_arn, null)])}."
  }

  validation {
    condition     = alltrue([for model in values(var.models) : try(model.description, null) == null ? true : length(model.description) <= 200 && can(regex("^([0-9a-zA-Z:.][ _-]?)+$", model.description))])
    error_message = "models[*].description must have 1 to 200 letters, digits, : and ., with single spaces, _ or - between them. AWS accepts no commas and brackets. Invalid: ${join(", ", [for label, model in var.models : label if try(model.description, null) == null ? false : !(length(model.description) <= 200 && can(regex("^([0-9a-zA-Z:.][ _-]?)+$", model.description)))])}."
  }

  validation {
    condition     = alltrue([for model in values(var.models) : length(merge(var.tags, try(model.tags, {}))) <= 46 && alltrue([for key, value in try(model.tags, {}) : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 +=._:/@-]{0,256}$", value)) && !startswith(lower(key), "aws:")])])
    error_message = "models[*].tags and tags together allow 46 entries. Keys and values take letters, digits, spaces and + = . _ : / @ -, and no key may start with aws:."
  }
}

variable "shared_with" {
  description = "The organization, or units of it, whose accounts may use the guardrail. organization_id is an ID such as o-a1b2c3d4e5, unit_ids are IDs such as ou-ab12-cdefgh34 and include the units below them. No units: the whole organization. Null by default: only this account. AWS cannot share it with a single account or role. The other side also needs guardrail_policy_json, and with customer_key a statement in the key policy."
  type = object({
    organization_id = string
    unit_ids        = optional(set(string), [])
  })
  default = null

  validation {
    condition     = var.shared_with == null ? true : can(regex("^o-[a-z0-9]{10,32}$", var.shared_with.organization_id))
    error_message = "shared_with.organization_id must be the ID of your organization, such as o-a1b2c3d4e5. AWS cannot share a guardrail with a single account or role. Got \"${try(coalesce(var.shared_with.organization_id), "null")}\"."
  }

  validation {
    condition     = var.shared_with == null ? true : alltrue([for unit in var.shared_with.unit_ids : can(regex("^ou-[0-9a-z]{4,32}-[a-z0-9]{8,32}$", unit))])
    error_message = "shared_with.unit_ids must be IDs of organizational units, such as ou-ab12-cdefgh34. Got ${try(jsonencode(var.shared_with.unit_ids), "null")}."
  }

  validation {
    condition     = var.shared_with == null || var.guardrail != null
    error_message = "shared_with shares the guardrail, but guardrail is null. AWS cannot share a model profile."
  }
}

variable "share_guardrail_profiles" {
  description = "With shared_with and tier = STANDARD, also share the guardrail profiles of AWS. These have one policy for the whole account and Region: with several shared guardrails set this to false in all calls but one, and name there everybody who uses one of them."
  type        = bool
  default     = true
  nullable    = false
}

variable "alarms" {
  description = "CloudWatch alarms of the guardrail, off by default. disabled skips single keys, thresholds changes them. interventions, latency and text_units exist only with an entry in thresholds, because only you know what is normal. The README lists all keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.alarms.create || var.guardrail != null
    error_message = "alarms watch the guardrail, but guardrail is null."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["client_errors", "interventions", "latency", "server_errors", "text_units", "throttled"])) == 0
    error_message = "alarms.disabled and thresholds take client_errors, interventions, latency, server_errors, text_units and throttled. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold >= 0, false)])
    error_message = "alarms.thresholds must be 0 or more. Got ${jsonencode(var.alarms.thresholds)}."
  }
}
