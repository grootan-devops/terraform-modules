variable "application" {
  description = "First part of the share and permission names <application>-<environment>-<name>-<key>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ . -. Got \"${var.application}\"."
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
  description = "Last part of the share and permission names <application>-<environment>-<name>-<key>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 191
    error_message = "The rendered name <application>-<environment>-<name> must be at most 191 characters, which leaves room for the key in the Name tag. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "enable_organization_sharing" {
  description = "Lets the accounts of the organization share without invitations, and share with OUs. Set it once, in a call for the management account."
  type        = bool
  default     = false
  nullable    = false
}

variable "shares" {
  description = "What to share, and with whom. Per label: resource_arns; share_with, account IDs, the ARN of the organization, of OUs, roles or users, or service names. permissions limits what the others may do. region is needed only for another Region than that of the provider. The share holds exactly these resources and principals: anything added by hand is removed."
  type = map(object({
    resource_arns              = set(string)
    share_with                 = set(string)
    permissions                = optional(set(string), [])
    allow_outside_organization = optional(bool, false)
    keep_access_after_leaving  = optional(bool, false)
    service_source_accounts    = optional(set(string), [])
    region                     = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.shares) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "shares keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.shares) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for share in values(var.shares) : share != null])
    error_message = "shares entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, share in var.shares : key if share == null])}."
  }

  validation {
    condition     = alltrue([for key, share in var.shares : share == null || try(length(share.resource_arns) > 0 && length(share.share_with) > 0, false)])
    error_message = "shares[*] need at least one entry in resource_arns and in share_with. Invalid keys: ${join(", ", [for key, share in var.shares : key if !(share == null || try(length(share.resource_arns) > 0 && length(share.share_with) > 0, false))])}."
  }

  validation {
    condition     = alltrue([for key, share in var.shares : share == null || try(alltrue([for arn in share.resource_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", arn))]), false)])
    error_message = "shares[*].resource_arns must be ARNs. Invalid keys: ${join(", ", [for key, share in var.shares : key if !(share == null || try(alltrue([for arn in share.resource_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, share in var.shares : share == null || try(!anytrue([for arn in share.resource_arns : can(regex("^arn:aws[a-z-]*:(sqs|sns|lambda|ecr|secretsmanager|dynamodb|logs|s3::|iam)", arn))]), false)])
    error_message = "shares[*].resource_arns has a resource that RAM cannot share: S3 buckets, SQS, SNS, Lambda, ECR, Secrets Manager, DynamoDB, CloudWatch Logs and IAM use their own policy instead. Invalid keys: ${join(", ", [for key, share in var.shares : key if !(share == null || try(!anytrue([for arn in share.resource_arns : can(regex("^arn:aws[a-z-]*:(sqs|sns|lambda|ecr|secretsmanager|dynamodb|logs|s3::|iam)", arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, share in var.shares : share == null || try(alltrue([for principal in share.share_with : (can(regex("^[0-9]{12}$", principal)) || can(regex("^arn:aws[a-z-]*:organizations::[0-9]{12}:(organization/o-[a-z0-9]{10,32}|ou/o-[a-z0-9]{10,32}/ou-[a-z0-9]{4,32}-[a-z0-9]{8,32})$", principal)) || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", principal)) || can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", principal)))]), false)])
    error_message = "shares[*].share_with must be a 12-digit account ID, or the ARN of the organization, an OU, a role or a user, or a service such as pca-connector-ad.amazonaws.com. Invalid keys: ${join(", ", [for key, share in var.shares : key if !(share == null || try(alltrue([for principal in share.share_with : (can(regex("^[0-9]{12}$", principal)) || can(regex("^arn:aws[a-z-]*:organizations::[0-9]{12}:(organization/o-[a-z0-9]{10,32}|ou/o-[a-z0-9]{10,32}/ou-[a-z0-9]{4,32}-[a-z0-9]{8,32})$", principal)) || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", principal)) || can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", principal)))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, share in var.shares : share == null || try(length(distinct([for principal in share.share_with : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", principal))])) == 1, false)])
    error_message = "shares[*].share_with cannot mix services with accounts, OUs, roles or users. Use two shares. Invalid keys: ${join(", ", [for key, share in var.shares : key if !(share == null || try(length(distinct([for principal in share.share_with : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", principal))])) == 1, false))])}."
  }

  validation {
    condition     = alltrue([for key, share in var.shares : share == null || try(length(share.service_source_accounts) == 0 || alltrue([for principal in share.share_with : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", principal))]), false)])
    error_message = "shares[*].service_source_accounts works only when share_with has services. Invalid keys: ${join(", ", [for key, share in var.shares : key if !(share == null || try(length(share.service_source_accounts) == 0 || alltrue([for principal in share.share_with : can(regex("^[a-z0-9.-]+\\.amazonaws\\.com(\\.cn)?$", principal))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, share in var.shares : share == null || try(alltrue([for id in share.service_source_accounts : can(regex("^[0-9]{12}$", id))]), false)])
    error_message = "shares[*].service_source_accounts must be 12-digit account IDs. Invalid keys: ${join(", ", [for key, share in var.shares : key if !(share == null || try(alltrue([for id in share.service_source_accounts : can(regex("^[0-9]{12}$", id))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, share in var.shares : share == null || try(!share.allow_outside_organization || !anytrue([for arn in share.resource_arns : can(regex("^arn:aws[a-z-]*:(ec2:[^:]*:[0-9]*:(subnet|security-group|local-gateway-route-table|coip-pool)/|resource-explorer-2:[^:]*:[0-9]*:view/|bedrock:[^:]*:[0-9]*:custom-model/|sagemaker:[^:]*:[0-9]*:training-plan/|outposts:[^:]*:[0-9]*:outpost/|odb:|s3-outposts:|servicecatalog:)", arn))]), false)])
    error_message = "shares[*].allow_outside_organization must be false for subnets, security groups, Resource Explorer views, Bedrock custom models, SageMaker training plans, Oracle Database@AWS, AppRegistry and Outposts: AWS shares them only inside the organization. Invalid keys: ${join(", ", [for key, share in var.shares : key if !(share == null || try(!share.allow_outside_organization || !anytrue([for arn in share.resource_arns : can(regex("^arn:aws[a-z-]*:(ec2:[^:]*:[0-9]*:(subnet|security-group|local-gateway-route-table|coip-pool)/|resource-explorer-2:[^:]*:[0-9]*:view/|bedrock:[^:]*:[0-9]*:custom-model/|sagemaker:[^:]*:[0-9]*:training-plan/|outposts:[^:]*:[0-9]*:outpost/|odb:|s3-outposts:|servicecatalog:)", arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, share in var.shares : share == null || try(!share.keep_access_after_leaving || share.allow_outside_organization, false)])
    error_message = "shares[*].keep_access_after_leaving needs allow_outside_organization = true: an account that left is outside. Invalid keys: ${join(", ", [for key, share in var.shares : key if !(share == null || try(!share.keep_access_after_leaving || share.allow_outside_organization, false))])}."
  }

  validation {
    condition     = alltrue([for key, share in var.shares : share == null || try(!anytrue([for principal in share.share_with : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", principal))]) || !anytrue([for arn in share.resource_arns : can(regex("^arn:aws[a-z-]*:(ec2:[^:]*:[0-9]*:(subnet|transit-gateway|transit-gateway-multicast-domain|prefix-list|capacity-reservation|dedicated-host|traffic-mirror-target|ipam-resource-discovery|local-gateway-route-table|coip-pool)/|route53resolver:[^:]*:[0-9]*:resolver-rule/|sagemaker:[^:]*:[0-9]*:(training-plan|sagemaker-catalog)/|(apigateway|bcm-dashboards|billing|cloudfront|codeconnections|datazone|glue|license-manager|odb|outposts|rds|resource-explorer-2|resource-groups|s3-outposts|servicecatalog|sms-voice|vpc-lattice):)", arn))]), false)])
    error_message = "shares[*].share_with has a role or user, but one of the resources can be shared only with whole accounts, such as a subnet, transit gateway, prefix list, Resolver rule, Aurora cluster or Glue table. Invalid keys: ${join(", ", [for key, share in var.shares : key if !(share == null || try(!anytrue([for principal in share.share_with : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", principal))]) || !anytrue([for arn in share.resource_arns : can(regex("^arn:aws[a-z-]*:(ec2:[^:]*:[0-9]*:(subnet|transit-gateway|transit-gateway-multicast-domain|prefix-list|capacity-reservation|dedicated-host|traffic-mirror-target|ipam-resource-discovery|local-gateway-route-table|coip-pool)/|route53resolver:[^:]*:[0-9]*:resolver-rule/|sagemaker:[^:]*:[0-9]*:(training-plan|sagemaker-catalog)/|(apigateway|bcm-dashboards|billing|cloudfront|codeconnections|datazone|glue|license-manager|odb|outposts|rds|resource-explorer-2|resource-groups|s3-outposts|servicecatalog|sms-voice|vpc-lattice):)", arn))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, share in var.shares : share == null || try(alltrue([for permission in share.permissions : contains(keys(var.permissions), permission) || can(regex("^AWSRAM[A-Za-z0-9]+$", permission)) || can(regex("^arn:aws[a-z-]*:ram:[a-z0-9-]*:([0-9]{12}|aws):permission/.+$", permission))]), false)])
    error_message = "shares[*].permissions must be a key of permissions, an AWS name that starts with AWSRAM, or the ARN of a permission. Invalid keys: ${join(", ", [for key, share in var.shares : key if !(share == null || try(alltrue([for permission in share.permissions : contains(keys(var.permissions), permission) || can(regex("^AWSRAM[A-Za-z0-9]+$", permission)) || can(regex("^arn:aws[a-z-]*:ram:[a-z0-9-]*:([0-9]{12}|aws):permission/.+$", permission))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, share in var.shares : share == null || try(share.region == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", share.region)), false)])
    error_message = "shares[*].region must be a Region name such as eu-west-1. Invalid keys: ${join(", ", [for key, share in var.shares : key if !(share == null || try(share.region == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", share.region)), false))])}."
  }

  validation {
    condition     = length(setsubtract(keys(var.permissions), flatten([for share in values(var.shares) : try(tolist(share.permissions), [])]))) == 0
    error_message = "permissions has entries that no share uses. Unused: ${join(", ", setsubtract(keys(var.permissions), flatten([for share in values(var.shares) : try(tolist(share.permissions), [])])))}."
  }
}

variable "permissions" {
  description = "Your own permissions, for less access than the AWS ones give. AWS takes them only for some types, see the README. Per label: resource_type, as RAM spells it, such as ec2:IpamPool; actions; conditions. Use the label in shares[*].permissions."
  type = map(object({
    resource_type = string
    actions       = set(string)
    conditions = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.permissions) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "permissions keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.permissions) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for permission in values(var.permissions) : permission != null])
    error_message = "permissions entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, permission in var.permissions : key if permission == null])}."
  }

  validation {
    condition     = alltrue([for key, permission in var.permissions : permission == null || try(can(regex("^[a-z0-9-]+:[A-Za-z0-9-]+$", permission.resource_type)), false)])
    error_message = "permissions[*].resource_type must look like ec2:IpamPool, spelled as RAM lists it. Invalid keys: ${join(", ", [for key, permission in var.permissions : key if !(permission == null || try(can(regex("^[a-z0-9-]+:[A-Za-z0-9-]+$", permission.resource_type)), false))])}."
  }

  validation {
    condition     = alltrue([for key, permission in var.permissions : permission == null || try(length(permission.actions) > 0 && alltrue([for action in permission.actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", action))]), false)])
    error_message = "permissions[*].actions must be exact actions such as ec2:GetIpamPoolCidrs. RAM accepts no wildcards. Invalid keys: ${join(", ", [for key, permission in var.permissions : key if !(permission == null || try(length(permission.actions) > 0 && alltrue([for action in permission.actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", action))]), false))])}."
  }

  validation {
    condition     = alltrue([for key, permission in var.permissions : permission == null || try(alltrue([for condition in permission.conditions : length(condition.test) > 0 && length(condition.variable) > 0 && length(condition.values) > 0]), false)])
    error_message = "permissions[*].conditions need test, variable and at least one value. Invalid keys: ${join(", ", [for key, permission in var.permissions : key if !(permission == null || try(alltrue([for condition in permission.conditions : length(condition.test) > 0 && length(condition.variable) > 0 && length(condition.values) > 0]), false))])}."
  }
}

variable "accept_shares" {
  description = "Invitations to accept in this account: label to the ARN of the share. Needed only for shares from outside the organization. The Region comes from the ARN."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.accept_shares) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "accept_shares keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, at most 64. Invalid keys: ${join(", ", [for key in keys(var.accept_shares) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for key, arn in var.accept_shares : arn == null || try(can(regex("^arn:aws[a-z-]*:ram:[a-z0-9-]+:[0-9]{12}:resource-share/.+$", arn)), false)])
    error_message = "accept_shares must be ARNs of resource shares. Invalid keys: ${join(", ", [for key, arn in var.accept_shares : key if !(arn == null || try(can(regex("^arn:aws[a-z-]*:ram:[a-z0-9-]+:[0-9]{12}:resource-share/.+$", arn)), false))])}."
  }

  validation {
    condition     = alltrue([for arn in values(var.accept_shares) : arn != null])
    error_message = "accept_shares entries must not be null; remove the key instead. Null keys: ${join(", ", [for key, arn in var.accept_shares : key if arn == null])}."
  }
}

variable "alerts" {
  description = "Messages about shares, by label, to an SNS topic. By default only when a share fails; only_failures = false sends every change that RAM reports. region is for shares in another Region, and the topic must be there too. enabled = false pauses it. The topic must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    only_failures = optional(bool, true)
    region        = optional(string, null)
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.alerts) : can(regex("^[a-z][a-z0-9_-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-ram-${key}") <= 64])
    error_message = "alerts keys must start with a lowercase letter and have only lowercase letters, digits, _ and -, and <application>-<environment>-<name>-ram-<key> must be at most 64 characters. Invalid keys: ${join(", ", [for key in keys(var.alerts) : key if !(can(regex("^[a-z][a-z0-9_-]*$", key)) && length("${var.application}-${var.environment}-${var.name}-ram-${key}") <= 64)])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : alert == null || try(alert.region == null || split(":", alert.sns_topic_arn)[3] == alert.region, false)])
    error_message = "alerts sns_topic_arn must be in the Region of the alert, because EventBridge sends only to topics in its own Region. Invalid keys: ${join(", ", [for key, alert in var.alerts : key if !(alert == null || try(alert.region == null || split(":", alert.sns_topic_arn)[3] == alert.region, false))])}."
  }
}
