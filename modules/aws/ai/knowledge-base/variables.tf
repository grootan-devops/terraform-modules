variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and single -. A change renames the knowledge base in place and makes a new role."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.application))
    error_message = "application must have only lowercase letters, digits and single -, not at the start or end. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change renames the knowledge base in place and makes a new role."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and single -. A change renames the knowledge base in place and makes a new role."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name))
    error_message = "name must have only lowercase letters, digits and single -, not at the start or end. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 100
    error_message = "The name <application>-<environment>-<name> must be at most 100 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the knowledge base, the role, the logs and the alarms. AWS has no tags for a data source. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries, because AWS allows 50 and the module adds 4. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags must not use keys that start with aws:. Got ${join(", ", keys(var.tags))}."
  }
}

variable "description" {
  description = "Text about the knowledge base, at most 200 characters."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) >= 1 && length(var.description) <= 200
    error_message = "description must be 1 to 200 characters. Got ${length(coalesce(var.description, "-"))}."
  }
}

variable "type" {
  description = "managed: AWS keeps the vectors, picks the model and takes sources such as SharePoint. vector: the vectors go into your own store. Only managed works as a target of an AgentCore gateway. A change makes a new, empty knowledge base."
  type        = string
  default     = "managed"
  nullable    = false

  validation {
    condition     = contains(["managed", "vector"], var.type)
    error_message = "type must be managed or vector. Got \"${var.type}\"."
  }
}

variable "encryption" {
  description = "customer_key uses kms_key_arn, aws_key uses a key that AWS owns. AWS always encrypts. With managed it is for all stored data, and a change makes a new, empty knowledge base. With vector it is for the data that a sync keeps for a short time, because your store has its own key."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. It also encrypts the logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the full ARN of a KMS key, not an ID or alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "Set kms_key_arn with encryption = \"customer_key\", and leave it out with \"aws_key\". Got encryption = \"${var.encryption}\" and kms_key_arn = \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "embedding" {
  description = "Model that turns text into vectors. Needed with vector, optional with managed: without it AWS uses its own model. model_arn: a foundation model or inference profile. dimensions: length of a vector, always 1024 with managed; with vector it must fit your index, and null uses the default of the model. binary: smaller vectors, only with the two OpenSearch stores. invoke_arns: every ARN that a call needs, only with an inference profile; ai/bedrock gives them as model_invoke_arns. A change of model, dimensions or binary makes a new, empty knowledge base."
  type = object({
    model_arn   = string
    dimensions  = optional(number, null)
    binary      = optional(bool, false)
    invoke_arns = optional(list(string), null)
  })
  default = null

  validation {
    condition     = var.type == "managed" || var.embedding != null
    error_message = "type = \"vector\" needs embedding with the ARN of a model, such as arn:aws:bedrock:eu-central-1::foundation-model/amazon.titan-embed-text-v2:0."
  }

  validation {
    condition     = var.embedding == null ? true : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:([0-9]{12})?:(foundation-model|inference-profile|application-inference-profile)/[A-Za-z0-9.:-]+$", var.embedding.model_arn))
    error_message = "embedding.model_arn must be the ARN of a foundation model or inference profile in Bedrock. Got \"${try(coalesce(var.embedding.model_arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.embedding == null ? true : (length(regexall(":foundation-model/", var.embedding.model_arn)) > 0) == (var.embedding.invoke_arns == null)
    error_message = "embedding.invoke_arns is needed with an inference profile and not allowed with a foundation model. Got model_arn = \"${try(coalesce(var.embedding.model_arn, "null"), "null")}\" and invoke_arns = ${jsonencode(try(var.embedding.invoke_arns, null))}."
  }

  validation {
    condition     = var.embedding == null ? true : var.embedding.invoke_arns == null ? true : length(var.embedding.invoke_arns) > 0 && alltrue([for arn in var.embedding.invoke_arns : can(regex("^arn:aws[a-z-]*:bedrock:([a-z0-9-]*|\\*):([0-9]{12})?:(foundation-model|inference-profile|application-inference-profile)/[A-Za-z0-9.:-]+$", arn))])
    error_message = "embedding.invoke_arns must be ARNs of foundation models and inference profiles. Got ${jsonencode(try(var.embedding.invoke_arns, null))}."
  }

  validation {
    condition     = try(var.embedding.dimensions, null) == null ? true : var.embedding.dimensions >= 1 && var.embedding.dimensions <= 4096 && floor(var.embedding.dimensions) == var.embedding.dimensions && (var.type == "vector" || var.embedding.dimensions == 1024)
    error_message = "embedding.dimensions must be 1024 with type = \"managed\", and a whole number from 1 to 4096 with \"vector\". Got ${jsonencode(try(var.embedding.dimensions, null))}."
  }

  validation {
    condition     = !try(var.embedding.binary, false) || (var.type == "vector" && try(var.embedding.dimensions, null) != null && (try(var.store.opensearch_serverless, null) != null || try(var.store.opensearch, null) != null))
    error_message = "embedding.binary works only with type = \"vector\", with dimensions, and with store.opensearch_serverless or store.opensearch."
  }
}

variable "store" {
  description = "Your vector store, only with type = \"vector\" and exactly one: s3_vectors, opensearch_serverless, opensearch, aurora, neptune_analytics, mongodb_atlas, pinecone or redis. The store and its index must exist. Use one index for each knowledge base. fields and columns are the names in your index or table. Secrets go in as ARNs, with secret_kms_key_arn when they have a key of yours. A change makes a new knowledge base, except for the keys and invoke_arns, which only change the role, and neptune_analytics.model_arn, which makes every data source again. The README has every field."
  type = object({
    s3_vectors = optional(object({
      index_arn   = string
      kms_key_arn = optional(string, null)
    }), null)
    opensearch_serverless = optional(object({
      collection_arn = string
      index_name     = string
      fields = optional(object({
        vector   = optional(string, "embedding")
        text     = optional(string, "AMAZON_BEDROCK_TEXT_CHUNK")
        metadata = optional(string, "AMAZON_BEDROCK_METADATA")
      }), {})
    }), null)
    opensearch = optional(object({
      domain_arn = string
      endpoint   = string
      index_name = string
      fields = optional(object({
        vector   = optional(string, "embedding")
        text     = optional(string, "AMAZON_BEDROCK_TEXT_CHUNK")
        metadata = optional(string, "AMAZON_BEDROCK_METADATA")
      }), {})
    }), null)
    aurora = optional(object({
      cluster_arn        = string
      database_name      = string
      table_name         = string
      secret_arn         = string
      secret_kms_key_arn = optional(string, null)
      columns = optional(object({
        id              = optional(string, "id")
        vector          = optional(string, "embedding")
        text            = optional(string, "chunks")
        metadata        = optional(string, "metadata")
        custom_metadata = optional(string, null)
      }), {})
    }), null)
    neptune_analytics = optional(object({
      graph_arn   = string
      model_arn   = string
      invoke_arns = optional(list(string), null)
      fields = optional(object({
        text     = optional(string, "text")
        metadata = optional(string, "metadata")
      }), {})
    }), null)
    mongodb_atlas = optional(object({
      endpoint              = string
      endpoint_service_name = optional(string, null)
      database_name         = string
      collection_name       = string
      index_name            = string
      text_index_name       = optional(string, null)
      secret_arn            = string
      secret_kms_key_arn    = optional(string, null)
      fields = optional(object({
        vector   = optional(string, "embedding")
        text     = optional(string, "AMAZON_BEDROCK_TEXT_CHUNK")
        metadata = optional(string, "AMAZON_BEDROCK_METADATA")
      }), {})
    }), null)
    pinecone = optional(object({
      endpoint           = string
      namespace          = optional(string, null)
      secret_arn         = string
      secret_kms_key_arn = optional(string, null)
      fields = optional(object({
        text     = optional(string, "AMAZON_BEDROCK_TEXT_CHUNK")
        metadata = optional(string, "AMAZON_BEDROCK_METADATA")
      }), {})
    }), null)
    redis = optional(object({
      endpoint           = string
      index_name         = string
      secret_arn         = string
      secret_kms_key_arn = optional(string, null)
      fields = optional(object({
        vector   = optional(string, "embedding")
        text     = optional(string, "AMAZON_BEDROCK_TEXT_CHUNK")
        metadata = optional(string, "AMAZON_BEDROCK_METADATA")
      }), {})
    }), null)
  })
  default = null

  validation {
    condition     = (var.type == "vector") == (var.store != null)
    error_message = "store is needed with type = \"vector\" and not allowed with \"managed\", where AWS keeps the vectors. Got type = \"${var.type}\"."
  }

  validation {
    condition     = var.store == null ? true : length([for store in values(var.store) : true if store != null]) == 1
    error_message = "store needs exactly one of s3_vectors, opensearch_serverless, opensearch, aurora, neptune_analytics, mongodb_atlas, pinecone and redis. Got ${var.store == null ? "none" : jsonencode([for name, store in var.store : name if store != null])}."
  }

  validation {
    condition     = try(var.store.s3_vectors, null) == null ? true : can(regex("^arn:aws[a-z-]*:s3vectors:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9-]{3,63}/index/[a-z0-9.-]{3,63}$", var.store.s3_vectors.index_arn))
    error_message = "store.s3_vectors.index_arn must be the ARN of an index in a vector bucket. Got \"${try(coalesce(var.store.s3_vectors.index_arn, "null"), "null")}\"."
  }

  validation {
    condition     = try(var.store.opensearch_serverless, null) == null ? true : can(regex("^arn:aws[a-z-]*:aoss:[a-z0-9-]+:[0-9]{12}:collection/[a-z0-9-]{3,32}$", var.store.opensearch_serverless.collection_arn))
    error_message = "store.opensearch_serverless.collection_arn must be the ARN of a collection. Got \"${try(coalesce(var.store.opensearch_serverless.collection_arn, "null"), "null")}\"."
  }

  validation {
    condition     = try(var.store.opensearch, null) == null ? true : can(regex("^arn:aws[a-z-]*:es:[a-z0-9-]+:[0-9]{12}:domain/[a-z][a-z0-9-]{2,27}$", var.store.opensearch.domain_arn))
    error_message = "store.opensearch.domain_arn must be the ARN of a domain. Got \"${try(coalesce(var.store.opensearch.domain_arn, "null"), "null")}\"."
  }

  validation {
    condition     = try(var.store.opensearch, null) == null ? true : can(regex("^(https://)?[a-z0-9][a-z0-9.-]+$", var.store.opensearch.endpoint))
    error_message = "store.opensearch.endpoint must be the host name of the domain, with or without https://. Got \"${try(coalesce(var.store.opensearch.endpoint, "null"), "null")}\"."
  }

  validation {
    condition     = try(var.store.aurora, null) == null ? true : can(regex("^arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:cluster:[a-zA-Z0-9-]{1,63}$", var.store.aurora.cluster_arn))
    error_message = "store.aurora.cluster_arn must be the ARN of an Aurora PostgreSQL cluster. Got \"${try(coalesce(var.store.aurora.cluster_arn, "null"), "null")}\"."
  }

  validation {
    condition     = try(var.store.aurora, null) == null ? true : can(regex("^[a-zA-Z0-9_-]{1,63}$", var.store.aurora.database_name)) && can(regex("^[a-zA-Z0-9_.-]{1,63}$", var.store.aurora.table_name))
    error_message = "store.aurora.database_name takes 1 to 63 letters, digits, _ and -, and table_name also a dot, such as knowledge.chunks. Got ${jsonencode(try([var.store.aurora.database_name, var.store.aurora.table_name], null))}."
  }

  validation {
    condition     = try(var.store.neptune_analytics, null) == null ? true : can(regex("^arn:aws[a-z-]*:neptune-graph:[a-z0-9-]+:[0-9]{12}:graph/g-[a-zA-Z0-9]{10}$", var.store.neptune_analytics.graph_arn))
    error_message = "store.neptune_analytics.graph_arn must be the ARN of a graph. Got \"${try(coalesce(var.store.neptune_analytics.graph_arn, "null"), "null")}\"."
  }

  validation {
    condition = try(var.store.neptune_analytics, null) == null ? true : (
      can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:([0-9]{12})?:(foundation-model|inference-profile|application-inference-profile)/[A-Za-z0-9.:-]+$", var.store.neptune_analytics.model_arn))
      && try((length(regexall(":foundation-model/", var.store.neptune_analytics.model_arn)) > 0) == (var.store.neptune_analytics.invoke_arns == null), false)
      && alltrue([for arn in coalesce(var.store.neptune_analytics.invoke_arns, []) : can(regex("^arn:aws[a-z-]*:bedrock:([a-z0-9-]*|\\*):([0-9]{12})?:(foundation-model|inference-profile|application-inference-profile)/[A-Za-z0-9.:-]+$", arn))])
      && try(length(var.store.neptune_analytics.invoke_arns) > 0, true)
    )
    error_message = "store.neptune_analytics.model_arn must be a foundation model or inference profile that builds the graph, with invoke_arns only for an inference profile. Got ${jsonencode(try({ model_arn = var.store.neptune_analytics.model_arn, invoke_arns = var.store.neptune_analytics.invoke_arns }, null))}."
  }

  validation {
    condition     = alltrue([for store in [try(var.store.mongodb_atlas, null), try(var.store.pinecone, null), try(var.store.redis, null)] : store == null ? true : try(length(store.endpoint) >= 1 && length(store.endpoint) <= 2048 && !strcontains(store.endpoint, "@"), false)])
    error_message = "store.mongodb_atlas, pinecone and redis need endpoint, 1 to 2048 characters and without a user or password in it: those belong in the secret."
  }

  validation {
    condition     = alltrue([for store in [try(var.store.aurora, null), try(var.store.mongodb_atlas, null), try(var.store.pinecone, null), try(var.store.redis, null)] : store == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[a-zA-Z0-9!/_+=.@-]{1,512}$", store.secret_arn))])
    error_message = "store.*.secret_arn must be the ARN of a secret in Secrets Manager, never the secret itself."
  }

  validation {
    condition = alltrue([
      for arn in [
        try(var.store.s3_vectors.kms_key_arn, null), try(var.store.aurora.secret_kms_key_arn, null), try(var.store.mongodb_atlas.secret_kms_key_arn, null),
        try(var.store.pinecone.secret_kms_key_arn, null), try(var.store.redis.secret_kms_key_arn, null),
      ] : arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))
    ])
    error_message = "store.s3_vectors.kms_key_arn and store.*.secret_kms_key_arn must be full ARNs of KMS keys."
  }

  validation {
    condition     = alltrue([for name in [try(var.store.opensearch_serverless.index_name, "x"), try(var.store.opensearch.index_name, "x"), try(var.store.mongodb_atlas.index_name, "x"), try(var.store.redis.index_name, "x")] : try(length(name) >= 1 && length(name) <= 2048, false)])
    error_message = "store.*.index_name must be 1 to 2048 characters."
  }
}

variable "image_storage" {
  description = "Bucket where the pictures from your documents go, only with type = \"vector\". Needed for parsing.images. kms_key_arn: the key of the bucket, if it has one of yours. Use another bucket than the one with the documents. Adding it, removing it or another bucket makes a new knowledge base."
  type = object({
    bucket_arn  = string
    kms_key_arn = optional(string, null)
  })
  default = null

  validation {
    condition     = var.image_storage == null || var.type == "vector"
    error_message = "image_storage works only with type = \"vector\". With managed AWS keeps the pictures itself."
  }

  validation {
    condition     = var.image_storage == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.image_storage.bucket_arn))
    error_message = "image_storage.bucket_arn must be the ARN of a bucket, without a path. Got \"${try(coalesce(var.image_storage.bucket_arn, "null"), "null")}\"."
  }

  validation {
    condition     = try(var.image_storage.kms_key_arn, null) == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.image_storage.kms_key_arn))
    error_message = "image_storage.kms_key_arn must be the full ARN of a KMS key. Got \"${try(coalesce(var.image_storage.kms_key_arn, "null"), "null")}\"."
  }
}

variable "data_sources" {
  description = "Where the documents come from, by a label of yours. Each has exactly one of s3 (a bucket), connector (SharePoint, Confluence, a website and others, only with managed) and custom (your app sends the documents). A sync must run before anybody finds something: the apply does not start one. A new label, another kind of source, access_lists and, with chunking, parsing or transformation, every change of them make a new data source that must sync again. The README has every field."
  type = map(object({
    description = optional(string, null)
    s3 = optional(object({
      bucket_arn       = string
      account_id       = optional(string, null)
      kms_key_arn      = optional(string, null)
      prefixes         = optional(set(string), [])
      exclude_prefixes = optional(set(string), [])
      include_patterns = optional(set(string), [])
      exclude_patterns = optional(set(string), [])
      max_file_size_mb = optional(number, null)
      metadata_prefix  = optional(string, null)
      access_list_key  = optional(string, null)
    }), null)
    connector = optional(object({
      type               = string
      settings           = string
      secret_arn         = optional(string, null)
      secret_kms_key_arn = optional(string, null)
      renew_secret       = optional(bool, false)
      certificate = optional(object({
        bucket_arn  = string
        key         = string
        kms_key_arn = optional(string, null)
      }), null)
    }), null)
    custom       = optional(object({}), null)
    access_lists = optional(bool, false)
    media        = optional(set(string), [])
    sync = optional(object({
      every = string
      day   = optional(string, null)
    }), null)
    max_delete_percent = optional(number, null)
    chunking = optional(object({
      none = optional(object({}), null)
      fixed = optional(object({
        max_tokens         = optional(number, 300)
        overlap_percentage = optional(number, 20)
      }), null)
      hierarchical = optional(object({
        parent_tokens  = number
        child_tokens   = number
        overlap_tokens = number
      }), null)
      semantic = optional(object({
        max_tokens            = number
        buffer_size           = number
        breakpoint_percentile = number
      }), null)
    }), null)
    parsing = optional(object({
      model_arn   = string
      invoke_arns = optional(list(string), null)
      prompt      = optional(string, null)
      images      = optional(bool, false)
    }), null)
    transformation = optional(object({
      function_arn = string
      bucket_arn   = string
      prefix       = optional(string, null)
      kms_key_arn  = optional(string, null)
    }), null)
    keep_vectors = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, source in var.data_sources : source != null && can(regex("^[0-9a-zA-Z]+([_-][0-9a-zA-Z]+)*$", label)) && length(label) <= 100])
    error_message = "data_sources labels are the names in AWS: 1 to 100 letters, digits and single _ or -, not at the start or end. Entries must not be null. Got ${join(", ", keys(var.data_sources))}."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(length([for kind in [source.s3, source.connector, source.custom] : true if kind != null]) == 1, false)])
    error_message = "data_sources need exactly one of s3, connector and custom. Wrong: ${join(", ", [for label, source in var.data_sources : label if !try(length([for kind in [source.s3, source.connector, source.custom] : true if kind != null]) == 1, false)])}."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.description, null) == null ? true : length(source.description) >= 1 && length(source.description) <= 200])
    error_message = "data_sources[*].description must be 1 to 200 characters."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.s3, null) == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", source.s3.bucket_arn))])
    error_message = "data_sources[*].s3.bucket_arn must be the ARN of a bucket, without a path. Got ${jsonencode({ for label, source in var.data_sources : label => source.s3.bucket_arn if try(source.s3, null) != null })}."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.s3.account_id, null) == null ? true : can(regex("^[0-9]{12}$", source.s3.account_id))])
    error_message = "data_sources[*].s3.account_id must have 12 digits. Got ${jsonencode({ for label, source in var.data_sources : label => source.s3.account_id if try(source.s3, null) != null })}."
  }

  validation {
    condition = alltrue(flatten([
      for source in values(var.data_sources) : [
        for text in try(concat(tolist(source.s3.prefixes), tolist(source.s3.exclude_prefixes), compact([source.s3.metadata_prefix, source.s3.access_list_key])), []) : length(text) >= 1 && length(text) <= 300 && !startswith(text, "/") && !startswith(text, "s3://")
      ]
    ]))
    error_message = "data_sources[*].s3: prefixes, exclude_prefixes, metadata_prefix and access_list_key are paths inside the bucket, 1 to 300 characters, without s3:// and without / at the start."
  }

  validation {
    condition = var.type == "managed" || alltrue([
      for source in values(var.data_sources) : try(source.s3, null) == null ? true : (
        length(source.s3.prefixes) <= 1 && length(source.s3.exclude_prefixes) + length(source.s3.include_patterns) + length(source.s3.exclude_patterns) == 0
        && source.s3.max_file_size_mb == null && source.s3.metadata_prefix == null && source.s3.access_list_key == null
      )
    ])
    error_message = "With type = \"vector\", data_sources[*].s3 takes at most one entry in prefixes, and no exclude_prefixes, include_patterns, exclude_patterns, max_file_size_mb, metadata_prefix or access_list_key. Make one data source for each prefix, or use type = \"managed\"."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.s3.max_file_size_mb, null) == null ? true : source.s3.max_file_size_mb >= 1 && floor(source.s3.max_file_size_mb) == source.s3.max_file_size_mb])
    error_message = "data_sources[*].s3.max_file_size_mb must be a whole number of 1 or more. Got ${jsonencode({ for label, source in var.data_sources : label => source.s3.max_file_size_mb if try(source.s3, null) != null })}."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.s3.access_list_key, null) == null || try(source.access_lists, false)])
    error_message = "data_sources[*].s3.access_list_key needs access_lists = true."
  }

  validation {
    condition     = var.type == "managed" || alltrue([for source in values(var.data_sources) : try(source.connector, null) == null])
    error_message = "data_sources[*].connector works only with type = \"managed\": AWS takes no new Confluence, SharePoint, Salesforce or web sources for vector knowledge bases since September 30, 2026."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.connector, null) == null ? true : contains(["BOX", "CONFLUENCE", "CONFLUENCEONPREM", "DROPBOX", "GOOGLEDRIVE", "ONEDRIVE", "SALESFORCE", "SERVICENOW", "SHAREPOINT", "WEB", "ZENDESK"], source.connector.type)])
    error_message = "data_sources[*].connector.type must be BOX, CONFLUENCE, CONFLUENCEONPREM, DROPBOX, GOOGLEDRIVE, ONEDRIVE, SALESFORCE, SERVICENOW, SHAREPOINT, WEB or ZENDESK. Got ${jsonencode({ for label, source in var.data_sources : label => source.connector.type if try(source.connector, null) != null })}."
  }

  validation {
    condition = alltrue([
      for source in values(var.data_sources) : try(source.connector, null) == null ? true : (
        can(keys(jsondecode(source.connector.settings).connectionConfiguration))
        && try(length(setintersection(keys(jsondecode(source.connector.settings)), ["aclEnabled", "connectorType", "type", "version"])), 1) == 0
        && try(length(setintersection(keys(jsondecode(source.connector.settings).connectionConfiguration), ["certificateS3Path", "secretArn"])), 1) == 0
      )
    ])
    error_message = "data_sources[*].connector.settings must be JSON (use jsonencode) with connectionConfiguration, as on the AWS page of the connector. Leave out type, version, connectorType, aclEnabled, connectionConfiguration.secretArn and certificateS3Path: the module writes them from type, access_lists, secret_arn and certificate."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : !can(regex("(?i)\"(password|clientsecret|apikey|apitoken|accesstoken|refreshtoken|privatekey)\"", source.connector.settings))])
    error_message = "data_sources[*].connector.settings must not hold a password, token or key, because it is saved in the state. Put it into a secret and give secret_arn."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.connector, null) == null ? true : source.connector.secret_arn == null ? source.connector.type == "WEB" : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[a-zA-Z0-9!/_+=.@-]{1,512}$", source.connector.secret_arn))])
    error_message = "data_sources[*].connector.secret_arn must be the ARN of a secret in Secrets Manager. Only type WEB works without one. Wrong: ${join(", ", [for label, source in var.data_sources : label if !(try(source.connector, null) == null ? true : source.connector.secret_arn == null ? source.connector.type == "WEB" : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[a-zA-Z0-9!/_+=.@-]{1,512}$", source.connector.secret_arn)))])}."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.connector, null) == null ? true : source.connector.secret_arn != null || (source.connector.secret_kms_key_arn == null && !source.connector.renew_secret)])
    error_message = "data_sources[*].connector.secret_kms_key_arn and renew_secret need secret_arn."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.connector.certificate, null) == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", source.connector.certificate.bucket_arn)) && try(length(source.connector.certificate.key) > 0 && !startswith(source.connector.certificate.key, "/"), false)])
    error_message = "data_sources[*].connector.certificate needs the ARN of a bucket and the key of the file, without / at the start."
  }

  validation {
    condition = alltrue(flatten([
      for source in values(var.data_sources) : [
        for arn in [try(source.s3.kms_key_arn, null), try(source.connector.secret_kms_key_arn, null), try(source.connector.certificate.kms_key_arn, null), try(source.transformation.kms_key_arn, null)] :
        arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))
      ]
    ]))
    error_message = "data_sources: kms_key_arn and secret_kms_key_arn must be full ARNs of KMS keys."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : !try(source.access_lists, false) || (var.type == "managed" && try(source.connector.type, "") != "WEB")])
    error_message = "data_sources[*].access_lists works only with type = \"managed\", and not with the connector WEB."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(length(source.media), 0) == 0 || (var.type == "managed" && try(length(setsubtract(source.media, ["audio", "images", "video"])) == 0, false))])
    error_message = "data_sources[*].media takes audio, images and video, only with type = \"managed\". With vector use parsing.images. Got ${jsonencode({ for label, source in var.data_sources : label => try(source.media, []) })}."
  }

  validation {
    condition = alltrue([
      for source in values(var.data_sources) : try(source.sync, null) == null ? true : var.type == "managed" && source.custom == null && try(
        source.sync.every == "day" && source.sync.day == null
        || source.sync.every == "week" && contains(["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"], source.sync.day)
        || source.sync.every == "month" && can(regex("^([1-9]|1[0-9]|2[0-8]|last)$", source.sync.day))
      , false)
    ])
    error_message = "data_sources[*].sync takes every = \"day\", or \"week\" with day = \"monday\" to \"sunday\", or \"month\" with day = \"1\" to \"28\" or \"last\". It works only with type = \"managed\" and not with custom. For vector use a schedule of integration/eventbridge/scheduler. Got ${jsonencode({ for label, source in var.data_sources : label => try(source.sync, null) })}."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.max_delete_percent, null) == null ? true : var.type == "managed" && source.custom == null && source.max_delete_percent >= 0 && source.max_delete_percent <= 100 && floor(source.max_delete_percent) == source.max_delete_percent])
    error_message = "data_sources[*].max_delete_percent must be a whole number from 0 to 100, only with type = \"managed\" and not with custom. Got ${jsonencode({ for label, source in var.data_sources : label => try(source.max_delete_percent, null) })}."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.chunking, null) == null ? true : length([for way in values(source.chunking) : true if way != null]) == 1])
    error_message = "data_sources[*].chunking needs exactly one of none, fixed, hierarchical and semantic. Leave chunking out for the default of AWS."
  }

  validation {
    condition     = var.type == "vector" || alltrue([for source in values(var.data_sources) : try(source.chunking.hierarchical, null) == null && try(source.chunking.semantic, null) == null && try(source.parsing, null) == null && try(source.transformation, null) == null && !try(source.keep_vectors, false)])
    error_message = "data_sources[*]: chunking.hierarchical, chunking.semantic, parsing, transformation and keep_vectors work only with type = \"vector\". With managed AWS parses the documents and keeps the vectors itself."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.chunking.fixed, null) == null ? true : source.chunking.fixed.max_tokens >= 1 && source.chunking.fixed.max_tokens <= 8192 && floor(source.chunking.fixed.max_tokens) == source.chunking.fixed.max_tokens && source.chunking.fixed.overlap_percentage >= 1 && source.chunking.fixed.overlap_percentage <= 99 && floor(source.chunking.fixed.overlap_percentage) == source.chunking.fixed.overlap_percentage])
    error_message = "data_sources[*].chunking.fixed takes max_tokens from 1 to 8192 and overlap_percentage from 1 to 99, as whole numbers."
  }

  validation {
    condition = alltrue([
      for source in values(var.data_sources) : try(source.chunking.hierarchical, null) == null ? true : try(
        alltrue([for tokens in [source.chunking.hierarchical.parent_tokens, source.chunking.hierarchical.child_tokens, source.chunking.hierarchical.overlap_tokens] : tokens >= 1 && tokens <= 8192 && floor(tokens) == tokens])
        && source.chunking.hierarchical.child_tokens < source.chunking.hierarchical.parent_tokens
        && source.chunking.hierarchical.overlap_tokens < source.chunking.hierarchical.child_tokens
      , false)
    ])
    error_message = "data_sources[*].chunking.hierarchical takes whole numbers from 1 to 8192, with overlap_tokens below child_tokens and child_tokens below parent_tokens."
  }

  validation {
    condition = alltrue([
      for source in values(var.data_sources) : try(source.chunking.semantic, null) == null ? true : try(
        source.chunking.semantic.max_tokens >= 1 && source.chunking.semantic.max_tokens <= 8192 && floor(source.chunking.semantic.max_tokens) == source.chunking.semantic.max_tokens
        && contains([0, 1], source.chunking.semantic.buffer_size)
        && source.chunking.semantic.breakpoint_percentile >= 50 && source.chunking.semantic.breakpoint_percentile <= 99 && floor(source.chunking.semantic.breakpoint_percentile) == source.chunking.semantic.breakpoint_percentile
      , false)
    ])
    error_message = "data_sources[*].chunking.semantic takes max_tokens from 1 to 8192, buffer_size 0 or 1, and breakpoint_percentile from 50 to 99, as whole numbers."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.parsing, null) == null ? true : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:([0-9]{12})?:(foundation-model|inference-profile|application-inference-profile)/[A-Za-z0-9.:-]+$", source.parsing.model_arn))])
    error_message = "data_sources[*].parsing.model_arn must be the ARN of a foundation model or inference profile. Got ${jsonencode({ for label, source in var.data_sources : label => source.parsing.model_arn if try(source.parsing, null) != null })}."
  }

  validation {
    condition = alltrue([
      for source in values(var.data_sources) : try(source.parsing, null) == null ? true : (
        try((length(regexall(":foundation-model/", source.parsing.model_arn)) > 0) == (source.parsing.invoke_arns == null), false)
        && try(length(source.parsing.invoke_arns) > 0, true)
        && alltrue([for arn in coalesce(source.parsing.invoke_arns, []) : can(regex("^arn:aws[a-z-]*:bedrock:([a-z0-9-]*|\\*):([0-9]{12})?:(foundation-model|inference-profile|application-inference-profile)/[A-Za-z0-9.:-]+$", arn))])
      )
    ])
    error_message = "data_sources[*].parsing.invoke_arns must be ARNs of foundation models and inference profiles. It is needed with an inference profile and not allowed with a foundation model."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : try(source.parsing.prompt, null) == null ? true : length(source.parsing.prompt) >= 1 && length(source.parsing.prompt) <= 10000])
    error_message = "data_sources[*].parsing.prompt must be 1 to 10,000 characters."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : !try(source.parsing.images, false) || var.image_storage != null])
    error_message = "data_sources[*].parsing.images needs image_storage, the bucket for the pictures."
  }

  validation {
    condition = alltrue([
      for source in values(var.data_sources) : try(source.transformation, null) == null ? true : (
        can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[a-zA-Z0-9-_]+(:(\\$LATEST|[a-zA-Z0-9-_]+))?$", source.transformation.function_arn))
        && can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", source.transformation.bucket_arn))
        && (source.transformation.prefix == null ? true : can(regex("^[^/].{0,59}$", source.transformation.prefix)))
      )
    ])
    error_message = "data_sources[*].transformation needs function_arn, the ARN of a Lambda function, and bucket_arn, the ARN of a bucket. prefix is at most 60 characters, without / at the start."
  }

  validation {
    condition     = try(var.store.neptune_analytics, null) == null || alltrue([for source in values(var.data_sources) : try(source.s3, null) != null])
    error_message = "store.neptune_analytics works only with data_sources of the kind s3."
  }
}

variable "role" {
  description = "Your own role for the knowledge base, as { arn }. It must trust bedrock.amazonaws.com and allow the store, the models, the sources and the keys. With managed it also needs cloudwatch:PutMetricData, or the search alarms stay quiet without an error. By default the module makes one with exactly these rights. It can change in place."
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
  description = "More policies for the role of the module, as ARNs."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies. Got ${jsonencode(var.managed_policy_arns)}."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits what the role of the module can do."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "shared_with" {
  description = "Roles in other accounts that may search the knowledge base, by a label of yours (letters and digits). Only with type = \"managed\". role_arn: one exact role. read_documents: it may also read whole documents and check who may see one. The other account must allow its role the same actions."
  type = map(object({
    role_arn       = string
    read_documents = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = var.type == "managed" || length(var.shared_with) == 0
    error_message = "shared_with works only with type = \"managed\": AWS has no resource policy for vector knowledge bases. Make a role in this account that the other account may assume, with retrieve_policy_json."
  }

  validation {
    condition     = alltrue([for label, share in var.shared_with : share != null && can(regex("^[A-Za-z0-9]{1,64}$", label))])
    error_message = "shared_with labels are 1 to 64 letters and digits, and entries must not be null. Got ${join(", ", keys(var.shared_with))}."
  }

  validation {
    condition     = alltrue([for share in values(var.shared_with) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", share.role_arn))])
    error_message = "shared_with[*].role_arn must be the ARN of one role, without *. Got ${jsonencode({ for label, share in var.shared_with : label => try(share.role_arn, null) })}."
  }
}

variable "logs" {
  description = "Log of each sync and each document, off by default. It names documents and says why one failed. create turns it on, retention_in_days is 3 by default and 0 never ends."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days must be 0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.logs.retention_in_days}."
  }
}

variable "tracing" {
  description = "Sends a trace of each search (Retrieve) to X-Ray, off by default. Only with type = \"managed\". Turn on transaction_search once per account and Region with account-settings/cloudwatch."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.tracing || var.type == "managed"
    error_message = "tracing works only with type = \"managed\": AWS documents no traces for vector knowledge bases."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Keys with managed: client_errors, data_size, requests, server_errors, throttles. With logs also failed_documents, the only one for vector. client_errors and requests exist only with an entry in thresholds, because only you know what is normal. disabled skips single keys, thresholds changes them."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), var.type == "managed" ? ["client_errors", "data_size", "failed_documents", "requests", "server_errors", "throttles"] : ["failed_documents"])) == 0
    error_message = "alarms.disabled and thresholds take client_errors, data_size, failed_documents, requests, server_errors and throttles with type = \"managed\", and only failed_documents with \"vector\". Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold >= 0, false)])
    error_message = "alarms.thresholds must be 0 or more. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition     = var.logs.create || !contains(keys(var.alarms.thresholds), "failed_documents")
    error_message = "alarms.thresholds.failed_documents needs logs.create = true, because the alarm counts the errors in the log."
  }

  validation {
    condition     = !var.alarms.create || var.type == "managed" || var.logs.create
    error_message = "alarms with type = \"vector\" need logs.create = true: AWS documents no metrics for vector knowledge bases, and the only alarm counts the errors in the log."
  }
}
