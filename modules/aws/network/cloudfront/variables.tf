variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes the policies, functions and keys again, but keeps the distribution."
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
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 60
    error_message = "<application>-<environment>-<name> must be at most 60 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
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

variable "type" {
  description = "standard (default) is one site with its domain names. multi_tenant is one setup for many customers, each with own domains, see tenants. A change makes a new distribution."
  type        = string
  default     = "standard"
  nullable    = false

  validation {
    condition     = contains(["standard", "multi_tenant"], var.type)
    error_message = "type must be standard or multi_tenant."
  }

  validation {
    condition     = var.type == "standard" || length(var.domain_names) == 0 && var.static_ips == null && var.rollout == null && !var.staging && var.client_certificates == null && var.connection_function == null && var.cache_tag_header == null
    error_message = "With multi_tenant, AWS has no domain_names, static_ips, staging, rollout, client_certificates, connection_function and cache_tag_header for the distribution. Domains and static IPs belong to tenants and connection_groups."
  }
}

variable "enabled" {
  description = "false switches the site off for everybody."
  type        = bool
  default     = true
  nullable    = false
}

variable "comment" {
  description = "Text in the console. Null uses the name."
  type        = string
  default     = null

  validation {
    condition     = var.comment == null ? true : length(var.comment) <= 128
    error_message = "comment must be at most 128 characters."
  }
}

variable "domain_names" {
  description = "Your names for the site, such as www.example.com. They must be in the certificate, and DNS must point to the output domain_name. Without one the site has the name that AWS gives."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for name in var.domain_names : can(regex("^([*][.])?([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?[.])+[a-z]{2,}$", name))])
    error_message = "domain_names must be names such as www.example.com or *.example.com, in lowercase."
  }

  validation {
    condition     = length(var.domain_names) == 0 || var.certificate_arn != null
    error_message = "domain_names need certificate_arn."
  }
}

variable "certificate_arn" {
  description = "ARN of a certificate of security/acm in us-east-1, also when everything else is in another Region."
  type        = string
  default     = null

  validation {
    condition     = var.certificate_arn == null ? true : can(regex("^arn:aws[a-z-]*:acm:us-east-1:[0-9]{12}:certificate/.+$", var.certificate_arn))
    error_message = "certificate_arn must be a certificate in us-east-1. CloudFront takes no other Region."
  }
}

variable "minimum_tls" {
  description = "Oldest encryption that a visitor may use, with your own certificate: TLSv1.2_2025 (default), TLSv1.2_2021 or TLSv1.3_2025."
  type        = string
  default     = "TLSv1.2_2025"
  nullable    = false

  validation {
    condition     = contains(["TLSv1.2_2021", "TLSv1.2_2025", "TLSv1.3_2025"], var.minimum_tls)
    error_message = "minimum_tls must be TLSv1.2_2021, TLSv1.2_2025 or TLSv1.3_2025."
  }
}

variable "index_file" {
  description = "File for the address /. Null (default) uses index.html when the default origin is s3, and nothing otherwise."
  type        = string
  default     = null
}

variable "single_page_app" {
  description = "Send index.html for every address that does not exist, as React, Vue and Angular apps need it."
  type        = bool
  default     = false
  nullable    = false
}

variable "edge_locations" {
  description = "Where the copies are: cheapest (default: the United States, Mexico, Canada, Europe, Israel and Turkiye), most (also Africa, the Middle East, Japan, India and more of Asia) or all (fastest everywhere, also South America, Australia and New Zealand). Visitors elsewhere are served from farther away. Only for type standard."
  type        = string
  default     = "cheapest"
  nullable    = false

  validation {
    condition     = contains(["all", "most", "cheapest"], var.edge_locations)
    error_message = "edge_locations must be all, most or cheapest."
  }
}

variable "ipv6" {
  description = "Also answer over IPv6. Only for type standard; connection_groups have their own."
  type        = bool
  default     = true
  nullable    = false
}

variable "http_version" {
  description = "Newest HTTP version: http2and3 (default), http3, http2 or http1.1."
  type        = string
  default     = "http2and3"
  nullable    = false

  validation {
    condition     = contains(["http1.1", "http2", "http2and3", "http3"], var.http_version)
    error_message = "http_version must be http1.1, http2, http2and3 or http3."
  }
}

variable "origins" {
  description = "Where the content comes from, by a label. type s3 is a private bucket with domain_name = bucket_regional_domain_name. lambda is a function URL with domain_name, and function_arn, so that only this site may call it. A request with a body then needs the header x-amz-content-sha256 with its SHA-256. web is any public HTTPS address. private is a load balancer or server without a public address: arn, or vpc_origin = { id, account_id } of one that exists, with domain_name for the certificate. The other fields are optional."
  type = map(object({
    type                   = string
    domain_name            = string
    path                   = optional(string, null)
    function_arn           = optional(string, null)
    arn                    = optional(string, null)
    vpc_origin             = optional(object({ id = string, account_id = optional(string, null) }), null)
    protocol               = optional(string, "https")
    http_port              = optional(number, 80)
    https_port             = optional(number, 443)
    ip_type                = optional(string, null)
    headers                = optional(map(string), {})
    client_certificate_arn = optional(string, null)
    read_seconds           = optional(number, 30)
    keepalive_seconds      = optional(number, 5)
    complete_seconds       = optional(number, null)
    connect_attempts       = optional(number, 3)
    connect_seconds        = optional(number, 10)
    shield_region          = optional(string, null)
  }))
  nullable = false

  validation {
    condition     = length(var.origins) > 0
    error_message = "origins needs at least one entry."
  }

  validation {
    condition     = length([for key, value in var.origins : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || !contains(["s3", "lambda", "web", "private"], value.type) || strcontains(value.domain_name, "/")]) == 0
    error_message = "origins labels must have only lowercase letters, digits, _ and -, type must be s3, lambda, web or private, and domain_name has no https:// and no path. Invalid keys: ${join(", ", [for key, value in var.origins : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || !contains(["s3", "lambda", "web", "private"], value.type) || strcontains(value.domain_name, "/")])}."
  }

  validation {
    condition     = length([for key, value in var.origins : key if(value.type == "lambda") != (value.function_arn != null)]) == 0
    error_message = "origins of type lambda need function_arn, so that this site may call the function. Other types take none. Invalid keys: ${join(", ", [for key, value in var.origins : key if(value.type == "lambda") != (value.function_arn != null)])}."
  }

  validation {
    condition     = length([for key, value in var.origins : key if value.type == "private" ? (value.arn == null) == (value.vpc_origin == null) : value.arn != null || value.vpc_origin != null]) == 0
    error_message = "origins of type private need exactly one of arn and vpc_origin. Other types take neither. Invalid keys: ${join(", ", [for key, value in var.origins : key if value.type == "private" ? (value.arn == null) == (value.vpc_origin == null) : value.arn != null || value.vpc_origin != null])}."
  }

  validation {
    condition     = length([for key, value in var.origins : key if !try(value.arn == null ? true : can(regex("^arn:aws[a-z-]*:(elasticloadbalancing|ec2):[a-z0-9-]+:[0-9]{12}:(loadbalancer/(app|net)/.+|instance/i-[0-9a-f]+)$", value.arn)), false) || !try(value.function_arn == null ? true : value.type == "lambda" && can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9$_-]+)?$", value.function_arn)), false)]) == 0
    error_message = "origins[*].arn must be the ARN of an application or network load balancer or an EC2 instance, and function_arn belongs to type lambda. Invalid keys: ${join(", ", [for key, value in var.origins : key if !try(value.arn == null ? true : can(regex("^arn:aws[a-z-]*:(elasticloadbalancing|ec2):[a-z0-9-]+:[0-9]{12}:(loadbalancer/(app|net)/.+|instance/i-[0-9a-f]+)$", value.arn)), false) || !try(value.function_arn == null ? true : value.type == "lambda" && can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9$_-]+)?$", value.function_arn)), false)])}."
  }

  validation {
    condition     = length([for key, value in var.origins : key if !contains(["https", "http", "same"], value.protocol) || !try(value.path == null ? true : startswith(value.path, "/") && !endswith(value.path, "/"), false) || !try(value.ip_type == null ? true : contains(["ipv4", "ipv6", "dualstack"], value.ip_type), false)]) == 0
    error_message = "origins[*].protocol must be https, http or same, path must start and not end with a slash, and ip_type must be ipv4, ipv6 or dualstack. Invalid keys: ${join(", ", [for key, value in var.origins : key if !contains(["https", "http", "same"], value.protocol) || !try(value.path == null ? true : startswith(value.path, "/") && !endswith(value.path, "/"), false) || !try(value.ip_type == null ? true : contains(["ipv4", "ipv6", "dualstack"], value.ip_type), false)])}."
  }

  validation {
    condition     = length([for key, value in var.origins : key if value.read_seconds < 1 || value.read_seconds > 180 || value.keepalive_seconds < 1 || value.keepalive_seconds > 300 || value.connect_attempts < 1 || value.connect_attempts > 3 || value.connect_seconds < 1 || value.connect_seconds > 10 || !try(value.complete_seconds == null ? true : value.complete_seconds >= value.read_seconds, false)]) == 0
    error_message = "origins: read_seconds must be from 1 to 180, keepalive_seconds from 1 to 300, connect_attempts from 1 to 3, connect_seconds from 1 to 10, and complete_seconds not less than read_seconds. Invalid keys: ${join(", ", [for key, value in var.origins : key if value.read_seconds < 1 || value.read_seconds > 180 || value.keepalive_seconds < 1 || value.keepalive_seconds > 300 || value.connect_attempts < 1 || value.connect_attempts > 3 || value.connect_seconds < 1 || value.connect_seconds > 10 || !try(value.complete_seconds == null ? true : value.complete_seconds >= value.read_seconds, false)])}."
  }

  validation {
    condition     = length([for key, value in var.origins : key if length([for name in keys(value.headers) : name if can(regex("(?i)^(cache-control|connection|content-length|cookie|host|if-match|if-modified-since|if-none-match|if-range|if-unmodified-since|max-forwards|pragma|proxy-authenticate|proxy-authorization|proxy-connection|range|request-range|te|trailer|transfer-encoding|upgrade|via|x-amz-.*|x-edge-.*|x-real-ip)$", name)) || lower(name) == "authorization" && contains(["s3", "lambda"], value.type)]) > 0]) == 0
    error_message = "origins[*].headers must not have names that CloudFront refuses, such as Host, Cookie, Cache-Control, Range, Via, If-..., X-Real-Ip, X-Amz- and X-Edge-, and no Authorization with type s3 and lambda, where CloudFront signs itself. Invalid keys: ${join(", ", [for key, value in var.origins : key if length([for name in keys(value.headers) : name if can(regex("(?i)^(cache-control|connection|content-length|cookie|host|if-match|if-modified-since|if-none-match|if-range|if-unmodified-since|max-forwards|pragma|proxy-authenticate|proxy-authorization|proxy-connection|range|request-range|te|trailer|transfer-encoding|upgrade|via|x-amz-.*|x-edge-.*|x-real-ip)$", name)) || lower(name) == "authorization" && contains(["s3", "lambda"], value.type)]) > 0])}."
  }
}

variable "origin_groups" {
  description = "Two origins, so that the second one answers when the first fails, by a label: first, second and on_status (500, 502, 503 and 504). Works for reads only. Use the label as origin."
  type = map(object({
    first     = string
    second    = string
    on_status = optional(set(number), [500, 502, 503, 504])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.origin_groups : key if !contains(keys(var.origins), value.first) || !contains(keys(var.origins), value.second) || value.first == value.second || contains(keys(var.origins), key) || length(setsubtract(value.on_status, [403, 404, 416, 429, 500, 502, 503, 504])) > 0 || length(value.on_status) == 0]) == 0
    error_message = "origin_groups need two different labels of origins, a label of their own, and on_status from 403, 404, 416, 429, 500, 502, 503 and 504. Invalid keys: ${join(", ", [for key, value in var.origin_groups : key if !contains(keys(var.origins), value.first) || !contains(keys(var.origins), value.second) || value.first == value.second || contains(keys(var.origins), key) || length(setsubtract(value.on_status, [403, 404, 416, 429, 500, 502, 503, 504])) > 0 || length(value.on_status) == 0])}."
  }
}

variable "default_behavior" {
  description = "Rules for every address that is in none of behaviors. origin is a label of origins. cache: optimized, off, origin (follows the headers of the origin) or a label of cache_policies; default is optimized for s3 and off for others. forward, what the origin sees: everything, everything_but_host, cors_s3 or a label of request_policies. response_headers: security (default), cors, cors_security, none or a label of response_headers_policies. http: redirect (default), refuse or allow. functions: request and response to labels of functions. key_groups makes content private for signed links."
  type = object({
    origin           = optional(string, null)
    methods          = optional(string, null)
    cache            = optional(string, null)
    forward          = optional(string, null)
    response_headers = optional(string, "security")
    http             = optional(string, "redirect")
    compress         = optional(bool, true)
    functions        = optional(map(string), {})
    lambda_functions = optional(map(object({
      arn          = string
      include_body = optional(bool, false)
    })), {})
    key_groups       = optional(list(string), [])
    field_encryption = optional(string, null)
    realtime_logs    = optional(string, null)
    grpc             = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !(!try(var.default_behavior.origin == null ? true : contains(concat(keys(var.origins), keys(var.origin_groups)), var.default_behavior.origin), false) || (var.default_behavior.origin == null && length(var.origins) != 1))
    error_message = "default_behavior: origin must be a label of origins or origin_groups. It can be left out only when there is one origin."
  }

  validation {
    condition     = !(!try(var.default_behavior.methods == null ? true : contains(["read", "read_options", "all"], var.default_behavior.methods), false) || !contains(["redirect", "refuse", "allow"], var.default_behavior.http))
    error_message = "default_behavior: methods must be read, read_options or all, and http redirect, refuse or allow."
  }

  validation {
    condition     = !(length(setsubtract(keys(var.default_behavior.functions), ["request", "response"])) > 0 || length(setsubtract(values(var.default_behavior.functions), keys(var.functions))) > 0)
    error_message = "default_behavior: functions takes request and response, each with a label of functions."
  }

  validation {
    condition     = !(length(setsubtract(keys(var.default_behavior.lambda_functions), ["viewer-request", "viewer-response", "origin-request", "origin-response"])) > 0 || length([for item in values(var.default_behavior.lambda_functions) : item if !can(regex("^arn:aws[a-z-]*:lambda:us-east-1:[0-9]{12}:function:[A-Za-z0-9_-]+:[0-9]+$", item.arn))]) > 0)
    error_message = "default_behavior: lambda_functions takes viewer-request, viewer-response, origin-request and origin-response, each with the ARN of a numbered version in us-east-1."
  }

  validation {
    condition     = length(var.default_behavior.functions) == 0 || length(setintersection(keys(var.default_behavior.lambda_functions), ["viewer-request", "viewer-response"])) == 0
    error_message = "default_behavior: functions do not work together with viewer-request and viewer-response of lambda_functions. Use origin-request and origin-response, or only one kind."
  }

  validation {
    condition     = !(!try(var.default_behavior.field_encryption == null ? true : contains(keys(var.field_encryption), var.default_behavior.field_encryption), false) || !try(var.default_behavior.realtime_logs == null ? true : contains(keys(var.realtime_logs), var.default_behavior.realtime_logs), false))
    error_message = "default_behavior: field_encryption and realtime_logs must be labels of the inputs with these names."
  }
}

variable "behaviors" {
  description = "Rules for some addresses, in this order: the first path that fits counts, such as /api/* or *.jpg. The other fields are those of default_behavior."
  type = list(object({
    path             = string
    origin           = optional(string, null)
    methods          = optional(string, null)
    cache            = optional(string, null)
    forward          = optional(string, null)
    response_headers = optional(string, "security")
    http             = optional(string, "redirect")
    compress         = optional(bool, true)
    functions        = optional(map(string), {})
    lambda_functions = optional(map(object({
      arn          = string
      include_body = optional(bool, false)
    })), {})
    key_groups       = optional(list(string), [])
    field_encryption = optional(string, null)
    realtime_logs    = optional(string, null)
    grpc             = optional(bool, false)
  }))
  default  = []
  nullable = false

  validation {
    condition     = length([for value in var.behaviors : value if !try(value.origin == null ? true : contains(concat(keys(var.origins), keys(var.origin_groups)), value.origin), false) || (value.origin == null && length(var.origins) != 1)]) == 0
    error_message = "behaviors: origin must be a label of origins or origin_groups. It can be left out only when there is one origin. Wrong paths: ${join(", ", [for value in var.behaviors : value.path if !try(value.origin == null ? true : contains(concat(keys(var.origins), keys(var.origin_groups)), value.origin), false) || (value.origin == null && length(var.origins) != 1)])}."
  }

  validation {
    condition     = length([for value in var.behaviors : value if !try(value.methods == null ? true : contains(["read", "read_options", "all"], value.methods), false) || !contains(["redirect", "refuse", "allow"], value.http)]) == 0
    error_message = "behaviors: methods must be read, read_options or all, and http redirect, refuse or allow. Wrong paths: ${join(", ", [for value in var.behaviors : value.path if !try(value.methods == null ? true : contains(["read", "read_options", "all"], value.methods), false) || !contains(["redirect", "refuse", "allow"], value.http)])}."
  }

  validation {
    condition     = length([for value in var.behaviors : value if length(setsubtract(keys(value.functions), ["request", "response"])) > 0 || length(setsubtract(values(value.functions), keys(var.functions))) > 0]) == 0
    error_message = "behaviors: functions takes request and response, each with a label of functions. Wrong paths: ${join(", ", [for value in var.behaviors : value.path if length(setsubtract(keys(value.functions), ["request", "response"])) > 0 || length(setsubtract(values(value.functions), keys(var.functions))) > 0])}."
  }

  validation {
    condition     = length([for value in var.behaviors : value if length(setsubtract(keys(value.lambda_functions), ["viewer-request", "viewer-response", "origin-request", "origin-response"])) > 0 || length([for item in values(value.lambda_functions) : item if !can(regex("^arn:aws[a-z-]*:lambda:us-east-1:[0-9]{12}:function:[A-Za-z0-9_-]+:[0-9]+$", item.arn))]) > 0]) == 0
    error_message = "behaviors: lambda_functions takes viewer-request, viewer-response, origin-request and origin-response, each with the ARN of a numbered version in us-east-1. Wrong paths: ${join(", ", [for value in var.behaviors : value.path if length(setsubtract(keys(value.lambda_functions), ["viewer-request", "viewer-response", "origin-request", "origin-response"])) > 0 || length([for item in values(value.lambda_functions) : item if !can(regex("^arn:aws[a-z-]*:lambda:us-east-1:[0-9]{12}:function:[A-Za-z0-9_-]+:[0-9]+$", item.arn))]) > 0])}."
  }

  validation {
    condition     = length([for value in var.behaviors : value if length(value.functions) > 0 && length(setintersection(keys(value.lambda_functions), ["viewer-request", "viewer-response"])) > 0]) == 0
    error_message = "behaviors: functions do not work together with viewer-request and viewer-response of lambda_functions. Use origin-request and origin-response, or only one kind. Wrong paths: ${join(", ", [for value in var.behaviors : value.path if length(value.functions) > 0 && length(setintersection(keys(value.lambda_functions), ["viewer-request", "viewer-response"])) > 0])}."
  }

  validation {
    condition     = length([for value in var.behaviors : value if !try(value.field_encryption == null ? true : contains(keys(var.field_encryption), value.field_encryption), false) || !try(value.realtime_logs == null ? true : contains(keys(var.realtime_logs), value.realtime_logs), false)]) == 0
    error_message = "behaviors: field_encryption and realtime_logs must be labels of the inputs with these names. Wrong paths: ${join(", ", [for value in var.behaviors : value.path if !try(value.field_encryption == null ? true : contains(keys(var.field_encryption), value.field_encryption), false) || !try(value.realtime_logs == null ? true : contains(keys(var.realtime_logs), value.realtime_logs), false)])}."
  }

  validation {
    condition     = length(distinct([for value in var.behaviors : value.path])) == length(var.behaviors)
    error_message = "behaviors must have each path only once."
  }
}

variable "cache_policies" {
  description = "Your own rules for how long copies live, by a label: default_seconds (86400), min_seconds (1) and max_seconds (31536000), and which headers, cookies and query_strings make another copy. A single * takes all cookies or query strings."
  type = map(object({
    default_seconds      = optional(number, 86400)
    min_seconds          = optional(number, 1)
    max_seconds          = optional(number, 31536000)
    headers              = optional(set(string), [])
    cookies              = optional(set(string), [])
    except_cookies       = optional(set(string), [])
    query_strings        = optional(set(string), [])
    except_query_strings = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.cache_policies : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || contains(["optimized", "off", "origin"], key) || value.min_seconds > value.default_seconds || value.default_seconds > value.max_seconds || contains(value.headers, "*")]) == 0
    error_message = "cache_policies labels must not be optimized, off or origin, min_seconds, default_seconds and max_seconds must rise, and headers must be named. Invalid keys: ${join(", ", [for key, value in var.cache_policies : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || contains(["optimized", "off", "origin"], key) || value.min_seconds > value.default_seconds || value.default_seconds > value.max_seconds || contains(value.headers, "*")])}."
  }

  validation {
    condition     = length([for key, value in var.cache_policies : key if length(value.cookies) > 0 && length(value.except_cookies) > 0 || length(value.query_strings) > 0 && length(value.except_query_strings) > 0]) == 0
    error_message = "cache_policies take cookies or except_cookies, and query_strings or except_query_strings, not both. Invalid keys: ${join(", ", [for key, value in var.cache_policies : key if length(value.cookies) > 0 && length(value.except_cookies) > 0 || length(value.query_strings) > 0 && length(value.except_query_strings) > 0])}."
  }
}

variable "request_policies" {
  description = "Your own choice of what the origin sees besides the cache key, by a label: headers, cookies and query_strings. A single * takes all."
  type = map(object({
    headers              = optional(set(string), [])
    cookies              = optional(set(string), [])
    except_cookies       = optional(set(string), [])
    query_strings        = optional(set(string), [])
    except_query_strings = optional(set(string), [])
    except_headers       = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.request_policies : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || contains(["everything", "everything_but_host", "cors_s3"], key)]) == 0
    error_message = "request_policies labels must not be everything, everything_but_host or cors_s3. Invalid keys: ${join(", ", [for key, value in var.request_policies : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || contains(["everything", "everything_but_host", "cors_s3"], key)])}."
  }

  validation {
    condition     = length([for key, value in var.request_policies : key if length(value.cookies) > 0 && length(value.except_cookies) > 0 || length(value.query_strings) > 0 && length(value.except_query_strings) > 0 || length(value.headers) > 0 && length(value.except_headers) > 0]) == 0
    error_message = "request_policies take a list or its except_ list, not both. Invalid keys: ${join(", ", [for key, value in var.request_policies : key if length(value.cookies) > 0 && length(value.except_cookies) > 0 || length(value.query_strings) > 0 && length(value.except_query_strings) > 0 || length(value.headers) > 0 && length(value.except_headers) > 0])}."
  }
}

variable "response_headers_policies" {
  description = "Your own headers for the visitor, by a label. The security headers are on: hsts_seconds (31536000), no_sniff, frames (DENY, SAMEORIGIN or none) and referrer (none switches it off). content_security_policy is off. cors: origins, methods, headers, expose, credentials, max_age_seconds. add and remove are other headers. server_timing_percent shows timings for debugging."
  type = map(object({
    hsts_seconds            = optional(number, 31536000)
    hsts_subdomains         = optional(bool, false)
    hsts_preload            = optional(bool, false)
    no_sniff                = optional(bool, true)
    frames                  = optional(string, "SAMEORIGIN")
    referrer                = optional(string, "strict-origin-when-cross-origin")
    content_security_policy = optional(string, null)
    cors = optional(object({
      origins         = set(string)
      methods         = optional(set(string), ["GET", "HEAD", "OPTIONS"])
      headers         = optional(set(string), ["*"])
      expose          = optional(set(string), [])
      credentials     = optional(bool, false)
      max_age_seconds = optional(number, 600)
    }), null)
    add                   = optional(map(string), {})
    remove                = optional(set(string), [])
    server_timing_percent = optional(number, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.response_headers_policies : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || contains(["security", "cors", "cors_security", "none"], key) || !contains(["DENY", "SAMEORIGIN", "none"], value.frames)]) == 0
    error_message = "response_headers_policies labels must not be security, cors, cors_security or none, and frames must be DENY, SAMEORIGIN or none. Invalid keys: ${join(", ", [for key, value in var.response_headers_policies : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || contains(["security", "cors", "cors_security", "none"], key) || !contains(["DENY", "SAMEORIGIN", "none"], value.frames)])}."
  }

  validation {
    condition     = length([for key, value in var.response_headers_policies : key if !try(value.cors == null ? true : !(value.cors.credentials && (contains(value.cors.origins, "*") || contains(value.cors.headers, "*") || contains(value.cors.methods, "ALL"))), false)]) == 0
    error_message = "response_headers_policies: a browser refuses cors.credentials together with *. Name the origins, headers and methods. Invalid keys: ${join(", ", [for key, value in var.response_headers_policies : key if !try(value.cors == null ? true : !(value.cors.credentials && (contains(value.cors.origins, "*") || contains(value.cors.headers, "*") || contains(value.cors.methods, "ALL"))), false)])}."
  }
}

variable "functions" {
  description = "Small JavaScript functions that run at every request in less than a millisecond, by a label: code, comment and key_value_store, a label of key_value_stores."
  type = map(object({
    code            = string
    comment         = optional(string, null)
    key_value_store = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.functions : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || length(value.code) > 10240 || !try(value.key_value_store == null ? true : contains(keys(var.key_value_stores), value.key_value_store), false)]) == 0
    error_message = "functions: code must be at most 10,240 characters, and key_value_store a label of key_value_stores. Invalid keys: ${join(", ", [for key, value in var.functions : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || length(value.code) > 10240 || !try(value.key_value_store == null ? true : contains(keys(var.key_value_stores), value.key_value_store), false)])}."
  }
}

variable "key_value_stores" {
  description = "Small tables that functions can read, such as redirects, by a label. values is the content, and Terraform removes everything else in it. Leave values out to fill it another way. Not for secrets."
  type = map(object({
    comment = optional(string, null)
    values  = optional(map(string), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.key_value_stores : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key))]) == 0
    error_message = "key_value_stores labels must have only lowercase letters, digits, _ and -. Invalid keys: ${join(", ", [for key, value in var.key_value_stores : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key))])}."
  }
}

variable "public_keys" {
  description = "Public keys (PEM text) for signed links and for field_encryption, by a label. Keep the private key in your app, never here."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length([for key, value in var.public_keys : key if !strcontains(value, "BEGIN PUBLIC KEY")]) == 0
    error_message = "public_keys must be public keys that start with -----BEGIN PUBLIC KEY-----. Invalid keys: ${join(", ", [for key, value in var.public_keys : key if !strcontains(value, "BEGIN PUBLIC KEY")])}."
  }
}

variable "key_groups" {
  description = "Which public keys may sign links, by a label: labels of public_keys. Use the label in key_groups of a behavior."
  type        = map(list(string))
  default     = {}
  nullable    = false

  validation {
    condition     = length([for key, value in var.key_groups : key if length(value) == 0 || length(value) > 5 || length(setsubtract(value, keys(var.public_keys))) > 0]) == 0
    error_message = "key_groups need 1 to 5 labels of public_keys. Invalid keys: ${join(", ", [for key, value in var.key_groups : key if length(value) == 0 || length(value) > 5 || length(setsubtract(value, keys(var.public_keys))) > 0])}."
  }
}

variable "field_encryption" {
  description = "Encrypt single fields of a form before they reach your origin, by a label: fields, such as card_number, and public_key, a label of public_keys. The behavior needs methods all."
  type = map(object({
    public_key = string
    fields     = set(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.field_encryption : key if !contains(keys(var.public_keys), value.public_key) || length(value.fields) == 0 || length(value.fields) > 10]) == 0
    error_message = "field_encryption needs a label of public_keys and 1 to 10 fields. Invalid keys: ${join(", ", [for key, value in var.field_encryption : key if !contains(keys(var.public_keys), value.public_key) || length(value.fields) == 0 || length(value.fields) > 10])}."
  }
}

variable "error_pages" {
  description = "Your own pages for errors, by status, with the status as key: page, such as /404.html, status for the visitor (the same by default) and cache_seconds (10)."
  type = map(object({
    page          = optional(string, null)
    status        = optional(number, null)
    cache_seconds = optional(number, 10)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.error_pages : key if !contains(["400", "403", "404", "405", "414", "416", "500", "501", "502", "503", "504"], key) || !try(value.page == null ? value.status == null : startswith(value.page, "/"), false)]) == 0
    error_message = "error_pages keys must be 400, 403, 404, 405, 414, 416 or 500 to 504, page must start with a slash, and status needs a page. Invalid keys: ${join(", ", [for key, value in var.error_pages : key if !contains(["400", "403", "404", "405", "414", "416", "500", "501", "502", "503", "504"], key) || !try(value.page == null ? value.status == null : startswith(value.page, "/"), false)])}."
  }

  validation {
    condition     = !var.single_page_app || length(setintersection(keys(var.error_pages), ["403", "404"])) == 0
    error_message = "single_page_app already sets 403 and 404. Leave them out of error_pages."
  }
}

variable "countries" {
  description = "Who gets in by country, with codes such as DE: only or except, not both."
  type = object({
    only   = optional(set(string), [])
    except = optional(set(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.countries.only) == 0 || length(var.countries.except) == 0
    error_message = "countries takes only or except, not both."
  }

  validation {
    condition     = alltrue([for code in setunion(var.countries.only, var.countries.except) : can(regex("^[A-Z]{2}$", code))])
    error_message = "countries must be codes of two capital letters, such as DE."
  }
}

variable "web_acl_arn" {
  description = "ARN of a web ACL of network/waf with scope cloudfront."
  type        = string
  default     = null

  validation {
    condition     = var.web_acl_arn == null ? true : can(regex("^arn:aws[a-z-]*:wafv2:us-east-1:[0-9]{12}:global/webacl/.+$", var.web_acl_arn))
    error_message = "web_acl_arn must be a web ACL with scope cloudfront."
  }
}

variable "client_certificates" {
  description = "Only visitors with a certificate of your own get in (mutual TLS): bucket and key of the PEM file with your CA, its region, and version, or trust_store = { id } of one that exists. mode is required (default) or optional. Needs http_version http2 or http1.1."
  type = object({
    bucket        = optional(string, null)
    key           = optional(string, null)
    region        = optional(string, "us-east-1")
    version       = optional(string, null)
    trust_store   = optional(object({ id = string }), null)
    mode          = optional(string, "required")
    show_ca_names = optional(bool, false)
    allow_expired = optional(bool, false)
  })
  default = null

  validation {
    condition     = try(var.client_certificates == null ? true : (var.client_certificates.trust_store != null) != (var.client_certificates.bucket != null && var.client_certificates.key != null) && contains(["required", "optional"], var.client_certificates.mode), false)
    error_message = "client_certificates needs bucket and key, or trust_store, and mode required or optional."
  }

  validation {
    condition     = var.client_certificates == null || contains(["http1.1", "http2"], var.http_version)
    error_message = "client_certificates needs http_version http2 or http1.1, because AWS has no mutual TLS with HTTP/3. Got \"${var.http_version}\"."
  }

  validation {
    condition     = var.client_certificates == null || !contains(concat([var.default_behavior.http], var.behaviors[*].http), "allow")
    error_message = "client_certificates needs http redirect or refuse in default_behavior and in all behaviors. Without HTTPS there is no certificate."
  }
}

variable "connection_function" {
  description = "JavaScript that checks a client certificate at the start of a connection: code, comment and key_value_store. Needs client_certificates."
  type = object({
    code            = string
    comment         = optional(string, null)
    key_value_store = optional(string, null)
  })
  default = null

  validation {
    condition     = var.connection_function == null || var.client_certificates != null
    error_message = "connection_function needs client_certificates."
  }

  validation {
    condition     = try(var.connection_function.key_value_store == null ? true : contains(keys(var.key_value_stores), var.connection_function.key_value_store), true)
    error_message = "connection_function.key_value_store must be a label of key_value_stores."
  }
}

variable "cache_tag_header" {
  description = "Header of your origin that has tags for its files, so that you can remove copies by tag."
  type        = string
  default     = null
}

variable "static_ips" {
  description = "Fixed IP addresses for the site. PAID by the hour for each address. AWS must approve them first, see the README. ip_count is 21, or 3 for a domain without www. Or existing = { id } of a list that exists. Needs edge_locations = \"all\", which is not the default. AWS refuses a list with only IPv4 addresses for a site with IPv6: set ipv6 = false."
  type = object({
    ip_count = optional(number, 21)
    existing = optional(object({ id = string }), null)
  })
  default = null

  validation {
    condition     = try(var.static_ips == null ? true : contains([3, 21], var.static_ips.ip_count) && var.edge_locations == "all", false)
    error_message = "static_ips needs edge_locations = \"all\": set it. static_ips.ip_count must be 21 or 3."
  }
}

variable "staging" {
  description = "This is the test copy of another site, for its rollout. It has no domain_names, and needs http_version http2 or http1.1."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.staging || length(var.domain_names) == 0 && var.rollout == null
    error_message = "A staging site has no domain_names and no rollout."
  }

  validation {
    condition     = !var.staging || contains(["http1.1", "http2"], var.http_version)
    error_message = "A staging site needs http_version http2 or http1.1, because a rollout does not work with HTTP/3. Got \"${var.http_version}\"."
  }
}

variable "rollout" {
  description = "Try a change on a few visitors first: staging_domain_name is the output domain_name of a call with staging = true. percent (5) from 1 to 15 of the visitors see it, or only requests with header and value. sticky_seconds keeps a visitor on one side. Needs http_version http2 or http1.1. Set it after the first apply, see the README."
  type = object({
    staging_domain_name = string
    percent             = optional(number, 5)
    header              = optional(string, null)
    value               = optional(string, null)
    sticky_seconds      = optional(number, null)
    enabled             = optional(bool, true)
  })
  default = null

  validation {
    condition     = try(var.rollout == null ? true : var.rollout.percent >= 1 && var.rollout.percent <= 15 && (var.rollout.header == null) == (var.rollout.value == null) && (var.rollout.header == null ? true : startswith(var.rollout.header, "aws-cf-cd-")), false)
    error_message = "rollout.percent must be from 1 to 15. header must start with aws-cf-cd- and needs value."
  }

  validation {
    condition     = try(var.rollout.sticky_seconds == null ? true : var.rollout.sticky_seconds >= 300 && var.rollout.sticky_seconds <= 3600 && var.rollout.header == null, true)
    error_message = "rollout.sticky_seconds must be from 300 to 3600, and does not work with header."
  }

  validation {
    condition     = var.rollout == null || contains(["http1.1", "http2"], var.http_version)
    error_message = "rollout needs http_version http2 or http1.1, here and in the staging site, because it does not work with HTTP/3. Got \"${var.http_version}\"."
  }

  validation {
    condition     = var.rollout == null || alltrue([for origin in values(var.origins) : origin.complete_seconds == null])
    error_message = "rollout does not work with complete_seconds of origins. Leave it out while the rollout runs."
  }
}

variable "tenant_parameters" {
  description = "For multi_tenant: values that differ for each tenant, by a name. Use {{name}} in domain_name or path of origins. required = true (default), or a default."
  type = map(object({
    required    = optional(bool, true)
    default     = optional(string, null)
    description = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = var.type == "multi_tenant" || length(var.tenant_parameters) == 0
    error_message = "tenant_parameters need type multi_tenant."
  }
}

variable "connection_groups" {
  description = "For multi_tenant: own entrances for some tenants, by a label, with ipv6 and static_ips_id. AWS makes one for all others."
  type = map(object({
    ipv6          = optional(bool, true)
    static_ips_id = optional(string, null)
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.connection_groups : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key))]) == 0
    error_message = "connection_groups labels must have only lowercase letters, digits, _ and -. Invalid keys: ${join(", ", [for key, value in var.connection_groups : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key))])}."
  }

  validation {
    condition     = var.type == "multi_tenant" || length(var.connection_groups) == 0
    error_message = "connection_groups need type multi_tenant."
  }
}

variable "tenants" {
  description = "For multi_tenant: the customers, by a label. PAID by the month above 10. domains, and certificate_arn, or managed_certificate = true, for which AWS makes the certificate when DNS already points to CloudFront. parameters fills tenant_parameters. connection_group, web_acl_arn, without_waf and only_countries are optional."
  type = map(object({
    domains             = set(string)
    certificate_arn     = optional(string, null)
    managed_certificate = optional(bool, false)
    parameters          = optional(map(string), {})
    connection_group    = optional(string, null)
    web_acl_arn         = optional(string, null)
    without_waf         = optional(bool, false)
    only_countries      = optional(set(string), [])
    enabled             = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.tenants : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || length(value.domains) == 0 || value.managed_certificate && value.certificate_arn != null || !try(value.certificate_arn == null ? true : can(regex("^arn:aws[a-z-]*:acm:us-east-1:[0-9]{12}:certificate/.+$", value.certificate_arn)), false)]) == 0
    error_message = "tenants need domains, and certificate_arn in us-east-1 or managed_certificate, not both. Invalid keys: ${join(", ", [for key, value in var.tenants : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || length(value.domains) == 0 || value.managed_certificate && value.certificate_arn != null || !try(value.certificate_arn == null ? true : can(regex("^arn:aws[a-z-]*:acm:us-east-1:[0-9]{12}:certificate/.+$", value.certificate_arn)), false)])}."
  }

  validation {
    condition     = length([for key, value in var.tenants : key if length(setsubtract(keys(value.parameters), keys(var.tenant_parameters))) > 0 || length([for name, parameter in var.tenant_parameters : name if parameter.required && parameter.default == null && !contains(keys(value.parameters), name)]) > 0]) == 0
    error_message = "tenants[*].parameters must have every required name of tenant_parameters, and no other. Invalid keys: ${join(", ", [for key, value in var.tenants : key if length(setsubtract(keys(value.parameters), keys(var.tenant_parameters))) > 0 || length([for name, parameter in var.tenant_parameters : name if parameter.required && parameter.default == null && !contains(keys(value.parameters), name)]) > 0])}."
  }

  validation {
    condition     = length([for key, value in var.tenants : key if !try(value.connection_group == null ? true : contains(keys(var.connection_groups), value.connection_group), false) || value.without_waf && value.web_acl_arn != null]) == 0
    error_message = "tenants[*].connection_group must be a label of connection_groups, and web_acl_arn and without_waf do not go together. Invalid keys: ${join(", ", [for key, value in var.tenants : key if !try(value.connection_group == null ? true : contains(keys(var.connection_groups), value.connection_group), false) || value.without_waf && value.web_acl_arn != null])}."
  }

  validation {
    condition     = var.type == "multi_tenant" || length(var.tenants) == 0
    error_message = "tenants need type multi_tenant."
  }
}

variable "logs" {
  description = "A line for every request. Off by default, PAID by size. They go to CloudWatch (default), or to bucket = { arn, prefix } of storage/s3/standard with log_delivery cloudfront. format json (default), plain, w3c, or parquet for a bucket."
  type = object({
    create            = optional(bool, false)
    bucket            = optional(object({ arn = string, prefix = optional(string, null) }), null)
    format            = optional(string, "json")
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["json", "plain", "w3c", "parquet"], var.logs.format) && (var.logs.format != "parquet" || var.logs.bucket != null)
    error_message = "logs.format must be json, plain, w3c or parquet. parquet needs bucket."
  }

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days must be a number of days that CloudWatch Logs allows, such as 3, 30 or 365."
  }
}

variable "encryption" {
  description = "Encryption of the logs in CloudWatch: customer_key uses kms_key_arn, aws_key uses the key of AWS. Content is encrypted by CloudFront itself. The key must be in us-east-1."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key for the logs in CloudWatch. Needed with encryption customer_key. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = !(var.logs.create && var.logs.bucket == null) || (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "realtime_logs" {
  description = "A line within seconds, to a Kinesis stream, by a label: stream_arn, sample_percent (100), fields, and kms_key_arn of the stream. PAID by line. Use the label in realtime_logs of a behavior."
  type = map(object({
    stream_arn     = string
    sample_percent = optional(number, 100)
    fields         = optional(set(string), ["timestamp", "c-ip", "sc-status", "cs-method", "cs-host", "cs-uri-stem", "time-taken", "x-edge-result-type"])
    kms_key_arn    = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for key, value in var.realtime_logs : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || !can(regex("^arn:aws[a-z-]*:kinesis:[a-z0-9-]+:[0-9]{12}:stream/.+$", value.stream_arn)) || value.sample_percent < 1 || value.sample_percent > 100 || length(value.fields) == 0]) == 0
    error_message = "realtime_logs need the ARN of a Kinesis stream, sample_percent from 1 to 100, and fields. Invalid keys: ${join(", ", [for key, value in var.realtime_logs : key if !can(regex("^[a-z][a-z0-9_-]{0,39}$", key)) || !can(regex("^arn:aws[a-z-]*:kinesis:[a-z0-9-]+:[0-9]{12}:stream/.+$", value.stream_arn)) || value.sample_percent < 1 || value.sample_percent > 100 || length(value.fields) == 0])}."
  }
}

variable "extra_metrics" {
  description = "More metrics, such as the share of copies and the time of the origin. PAID for each distribution and month. Only for type standard."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.extra_metrics || var.type == "standard"
    error_message = "extra_metrics needs type standard."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits the role for realtime_logs. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy."
  }
}

variable "keep_on_destroy" {
  description = "Switch the site off in place of deleting it at a destroy. You then delete it by hand."
  type        = bool
  default     = false
  nullable    = false
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: server_errors (5 percent) and client_errors (25 percent), function_errors_<label> for each function (1 in 5 minutes), and slow_origin (3000 milliseconds, only with extra_metrics). They need a provider in us-east-1."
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
