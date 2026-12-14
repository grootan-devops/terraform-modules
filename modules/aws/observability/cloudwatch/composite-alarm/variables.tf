variable "application" {
  description = "Application name. First part of every rendered name and the Application tag."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.application)) > 0
    error_message = "application must be a non-empty string."
  }

  validation {
    condition     = !can(regex("[\\x00-\\x1f\\x7f]", var.application))
    error_message = "application ${jsonencode(var.application)} contains ASCII control characters. Allowed: printable characters only."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Name of the composite alarm set. Composite alarm names are <application>-<environment>-<name>-<key>. Use a name that differs from the alarm module call whose alarms are the children, so the names cannot collide."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.name)) > 0
    error_message = "name must be a non-empty string."
  }

  validation {
    condition     = !can(regex("[\\x00-\\x1f\\x7f]", var.name))
    error_message = "name ${jsonencode(var.name)} contains ASCII control characters. Allowed: printable characters only."
  }
}

variable "tags" {
  description = "Caller tags merged under the mandatory tags. At most 46, because the four mandatory tags take the rest of the 50-tag limit. Provider default_tags count against the same limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per alarm and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "sns_topic_arn" {
  description = "SNS topic ARN used as the default alarm and OK action of every composite alarm. Null creates composite alarms with no default actions."
  type        = string
  default     = null

  validation {
    condition     = var.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.sns_topic_arn))
    error_message = "sns_topic_arn is \"${coalesce(var.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN matching ^arn:aws[a-z-]*:sns:<region>:<12-digit account>:<topic>(.fifo)?$."
  }
}

variable "alarms" {
  description = "Composite alarms keyed by stable alarm key. alarm_rule is the AWS rule expression with each alarm reference written as a bare key of child_alarms, for example ALARM(cpu) AND NOT ALARM(deploy); the module renders each key to the quoted child alarm name or ARN. description and alarm_rule are required. See the README for every field, its default and its checks."
  type = map(object({
    description               = string
    alarm_rule                = string
    child_alarms              = optional(map(string), {})
    actions_enabled           = optional(bool, true)
    alarm_actions             = optional(list(string))
    ok_actions                = optional(list(string))
    insufficient_data_actions = optional(list(string))
    actions_suppressor = optional(object({
      alarm            = string
      wait_period      = optional(number, 60)
      extension_period = optional(number, 60)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.alarms) : can(regex("^[a-z][a-z0-9_]{0,63}$", key))])
    error_message = "alarms keys ${jsonencode([for key in keys(var.alarms) : key if !can(regex("^[a-z][a-z0-9_]{0,63}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,63}$."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 255])
    error_message = "Rendered composite alarm names are too long: ${join(", ", [for key in keys(var.alarms) : "${key} (${length("${var.application}-${var.environment}-${var.name}-${key}")} characters)" if length("${var.application}-${var.environment}-${var.name}-${key}") > 255])}. Allowed: <application>-<environment>-<name>-<key> of at most 255 characters."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alarm.description == null ? false : length(trimspace(alarm.description)) > 0 && length(alarm.description) <= 1024])
    error_message = "Invalid description: ${join(", ", [for key, alarm in var.alarms : "${key} (${alarm.description == null ? "null" : "${length(alarm.description)} characters"})" if alarm.description == null ? true : length(trimspace(alarm.description)) == 0 || length(alarm.description) > 1024])}. Allowed: a non-empty description of at most 1024 characters that says what to do when the alarm fires."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alarm.alarm_rule == null ? false : length(alarm.alarm_rule) >= 1 && length(alarm.alarm_rule) <= 10240 && trimspace(alarm.alarm_rule) == alarm.alarm_rule])
    error_message = "Invalid alarm_rule length or surrounding whitespace: ${join(", ", [for key, alarm in var.alarms : "${key} (${alarm.alarm_rule == null ? "null" : "${length(alarm.alarm_rule)} characters, leading or trailing whitespace = ${trimspace(alarm.alarm_rule) != alarm.alarm_rule}"})" if alarm.alarm_rule == null ? true : !(length(alarm.alarm_rule) >= 1 && length(alarm.alarm_rule) <= 10240 && trimspace(alarm.alarm_rule) == alarm.alarm_rule)])}. Allowed: 1 to 10240 characters in key form, with no leading or trailing whitespace."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alarm.alarm_rule == null ? true : join("", regexall("\\s+|[A-Za-z_][A-Za-z0-9_]*|[0-9]+%?|[(),]", alarm.alarm_rule)) == alarm.alarm_rule])
    error_message = "alarm_rule has characters outside the rule language: ${join(", ", [for key, alarm in var.alarms : "${key} (characters ${jsonencode(distinct(regexall("[^A-Za-z0-9_%(),\\s]", alarm.alarm_rule)))})" if alarm.alarm_rule == null ? false : join("", regexall("\\s+|[A-Za-z_][A-Za-z0-9_]*|[0-9]+%?|[(),]", alarm.alarm_rule)) != alarm.alarm_rule])}. Write child keys, not names: ALARM(cpu), not ALARM(\"orders-prod-cpu\"). Allowed: child_alarms keys, ALARM, OK, INSUFFICIENT_DATA, AND, OR, NOT, TRUE, FALSE, AT_LEAST, integers, percentages such as 50%, parentheses, commas and whitespace."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.alarm_rule == null ? true : alltrue([
        for word in regexall("[A-Za-z_][A-Za-z0-9_]*", alarm.alarm_rule) : contains(["ALARM", "OK", "INSUFFICIENT_DATA", "AND", "OR", "NOT", "TRUE", "FALSE", "AT_LEAST"], word) || contains(keys(alarm.child_alarms), word)
      ])
    ])
    error_message = "alarm_rule uses unknown words: ${join(", ", [
      for key, alarm in var.alarms : "${key} (unknown ${jsonencode(distinct([
        for word in regexall("[A-Za-z_][A-Za-z0-9_]*", alarm.alarm_rule) : word
        if !(contains(["ALARM", "OK", "INSUFFICIENT_DATA", "AND", "OR", "NOT", "TRUE", "FALSE", "AT_LEAST"], word) || contains(keys(alarm.child_alarms), word))
      ]))}, child_alarms keys ${jsonencode(keys(alarm.child_alarms))})"
      if alarm.alarm_rule == null ? false : !alltrue([
        for word in regexall("[A-Za-z_][A-Za-z0-9_]*", alarm.alarm_rule) : contains(["ALARM", "OK", "INSUFFICIENT_DATA", "AND", "OR", "NOT", "TRUE", "FALSE", "AT_LEAST"], word) || contains(keys(alarm.child_alarms), word)
      ])
    ])}. Allowed: the upper-case keywords ALARM, OK, INSUFFICIENT_DATA, AND, OR, NOT, TRUE, FALSE, AT_LEAST and the keys of the same alarm's child_alarms."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.alarm_rule == null ? true : alltrue([
        for child in keys(alarm.child_alarms) : contains(regexall("[A-Za-z_][A-Za-z0-9_]*", alarm.alarm_rule), child)
      ])
    ])
    error_message = "child_alarms keys not used in alarm_rule: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for child in keys(alarm.child_alarms) : "${key}.${child}"
        if alarm.alarm_rule == null ? false : !contains(regexall("[A-Za-z_][A-Za-z0-9_]*", alarm.alarm_rule), child)
      ]
    ]))}. Allowed: every child_alarms key appears in the alarm's alarm_rule; remove unused children."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : alltrue([for child in keys(alarm.child_alarms) : can(regex("^[a-z][a-z0-9_]{0,63}$", child))])])
    error_message = "Invalid child_alarms keys: ${join(", ", flatten([for key, alarm in var.alarms : [for child in keys(alarm.child_alarms) : "${key}.${child}" if !can(regex("^[a-z][a-z0-9_]{0,63}$", child))]]))}. Allowed: ^[a-z][a-z0-9_]{0,63}$."
  }

  validation {
    condition     = alltrue([for alarm in values(var.alarms) : length(alarm.child_alarms) <= 100])
    error_message = "Too many child_alarms: ${join(", ", [for key, alarm in var.alarms : "${key} (${length(alarm.child_alarms)})" if length(alarm.child_alarms) > 100])}. Allowed: at most 100 child alarms per composite alarm."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alltrue([
        for value in values(alarm.child_alarms) : value == null ? false : (
          startswith(value, "arn:")
          ? length(value) <= 1600 && can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:[^\"\\\\\\x00-\\x1f\\x7f]+$", value))
          : length(value) >= 1 && length(value) <= 255 && !can(regex("[\"\\\\\\x00-\\x1f\\x7f]", value))
        )
      ])
    ])
    error_message = "Invalid child_alarms values: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for child, value in alarm.child_alarms : "${key}.${child} (${jsonencode(value)})"
        if value == null ? true : !(
          startswith(value, "arn:")
          ? length(value) <= 1600 && can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:[^\"\\\\\\x00-\\x1f\\x7f]+$", value))
          : length(value) >= 1 && length(value) <= 255 && !can(regex("[\"\\\\\\x00-\\x1f\\x7f]", value))
        )
      ]
    ]))}. Allowed: an alarm name of 1 to 255 characters without \", \\ or control characters, or an alarm ARN arn:aws[a-z-]*:cloudwatch:<region>:<12-digit account>:alarm:<name> of at most 1600 characters."
  }

  # Each token becomes one class letter (k key, f state function, b AND/OR, n NOT, a TRUE/FALSE,
  # L AT_LEAST, 9 number). Valid ALARM(key), OK(key), INSUFFICIENT_DATA(key) and AT_LEAST(...) atoms
  # collapse to "a". The rest must match [n(]* a )* repeated with b between, which is the pair rule:
  # an atom or ) is followed by AND, OR, ) or the end; AND, OR, NOT and ( by an atom, NOT or (.
  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.alarm_rule == null ? true : alltrue([
        for shape in [
          replace(replace(join("", [
            for token in regexall("[A-Za-z_][A-Za-z0-9_]*|[0-9]+%?|[(),]", alarm.alarm_rule) : contains(keys(alarm.child_alarms), token) ? "k" : lookup({
              ALARM             = "f"
              OK                = "f"
              INSUFFICIENT_DATA = "f"
              AND               = "b"
              OR                = "b"
              NOT               = "n"
              TRUE              = "a"
              FALSE             = "a"
              AT_LEAST          = "L"
              "("               = "("
              ")"               = ")"
              ","               = ","
            }, token, can(regex("^[0-9]", token)) ? "9" : "?")
          ]), "/L\\(9,n?f,\\(k(,k)*\\)\\)/", "a"), "/f\\(k\\)/", "a")
        ] : can(regex("^[n(]*a\\)*(b[n(]*a\\)*)*$", shape))
      ])
    ])
    error_message = "alarm_rule is not a valid expression: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${jsonencode(alarm.alarm_rule)})"
      if alarm.alarm_rule == null ? false : !alltrue([
        for shape in [
          replace(replace(join("", [
            for token in regexall("[A-Za-z_][A-Za-z0-9_]*|[0-9]+%?|[(),]", alarm.alarm_rule) : contains(keys(alarm.child_alarms), token) ? "k" : lookup({
              ALARM             = "f"
              OK                = "f"
              INSUFFICIENT_DATA = "f"
              AND               = "b"
              OR                = "b"
              NOT               = "n"
              TRUE              = "a"
              FALSE             = "a"
              AT_LEAST          = "L"
              "("               = "("
              ")"               = ")"
              ","               = ","
            }, token, can(regex("^[0-9]", token)) ? "9" : "?")
          ]), "/L\\(9,n?f,\\(k(,k)*\\)\\)/", "a"), "/f\\(k\\)/", "a")
        ] : can(regex("^[n(]*a\\)*(b[n(]*a\\)*)*$", shape))
      ])
    ])}. Allowed: atoms ALARM(key), OK(key), INSUFFICIENT_DATA(key), TRUE, FALSE and AT_LEAST(M, STATE, (key, ...)) with M an integer or percentage and STATE one of ALARM, OK, INSUFFICIENT_DATA, NOT ALARM, NOT OK, NOT INSUFFICIENT_DATA; joined by AND or OR, negated by NOT, grouped by parentheses. An atom is followed by AND, OR, ) or the end; AND, OR, NOT and ( by an atom, NOT or (."
  }

  # Depth is checked on the first 501 parentheses only; a longer rule already fails the 500-element check.
  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.alarm_rule == null ? true : alltrue([
        for parens in [join("", regexall("[()]", alarm.alarm_rule))] : length(regexall("\\(", parens)) == length(regexall("\\)", parens)) && alltrue([
          for index in range(min(length(parens), 501)) : length(regexall("\\(", substr(parens, 0, index + 1))) >= length(regexall("\\)", substr(parens, 0, index + 1)))
        ])
      ])
    ])
    error_message = "alarm_rule parentheses are unbalanced: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${length(regexall("\\(", alarm.alarm_rule))} opening, ${length(regexall("\\)", alarm.alarm_rule))} closing)"
      if alarm.alarm_rule == null ? false : !alltrue([
        for parens in [join("", regexall("[()]", alarm.alarm_rule))] : length(regexall("\\(", parens)) == length(regexall("\\)", parens)) && alltrue([
          for index in range(min(length(parens), 501)) : length(regexall("\\(", substr(parens, 0, index + 1))) >= length(regexall("\\)", substr(parens, 0, index + 1)))
        ])
      ])
    ])}. Allowed: every ( closed by a later ), and no ) before its (."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.alarm_rule == null ? true : length([
        for token in regexall("[A-Za-z_][A-Za-z0-9_]*|[0-9]+%?|[(),]", alarm.alarm_rule) : token
        if contains(concat(keys(alarm.child_alarms), ["TRUE", "FALSE", "(", ")"]), token)
      ]) <= 500
    ])
    error_message = "alarm_rule has too many elements: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${length([for token in regexall("[A-Za-z_][A-Za-z0-9_]*|[0-9]+%?|[(),]", alarm.alarm_rule) : token if contains(concat(keys(alarm.child_alarms), ["TRUE", "FALSE", "(", ")"]), token)])} elements)"
      if alarm.alarm_rule == null ? false : length([
        for token in regexall("[A-Za-z_][A-Za-z0-9_]*|[0-9]+%?|[(),]", alarm.alarm_rule) : token
        if contains(concat(keys(alarm.child_alarms), ["TRUE", "FALSE", "(", ")"]), token)
      ]) > 500
    ])}. Allowed: at most 500 elements, counting child references, TRUE, FALSE and every ( and )."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alltrue([
        for actions in [alarm.alarm_actions, alarm.ok_actions, alarm.insufficient_data_actions] : actions == null ? true : length(distinct(actions)) <= 5
      ])
    ])
    error_message = "Too many actions: ${join(", ", [
      for key, alarm in var.alarms : "${key} (alarm_actions = ${alarm.alarm_actions == null ? 0 : length(distinct(alarm.alarm_actions))}, ok_actions = ${alarm.ok_actions == null ? 0 : length(distinct(alarm.ok_actions))}, insufficient_data_actions = ${alarm.insufficient_data_actions == null ? 0 : length(distinct(alarm.insufficient_data_actions))})"
      if !alltrue([for actions in [alarm.alarm_actions, alarm.ok_actions, alarm.insufficient_data_actions] : actions == null ? true : length(distinct(actions)) <= 5])
    ])}. Allowed: at most 5 distinct ARNs per action list."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alltrue([
        for arn in alarm.alarm_actions == null ? [] : alarm.alarm_actions : arn == null ? false : length(arn) <= 1024 && can(regex("^arn:aws[a-z-]*:(sns|lambda|ssm|ssm-incidents|aiops):", arn))
      ])
    ])
    error_message = "Invalid alarm_actions ARNs: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for arn in alarm.alarm_actions == null ? [] : alarm.alarm_actions : "${key} (${arn == null ? "null" : length(arn) > 1024 ? "${length(arn)} characters" : arn})"
        if arn == null ? true : !(length(arn) <= 1024 && can(regex("^arn:aws[a-z-]*:(sns|lambda|ssm|ssm-incidents|aiops):", arn)))
      ]
    ]))}. Allowed in alarm_actions: ARNs of at most 1024 characters of the services sns, lambda, ssm (OpsItems), ssm-incidents or aiops."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alltrue([
        for arn in concat(alarm.ok_actions == null ? [] : alarm.ok_actions, alarm.insufficient_data_actions == null ? [] : alarm.insufficient_data_actions) : arn == null ? false : length(arn) <= 1024 && can(regex("^arn:aws[a-z-]*:(sns|lambda):", arn))
      ])
    ])
    error_message = "Invalid ok_actions or insufficient_data_actions ARNs: ${join(", ", flatten([
      for key, alarm in var.alarms : [
        for arn in concat(alarm.ok_actions == null ? [] : alarm.ok_actions, alarm.insufficient_data_actions == null ? [] : alarm.insufficient_data_actions) : "${key} (${arn == null ? "null" : length(arn) > 1024 ? "${length(arn)} characters" : arn})"
        if arn == null ? true : !(length(arn) <= 1024 && can(regex("^arn:aws[a-z-]*:(sns|lambda):", arn)))
      ]
    ]))}. Allowed in ok_actions and insufficient_data_actions: ARNs of at most 1024 characters of the services sns or lambda."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.actions_suppressor == null ? true : (
        alarm.actions_suppressor.alarm == null ? false : (
          startswith(alarm.actions_suppressor.alarm, "arn:")
          ? length(alarm.actions_suppressor.alarm) <= 1600 && can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:[^\"\\\\\\x00-\\x1f\\x7f]+$", alarm.actions_suppressor.alarm))
          : length(alarm.actions_suppressor.alarm) >= 1 && length(alarm.actions_suppressor.alarm) <= 255 && !can(regex("[\"\\\\\\x00-\\x1f\\x7f]", alarm.actions_suppressor.alarm))
        )
      )
    ])
    error_message = "Invalid actions_suppressor.alarm: ${join(", ", [
      for key, alarm in var.alarms : "${key} (${jsonencode(alarm.actions_suppressor.alarm)})"
      if alarm.actions_suppressor == null ? false : (
        alarm.actions_suppressor.alarm == null ? true : !(
          startswith(alarm.actions_suppressor.alarm, "arn:")
          ? length(alarm.actions_suppressor.alarm) <= 1600 && can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:[^\"\\\\\\x00-\\x1f\\x7f]+$", alarm.actions_suppressor.alarm))
          : length(alarm.actions_suppressor.alarm) >= 1 && length(alarm.actions_suppressor.alarm) <= 255 && !can(regex("[\"\\\\\\x00-\\x1f\\x7f]", alarm.actions_suppressor.alarm))
        )
      )
    ])}. Allowed: a literal alarm name of 1 to 255 characters without \", \\ or control characters, or an alarm ARN arn:aws[a-z-]*:cloudwatch:<region>:<12-digit account>:alarm:<name> of at most 1600 characters. It is not a child_alarms key."
  }

  validation {
    condition = alltrue([
      for alarm in values(var.alarms) : alarm.actions_suppressor == null ? true : alltrue([
        for period in [alarm.actions_suppressor.wait_period, alarm.actions_suppressor.extension_period] : period >= 0 && floor(period) == period
      ])
    ])
    error_message = "Invalid actions_suppressor periods: ${join(", ", [
      for key, alarm in var.alarms : "${key} (wait_period = ${alarm.actions_suppressor.wait_period}, extension_period = ${alarm.actions_suppressor.extension_period})"
      if alarm.actions_suppressor == null ? false : !alltrue([
        for period in [alarm.actions_suppressor.wait_period, alarm.actions_suppressor.extension_period] : period >= 0 && floor(period) == period
      ])
    ])}. Allowed: whole seconds of at least 0."
  }
}
