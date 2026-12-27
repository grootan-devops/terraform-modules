variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new web ACL."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits, _ and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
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
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 100
    error_message = "<application>-<environment>-<name> must be at most 100 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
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

variable "scope" {
  description = "regional for load balancers, API Gateway, AppSync and Cognito. cloudfront for CloudFront and Amplify, with a provider in us-east-1. A change makes a new web ACL."
  type        = string
  default     = "regional"
  nullable    = false

  validation {
    condition     = contains(["regional", "cloudfront"], var.scope)
    error_message = "scope must be regional or cloudfront. Got \"${var.scope}\"."
  }
}

variable "association_arns" {
  description = "What the web ACL protects, by a label of your choice: ARNs of an application load balancer, a REST API stage, an AppSync API, a Cognito user pool, an App Runner service, a Verified Access instance, or with scope cloudfront an Amplify app. For CloudFront leave it out, and pass the output arn to the distribution."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length([for key, value in var.association_arns : key if strcontains(value, ":amplify:") != (var.scope == "cloudfront")]) == 0
    error_message = "association_arns takes only Amplify apps with scope cloudfront, and everything else only with scope regional. For CloudFront pass the output arn to web_acl_arn of the site. Invalid keys: ${join(", ", [for key, value in var.association_arns : key if strcontains(value, ":amplify:") != (var.scope == "cloudfront")])}."
  }

  validation {
    condition     = length([for key, value in var.association_arns : key if !can(regex("^arn:aws[a-z-]*:((elasticloadbalancing|apigateway|appsync|cognito-idp|apprunner|amplify|bedrock-agentcore):|ec2:.+:verified-access-instance/)", value))]) == 0
    error_message = "association_arns must be ARNs of an application load balancer, REST API stage, AppSync API, Cognito user pool, App Runner service, Verified Access instance, Amplify app or AgentCore gateway. Invalid keys: ${join(", ", [for key, value in var.association_arns : key if !can(regex("^arn:aws[a-z-]*:((elasticloadbalancing|apigateway|appsync|cognito-idp|apprunner|amplify|bedrock-agentcore):|ec2:.+:verified-access-instance/)", value))])}."
  }
}

variable "default_action" {
  description = "What happens with a request that no rule matches: allow (default) or block. With block only allowed_ips and rules with action allow get in."
  type        = string
  default     = "allow"
  nullable    = false

  validation {
    condition     = contains(["allow", "block"], var.default_action)
    error_message = "default_action must be allow or block. Got \"${var.default_action}\"."
  }
}

variable "managed_rules" {
  description = "Rule sets of AWS, by name: anti_ddos, ip_reputation, anonymous_ip, known_bad_inputs, common, admin_protection, sql_database, linux, posix, windows, php, wordpress, account_creation, account_takeover, bot_control. The default has common, known_bad_inputs and ip_reputation; your map replaces it. count_only = true only counts, to try a set first. actions changes single rules, such as { SizeRestrictions_BODY = \"count\" }. version fixes a version. paths looks only at requests whose path starts with one of them, and except_paths at all others: this saves money with the sets that you pay by request. anti_ddos, bot_control, account_takeover and account_creation have their own settings and can cost extra, see the README."
  type = map(object({
    count_only   = optional(bool, false)
    actions      = optional(map(string), {})
    version      = optional(string, null)
    paths        = optional(list(string), [])
    except_paths = optional(list(string), [])
    bot_control = optional(object({
      level            = optional(string, "COMMON")
      machine_learning = optional(bool, true)
    }), null)
    anti_ddos = optional(object({
      block_sensitivity     = optional(string, "LOW")
      challenge             = optional(bool, true)
      challenge_sensitivity = optional(string, "HIGH")
      challenge_exempt      = optional(list(string), ["\\/api(\\/|$)|\\.(aac|avi|css|gif|jpe?g|js|mp[34]|ogg|otf|pdf|png|tiff?|ttf|webm|webp|woff2?)$"])
    }), null)
    login = optional(object({
      path              = string
      payload           = optional(string, "JSON")
      username_field    = optional(string, "/username")
      password_field    = optional(string, "/password")
      email_field       = optional(string, "/email")
      registration_page = optional(string, null)
      regex             = optional(bool, false)
      address_fields    = optional(list(string), [])
      phone_fields      = optional(list(string), [])
      response = optional(object({
        success_codes = optional(set(number), [])
        failure_codes = optional(set(number), [])
        success_texts = optional(set(string), [])
        failure_texts = optional(set(string), [])
      }), null)
    }), null)
  }))
  default  = { common = {}, known_bad_inputs = {}, ip_reputation = {} }
  nullable = false

  validation {
    condition     = length([for key, value in var.managed_rules : key if !contains(["anti_ddos", "ip_reputation", "anonymous_ip", "known_bad_inputs", "common", "admin_protection", "sql_database", "linux", "posix", "windows", "php", "wordpress", "account_creation", "account_takeover", "bot_control"], key)]) == 0
    error_message = "managed_rules keys must be anti_ddos, ip_reputation, anonymous_ip, known_bad_inputs, common, admin_protection, sql_database, linux, posix, windows, php, wordpress, account_creation, account_takeover, bot_control. Invalid keys: ${join(", ", [for key, value in var.managed_rules : key if !contains(["anti_ddos", "ip_reputation", "anonymous_ip", "known_bad_inputs", "common", "admin_protection", "sql_database", "linux", "posix", "windows", "php", "wordpress", "account_creation", "account_takeover", "bot_control"], key)])}."
  }

  validation {
    condition     = length([for key, value in var.managed_rules : key if length([for action in values(value.actions) : action if !contains(["count", "allow", "block", "captcha", "challenge"], action)]) > 0]) == 0
    error_message = "managed_rules[*].actions must map the name of a rule to count, allow, block, captcha or challenge. Invalid keys: ${join(", ", [for key, value in var.managed_rules : key if length([for action in values(value.actions) : action if !contains(["count", "allow", "block", "captcha", "challenge"], action)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.managed_rules : key if(value.bot_control != null && key != "bot_control") || (value.anti_ddos != null && key != "anti_ddos") || (value.login != null) != contains(["account_takeover", "account_creation"], key)]) == 0
    error_message = "managed_rules: bot_control and anti_ddos settings belong to the sets of the same name. login is needed for account_takeover and account_creation, and only there. Invalid keys: ${join(", ", [for key, value in var.managed_rules : key if(value.bot_control != null && key != "bot_control") || (value.anti_ddos != null && key != "anti_ddos") || (value.login != null) != contains(["account_takeover", "account_creation"], key)])}."
  }

  validation {
    condition     = length([for key, value in var.managed_rules : key if !try(value.bot_control == null ? true : contains(["COMMON", "TARGETED"], value.bot_control.level), false) || !try(value.anti_ddos == null ? true : contains(["LOW", "MEDIUM", "HIGH"], value.anti_ddos.block_sensitivity) && contains(["LOW", "MEDIUM", "HIGH"], value.anti_ddos.challenge_sensitivity), false)]) == 0
    error_message = "managed_rules: bot_control.level must be COMMON or TARGETED, and the sensitivities of anti_ddos LOW, MEDIUM or HIGH. Invalid keys: ${join(", ", [for key, value in var.managed_rules : key if !try(value.bot_control == null ? true : contains(["COMMON", "TARGETED"], value.bot_control.level), false) || !try(value.anti_ddos == null ? true : contains(["LOW", "MEDIUM", "HIGH"], value.anti_ddos.block_sensitivity) && contains(["LOW", "MEDIUM", "HIGH"], value.anti_ddos.challenge_sensitivity), false)])}."
  }

  validation {
    condition     = length([for key, value in var.managed_rules : key if !try(value.login == null ? true : (value.login.regex || startswith(value.login.path, "/")) && contains(["JSON", "FORM_ENCODED"], value.login.payload) && (key == "account_creation") == (value.login.registration_page != null), false)]) == 0
    error_message = "managed_rules[*].login needs a path that starts with / (or regex = true), payload JSON or FORM_ENCODED, and registration_page only for account_creation. Invalid keys: ${join(", ", [for key, value in var.managed_rules : key if !try(value.login == null ? true : (value.login.regex || startswith(value.login.path, "/")) && contains(["JSON", "FORM_ENCODED"], value.login.payload) && (key == "account_creation") == (value.login.registration_page != null), false)])}."
  }

  validation {
    condition     = length([for key, value in var.managed_rules : key if length(value.paths) > 0 && length(value.except_paths) > 0 || length([for path in concat(value.paths, value.except_paths) : path if !can(regex("^/[A-Za-z0-9/_.~-]{0,199}$", path))]) > 0 || length(join("|", concat(value.paths, value.except_paths))) > 400]) == 0
    error_message = "managed_rules takes paths or except_paths, not both. Each starts with /, has only letters, digits and / _ . ~ -, and all together have at most 400 characters. Invalid keys: ${join(", ", [for key, value in var.managed_rules : key if length(value.paths) > 0 && length(value.except_paths) > 0 || length([for path in concat(value.paths, value.except_paths) : path if !can(regex("^/[A-Za-z0-9/_.~-]{0,199}$", path))]) > 0 || length(join("|", concat(value.paths, value.except_paths))) > 400])}."
  }

  validation {
    condition     = length([for key, value in var.managed_rules : key if value.anti_ddos == null ? false : value.anti_ddos.challenge && (length(value.anti_ddos.challenge_exempt) < 1 || length(value.anti_ddos.challenge_exempt) > 5) || length([for pattern in value.anti_ddos.challenge_exempt : pattern if length(pattern) < 1 || length(pattern) > 512]) > 0]) == 0
    error_message = "managed_rules.anti_ddos.challenge_exempt needs 1 to 5 regular expressions of at most 512 characters while challenge is on. AWS asks for them. Invalid keys: ${join(", ", [for key, value in var.managed_rules : key if value.anti_ddos == null ? false : value.anti_ddos.challenge && (length(value.anti_ddos.challenge_exempt) < 1 || length(value.anti_ddos.challenge_exempt) > 5) || length([for pattern in value.anti_ddos.challenge_exempt : pattern if length(pattern) < 1 || length(pattern) > 512]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.managed_rules : key if value.login == null ? false : key != "account_creation" && length(value.login.address_fields) + length(value.login.phone_fields) > 0]) == 0
    error_message = "managed_rules[*].login.address_fields and phone_fields work only with account_creation. Invalid keys: ${join(", ", [for key, value in var.managed_rules : key if value.login == null ? false : key != "account_creation" && length(value.login.address_fields) + length(value.login.phone_fields) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.managed_rules : key if value.login == null ? false : value.login.response == null ? false : var.scope != "cloudfront" || (length(value.login.response.success_codes) > 0) == (length(value.login.response.success_texts) > 0) || (length(value.login.response.success_codes) > 0) != (length(value.login.response.failure_codes) > 0) || (length(value.login.response.success_texts) > 0) != (length(value.login.response.failure_texts) > 0) || length(value.login.response.success_codes) > 10 || length(value.login.response.failure_codes) > 10 || length(value.login.response.success_texts) > 5 || length(value.login.response.failure_texts) > 5 || length(setintersection(value.login.response.success_codes, value.login.response.failure_codes)) + length(setintersection(value.login.response.success_texts, value.login.response.failure_texts)) > 0]) == 0
    error_message = "managed_rules[*].login.response works only with scope cloudfront. It takes success_codes and failure_codes, at most 10 each, or success_texts and failure_texts, at most 5 each, and no value on both sides. Invalid keys: ${join(", ", [for key, value in var.managed_rules : key if value.login == null ? false : value.login.response == null ? false : var.scope != "cloudfront" || (length(value.login.response.success_codes) > 0) == (length(value.login.response.success_texts) > 0) || (length(value.login.response.success_codes) > 0) != (length(value.login.response.failure_codes) > 0) || (length(value.login.response.success_texts) > 0) != (length(value.login.response.failure_texts) > 0) || length(value.login.response.success_codes) > 10 || length(value.login.response.failure_codes) > 10 || length(value.login.response.success_texts) > 5 || length(value.login.response.failure_texts) > 5 || length(setintersection(value.login.response.success_codes, value.login.response.failure_codes)) + length(setintersection(value.login.response.success_texts, value.login.response.failure_texts)) > 0])}."
  }
}

variable "allowed_ips" {
  description = "Address ranges that always get in, before every other rule. For your office or a partner."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for range in var.allowed_ips : can(cidrhost(range, 0)) && can(regex("^[0-9a-fA-F.:]+/[0-9]{1,3}$", range)) && !endswith(range, "/0")])
    error_message = "allowed_ips must be ranges such as 203.0.113.0/24 or 203.0.113.7/32, IPv4 or IPv6, and not /0."
  }
}

variable "blocked_ips" {
  description = "Address ranges that never get in."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for range in var.blocked_ips : can(cidrhost(range, 0)) && can(regex("^[0-9a-fA-F.:]+/[0-9]{1,3}$", range)) && !endswith(range, "/0")])
    error_message = "blocked_ips must be ranges such as 203.0.113.0/24 or 203.0.113.7/32, IPv4 or IPv6, and not /0."
  }
}

variable "blocked_countries" {
  description = "Countries that do not get in, as two capital letters, at most 50. Only for exact needs: a VPN gets around it."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for code in var.blocked_countries : can(regex("^[A-Z]{2}$", code))])
    error_message = "blocked_countries must be codes of two capital letters, such as DE."
  }

  validation {
    condition     = length(var.blocked_countries) <= 50
    error_message = "blocked_countries takes at most 50 countries, the limit of AWS for one rule. Got ${length(var.blocked_countries)}."
  }
}

variable "only_countries" {
  description = "Only these countries get in, as two capital letters, at most 50."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for code in var.only_countries : can(regex("^[A-Z]{2}$", code))])
    error_message = "only_countries must be codes of two capital letters, such as DE."
  }

  validation {
    condition     = length(var.only_countries) <= 50
    error_message = "only_countries takes at most 50 countries, the limit of AWS for one rule. Got ${length(var.only_countries)}."
  }

  validation {
    condition     = length(var.only_countries) == 0 || length(var.blocked_countries) == 0
    error_message = "only_countries and blocked_countries do not work together."
  }
}

variable "rate_limits" {
  description = "How many requests one address may send, by a name, at most 4 entries: limit in window_seconds (300; also 60, 120 and 600). paths limits it to addresses that start with one of them, such as /login. action is block (default), count, captcha or challenge. The address may come back when it is slower."
  type = map(object({
    limit          = number
    window_seconds = optional(number, 300)
    paths          = optional(list(string), [])
    action         = optional(string, "block")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.rate_limits) <= 4
    error_message = "rate_limits takes at most 4 entries, because AWS allows no more in one rule group. Got ${length(var.rate_limits)}."
  }

  validation {
    condition     = length([for key, value in var.rate_limits : key if !can(regex("^[a-z][a-z0-9-]{0,62}$", key)) || value.limit < 10 || value.limit > 2000000000 || !contains([60, 120, 300, 600], value.window_seconds) || !contains(["block", "count", "captcha", "challenge"], value.action)]) == 0
    error_message = "rate_limits names must have only lowercase letters, digits and -. limit must be from 10 to 2000000000, window_seconds 60, 120, 300 or 600, and action block, count, captcha or challenge. Invalid keys: ${join(", ", [for key, value in var.rate_limits : key if !can(regex("^[a-z][a-z0-9-]{0,62}$", key)) || value.limit < 10 || value.limit > 2000000000 || !contains([60, 120, 300, 600], value.window_seconds) || !contains(["block", "count", "captcha", "challenge"], value.action)])}."
  }

  validation {
    condition     = length([for key, value in var.rate_limits : key if length([for path in value.paths : path if !startswith(path, "/")]) > 0]) == 0
    error_message = "rate_limits[*].paths must start with /. Invalid keys: ${join(", ", [for key, value in var.rate_limits : key if length([for path in value.paths : path if !startswith(path, "/")]) > 0])}."
  }
}

variable "rules" {
  description = "Your own rules, by a name, in the order of priority. action is block (default), allow, count, captcha or challenge. All conditions must match. A condition has field: path, query, query:<name> for one argument, method, body, cookies, header:<name>, ja4 (the fingerprint of the TLS client, only for CloudFront and load balancers), ip (keys of ip_sets), country, label or asn; compare: equals, starts_with, ends_with, contains, contains_word, regex, larger_than (bytes), sql_injection or cross_site_scripting; values, where one is enough; and not = true to turn it around. Letters count as lowercase, unless case_sensitive = true. labels are added to the request for later rules. insert_headers gives your app headers with the request, for every action except block; AWS puts x-amzn-waf- in front of each name."
  type = map(object({
    priority       = number
    action         = optional(string, "block")
    labels         = optional(list(string), [])
    insert_headers = optional(map(string), {})
    conditions = list(object({
      field          = string
      compare        = optional(string, "equals")
      values         = optional(list(string), [])
      not            = optional(bool, false)
      case_sensitive = optional(bool, false)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.rules : key if !can(regex("^[a-z][a-z0-9-]{0,62}$", key)) || !contains(["block", "allow", "count", "captcha", "challenge"], value.action) || length(value.conditions) == 0]) == 0
    error_message = "rules names must have only lowercase letters, digits and -. action must be block, allow, count, captcha or challenge, and conditions needs at least one entry. Invalid keys: ${join(", ", [for key, value in var.rules : key if !can(regex("^[a-z][a-z0-9-]{0,62}$", key)) || !contains(["block", "allow", "count", "captcha", "challenge"], value.action) || length(value.conditions) == 0])}."
  }

  validation {
    condition     = length(distinct([for rule in values(var.rules) : rule.priority])) == length(var.rules)
    error_message = "rules have the same priority twice."
  }

  validation {
    condition     = length([for key, value in var.rules : key if value.action == "block" && length(value.insert_headers) > 0 || length([for name, text in value.insert_headers : name if !can(regex("^[a-zA-Z0-9._$-]{1,64}$", name)) || length(text) < 1 || length(text) > 255]) > 0]) == 0
    error_message = "rules[*].insert_headers do not work with action block. Names have 1 to 64 letters, digits and . _ $ -, and values 1 to 255 characters. Invalid keys: ${join(", ", [for key, value in var.rules : key if value.action == "block" && length(value.insert_headers) > 0 || length([for name, text in value.insert_headers : name if !can(regex("^[a-zA-Z0-9._$-]{1,64}$", name)) || length(text) < 1 || length(text) > 255]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if length([for condition in value.conditions : condition if !contains(["path", "query", "method", "body", "cookies", "ja4", "ip", "country", "label", "asn"], condition.field) && !can(regex("^(header|query):[A-Za-z0-9_.-]+$", condition.field)) || !contains(["equals", "starts_with", "ends_with", "contains", "contains_word", "regex", "larger_than", "sql_injection", "cross_site_scripting"], condition.compare)]) > 0]) == 0
    error_message = "rules[*].conditions need field path, query, query:<name>, method, body, cookies, header:<name>, ja4, ip, country, label or asn, and a compare from the README. Invalid keys: ${join(", ", [for key, value in var.rules : key if length([for condition in value.conditions : condition if !contains(["path", "query", "method", "body", "cookies", "ja4", "ip", "country", "label", "asn"], condition.field) && !can(regex("^(header|query):[A-Za-z0-9_.-]+$", condition.field)) || !contains(["equals", "starts_with", "ends_with", "contains", "contains_word", "regex", "larger_than", "sql_injection", "cross_site_scripting"], condition.compare)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if length([for condition in value.conditions : condition if contains(["sql_injection", "cross_site_scripting"], condition.compare) != (length(condition.values) == 0)]) > 0]) == 0
    error_message = "rules[*].conditions need values, except with sql_injection and cross_site_scripting. Invalid keys: ${join(", ", [for key, value in var.rules : key if length([for condition in value.conditions : condition if contains(["sql_injection", "cross_site_scripting"], condition.compare) != (length(condition.values) == 0)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if length([for condition in value.conditions : condition if contains(["ip", "country", "label", "asn"], condition.field) && condition.compare != "equals" || condition.field == "ja4" && contains(["sql_injection", "cross_site_scripting"], condition.compare)]) > 0]) == 0
    error_message = "rules[*].conditions with ip, country, label and asn work only with compare equals, and ja4 not with sql_injection and cross_site_scripting. Invalid keys: ${join(", ", [for key, value in var.rules : key if length([for condition in value.conditions : condition if contains(["ip", "country", "label", "asn"], condition.field) && condition.compare != "equals" || condition.field == "ja4" && contains(["sql_injection", "cross_site_scripting"], condition.compare)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if length([for condition in value.conditions : condition if condition.field == "ip" && length(setsubtract(condition.values, keys(var.ip_sets))) > 0]) > 0]) == 0
    error_message = "rules[*].conditions with ip take keys of ip_sets. Invalid keys: ${join(", ", [for key, value in var.rules : key if length([for condition in value.conditions : condition if condition.field == "ip" && length(setsubtract(condition.values, keys(var.ip_sets))) > 0]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.rules : key if length([for condition in value.conditions : condition if condition.field == "country" && !alltrue([for code in condition.values : can(regex("^[A-Z]{2}$", code))]) || contains(["asn"], condition.field) && !alltrue([for number in condition.values : can(tonumber(number))]) || condition.compare == "larger_than" && !alltrue([for number in condition.values : can(tonumber(number))])]) > 0]) == 0
    error_message = "rules[*].conditions: country takes two capital letters, asn and larger_than take numbers. Invalid keys: ${join(", ", [for key, value in var.rules : key if length([for condition in value.conditions : condition if condition.field == "country" && !alltrue([for code in condition.values : can(regex("^[A-Z]{2}$", code))]) || contains(["asn"], condition.field) && !alltrue([for number in condition.values : can(tonumber(number))]) || condition.compare == "larger_than" && !alltrue([for number in condition.values : can(tonumber(number))])]) > 0])}."
  }
}

variable "upload_paths" {
  description = "Paths that take files or bodies above 8 KB, by how they start, such as /upload. WAF blocks such bodies everywhere else, and all other rules still count on these paths. Empty blocks them on every path as long as the rule set common is on."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for path in var.upload_paths : can(regex("^/[!-~]{0,199}$", path))]) && length(distinct(var.upload_paths)) == length(var.upload_paths)
    error_message = "upload_paths must be different paths that start with /, such as /upload, with at most 200 characters. Got ${jsonencode(var.upload_paths)}."
  }

  validation {
    condition     = length(var.upload_paths) == 0 || !contains(keys(var.rules), "large-bodies")
    error_message = "upload_paths makes a rule with the name large-bodies. Give your own rule another name."
  }
}

variable "ip_sets" {
  description = "Lists of address ranges for conditions of rules, by a key."
  type        = map(list(string))
  default     = {}
  nullable    = false

  validation {
    condition     = length([for key, value in var.ip_sets : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length(value) == 0 || !alltrue([for range in value : can(cidrhost(range, 0)) && can(regex("^[0-9a-fA-F.:]+/[0-9]{1,3}$", range)) && !endswith(range, "/0")])]) == 0
    error_message = "ip_sets keys must have only lowercase letters, digits and -, and the values ranges such as 203.0.113.0/24, not /0. Invalid keys: ${join(", ", [for key, value in var.ip_sets : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || length(value) == 0 || !alltrue([for range in value : can(cidrhost(range, 0)) && can(regex("^[0-9a-fA-F.:]+/[0-9]{1,3}$", range)) && !endswith(range, "/0")])])}."
  }
}

variable "own_rules_capacity" {
  description = "Room for your own rules in units of AWS (WCU). A change makes the rule group again without a gap. More than 1500 for everything together costs extra until 2027-01-31."
  type        = number
  default     = 500
  nullable    = false

  validation {
    condition     = var.own_rules_capacity >= 1 && var.own_rules_capacity <= 5000 && floor(var.own_rules_capacity) == var.own_rules_capacity
    error_message = "own_rules_capacity must be a whole number from 1 to 5000. Got ${var.own_rules_capacity}."
  }
}

variable "rule_groups" {
  description = "Rule groups that exist already, such as one of AWS Marketplace or of your security team, by a label: arn, priority from 500 to 9999 (after the rules of this module), count_only, and actions, which changes single rules, such as { BadBots = \"count\" }."
  type = map(object({
    arn        = string
    priority   = number
    count_only = optional(bool, false)
    actions    = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.rule_groups : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || !can(regex("^arn:aws[a-z-]*:wafv2:.+/rulegroup/.+$", value.arn)) || value.priority < 500 || value.priority > 9999]) == 0
    error_message = "rule_groups keys must have only lowercase letters, digits and -, arn must be the ARN of a rule group, and priority from 500 to 9999. Invalid keys: ${join(", ", [for key, value in var.rule_groups : key if !can(regex("^[a-z][a-z0-9-]*$", key)) || !can(regex("^arn:aws[a-z-]*:wafv2:.+/rulegroup/.+$", value.arn)) || value.priority < 500 || value.priority > 9999])}."
  }

  validation {
    condition     = length(distinct([for group in values(var.rule_groups) : group.priority])) == length(var.rule_groups)
    error_message = "rule_groups have the same priority twice."
  }

  validation {
    condition     = length([for key, value in var.rule_groups : key if length([for action in values(value.actions) : action if !contains(["count", "allow", "block", "captcha", "challenge"], action)]) > 0]) == 0
    error_message = "rule_groups[*].actions must map the name of a rule to count, allow, block, captcha or challenge. Invalid keys: ${join(", ", [for key, value in var.rule_groups : key if length([for action in values(value.actions) : action if !contains(["count", "allow", "block", "captcha", "challenge"], action)]) > 0])}."
  }
}

variable "client_ip_header" {
  description = "Header with the address of the visitor, such as X-Forwarded-For, when a proxy or CDN is in front. Use it only when nobody can reach the app without that proxy, because everybody can write a header. Null takes the address of the connection."
  type        = string
  default     = null

  validation {
    condition     = var.client_ip_header == null ? true : can(regex("^[A-Za-z0-9-]{1,255}$", var.client_ip_header))
    error_message = "client_ip_header must be the name of a header. Got \"${coalesce(var.client_ip_header, "null")}\"."
  }
}

variable "block_page" {
  description = "Answer for requests that your own rules block, in place of the empty 403 of AWS: status, content_type TEXT_HTML, TEXT_PLAIN or APPLICATION_JSON, body, and headers, such as { Retry-After = \"60\" }. for_default_action = true sends it also when default_action blocks."
  type = object({
    status             = optional(number, 403)
    content_type       = optional(string, "TEXT_HTML")
    body               = string
    headers            = optional(map(string), {})
    for_default_action = optional(bool, false)
  })
  default = null

  validation {
    condition     = try(var.block_page == null ? true : var.block_page.status >= 200 && var.block_page.status <= 599 && contains(["TEXT_HTML", "TEXT_PLAIN", "APPLICATION_JSON"], var.block_page.content_type) && length(var.block_page.body) >= 1 && length(var.block_page.body) <= 4096, false)
    error_message = "block_page needs a status from 200 to 599, content_type TEXT_HTML, TEXT_PLAIN or APPLICATION_JSON, and a body of 1 to 4096 characters."
  }

  validation {
    condition     = var.block_page == null ? true : length([for name, text in var.block_page.headers : name if lower(name) == "content-type" || !can(regex("^[a-zA-Z0-9._$-]{1,64}$", name)) || length(text) < 1 || length(text) > 255]) == 0
    error_message = "block_page.headers need names of 1 to 64 letters, digits and . _ $ -, but not content-type, and values of 1 to 255 characters."
  }

  validation {
    condition     = var.block_page == null ? true : !var.block_page.for_default_action || var.default_action == "block"
    error_message = "block_page.for_default_action needs default_action = \"block\"."
  }
}

variable "body_limit_kb" {
  description = "How much of a body WAF looks at, for CloudFront, API Gateway, Cognito and Verified Access: 16, 32, 48 or 64. PAID above 16 until 2027-01-31. An application load balancer has 8, which the provider cannot change yet."
  type        = number
  default     = 16
  nullable    = false

  validation {
    condition     = contains([16, 32, 48, 64], var.body_limit_kb)
    error_message = "body_limit_kb must be 16, 32, 48 or 64. Got ${var.body_limit_kb}."
  }
}

variable "token_domains" {
  description = "Domains that share the token of captcha and challenge, such as example.com for shop.example.com and www.example.com."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.token_domains) <= 10 && alltrue([for domain in var.token_domains : can(regex("^[a-z0-9-]+([.][a-z0-9-]+)+$", domain))])
    error_message = "token_domains must be at most 10 domains in lowercase."
  }
}

variable "token_valid_seconds" {
  description = "How long a visitor who solved a captcha, or whose browser passed a challenge, is not asked again. Null is 300 seconds, the value of AWS. captcha takes 60 to 259200 and challenge 300 to 259200. It counts for all rules of the web ACL."
  type = object({
    captcha   = optional(number, null)
    challenge = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for entry in [[var.token_valid_seconds.captcha, 60], [var.token_valid_seconds.challenge, 300]] : entry[0] == null ? true : entry[0] >= entry[1] && entry[0] <= 259200 && floor(entry[0]) == entry[0]])
    error_message = "token_valid_seconds.captcha must be a whole number from 60 to 259200, and challenge from 300 to 259200. Got ${jsonencode(var.token_valid_seconds)}."
  }
}

variable "hidden_data" {
  description = "Data that WAF never shows, not in logs and not in the sampled requests, by a label, at most 26. field is header, cookie or query_argument with their names in keys, or query or body for all of it. hash = true writes a hash in place of REDACTED, so that equal values can still be found. Less data also makes it harder to find out why a request was blocked."
  type = map(object({
    field = string
    keys  = optional(set(string), [])
    hash  = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.hidden_data) <= 26 && length([for key, value in var.hidden_data : key if !contains(["header", "cookie", "query_argument", "query", "body"], value.field) || contains(["query", "body"], value.field) != (length(value.keys) == 0) || length(value.keys) > 100 || length([for name in value.keys : name if length(trimspace(name)) < 1 || length(name) > 64]) > 0]) == 0
    error_message = "hidden_data takes at most 26 entries. field must be header, cookie or query_argument with 1 to 100 keys of at most 64 characters, or query or body without keys. Got ${jsonencode(var.hidden_data)}."
  }
}

variable "captcha_key_domains" {
  description = "Domains where your own page shows the captcha with JavaScript. Makes the key in the output captcha_api_key."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.captcha_key_domains) <= 5 && alltrue([for domain in var.captcha_key_domains : can(regex("^[a-z0-9-]+([.][a-z0-9-]+)+$", domain))])
    error_message = "captcha_key_domains must be at most 5 domains in lowercase."
  }
}

variable "logs" {
  description = "Log of the requests, off by default: set create = true. It goes to a new log group with retention_in_days (3), or to destination, as { arn }: a bucket or Firehose stream with a name that starts with aws-waf-logs-. actions keeps only these results, such as [\"BLOCK\", \"COUNT\"]. hidden_headers are not written; authorization and cookie are hidden by default. hide_query also hides the query, and hide_path the path. labels also keeps requests with one of these full names of a label, such as awswaf:managed:aws:bot-control:bot:verified."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
    destination       = optional(object({ arn = string }), null)
    actions           = optional(set(string), [])
    hidden_headers    = optional(set(string), ["authorization", "cookie"])
    hide_query        = optional(bool, false)
    hide_path         = optional(bool, false)
    labels            = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days must be a period that CloudWatch Logs has, such as 3, 7, 30 or 365. Got ${var.logs.retention_in_days}."
  }

  validation {
    condition     = var.logs.destination == null ? true : can(regex("^arn:aws[a-z-]*:(s3:::aws-waf-logs-|firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/aws-waf-logs-|logs:[a-z0-9-]+:[0-9]{12}:log-group:aws-waf-logs-).+$", var.logs.destination.arn))
    error_message = "logs.destination.arn must be a bucket, Firehose stream or log group with a name that starts with aws-waf-logs-. AWS takes no other."
  }

  validation {
    condition     = length(setsubtract(var.logs.actions, ["ALLOW", "BLOCK", "COUNT", "CAPTCHA", "CHALLENGE", "EXCLUDED_AS_COUNT"])) == 0
    error_message = "logs.actions must be ALLOW, BLOCK, COUNT, CAPTCHA, CHALLENGE or EXCLUDED_AS_COUNT."
  }

  validation {
    condition     = alltrue([for label in var.logs.labels : can(regex("^[0-9A-Za-z_:-]+$", label)) && length(label) <= 1024 && strcontains(label, ":")])
    error_message = "logs.labels must be full names of labels with their prefix, such as awswaf:managed:aws:bot-control:bot:verified. Got ${join(", ", var.logs.labels)}."
  }
}

variable "encryption" {
  description = "Encryption of the log group of logs: customer_key uses kms_key_arn, aws_key uses the key of AWS."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the log group of logs. Needed with encryption customer_key. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = !(var.logs.create && var.logs.destination == null) || (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: blocked_requests and allowed_requests, in 5 minutes. Only you know what is normal, so each exists only with an entry in thresholds."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}
