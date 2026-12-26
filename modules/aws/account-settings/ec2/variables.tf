variable "application" {
  description = "First part of <application>-<environment>-<name>, which names this call in the error messages of the key check. These settings take no names and no tags."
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
  description = "Last part of <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }
}

variable "vpc_block_public_access" {
  description = "Block public access for all VPCs of the Region. block-ingress blocks connections from the internet, but NAT and egress-only internet gateways still work outbound. block-bidirectional blocks all traffic through internet gateways, also NAT. Both can take a public website offline: exclude its VPC or subnets first. off allows everything. Null leaves the setting alone. Removing the value after it was set, or destroy, sets off."
  type        = string
  default     = null

  validation {
    condition     = var.vpc_block_public_access == null ? true : contains(["off", "block-ingress", "block-bidirectional"], var.vpc_block_public_access)
    error_message = "vpc_block_public_access must be null, off, block-ingress or block-bidirectional. Got \"${coalesce(var.vpc_block_public_access, "null")}\"."
  }
}

variable "ebs_encryption_by_default" {
  description = "Encrypt every new EBS volume and snapshot copy of the Region. true turns it on with the key that encryption chooses. false turns it off. Null leaves the setting alone. Removing the value after it was set, or destroy, turns encryption by default off."
  type        = bool
  default     = true
}

variable "encryption" {
  description = "Default EBS key while ebs_encryption_by_default is true: customer_key uses kms_key_arn, aws_key uses the AWS managed key aws/ebs."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that becomes the default EBS key. Required while ebs_encryption_by_default is true and encryption is customer_key. Its key policy must allow the service-linked role of Auto Scaling. Changing it sets the new key; existing volumes keep their key."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not a key ID or an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (coalesce(var.ebs_encryption_by_default, false) && var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is \"${coalesce(var.kms_key_arn, "null")}\". Set it when ebs_encryption_by_default is true and encryption is customer_key, and leave it out in every other case."
  }
}

variable "ebs_snapshot_block_public_access" {
  description = "Public sharing of EBS snapshots in the Region. block-new-sharing refuses new public shares. block-all-sharing also hides snapshots that are public now. unblocked allows public sharing. Null leaves the setting alone. Removing the value after it was set, or destroy, sets unblocked."
  type        = string
  default     = "block-new-sharing"

  validation {
    condition     = var.ebs_snapshot_block_public_access == null ? true : contains(["block-new-sharing", "block-all-sharing", "unblocked"], var.ebs_snapshot_block_public_access)
    error_message = "ebs_snapshot_block_public_access must be null, block-new-sharing, block-all-sharing or unblocked. Got \"${coalesce(var.ebs_snapshot_block_public_access, "null")}\"."
  }
}

variable "ami_block_public_access" {
  description = "Public sharing of AMIs in the Region. block-new-sharing refuses to make an AMI public; AMIs that are public now stay public. unblocked allows it. Null leaves the setting alone. Removing the value or destroy changes nothing in AWS."
  type        = string
  default     = "block-new-sharing"

  validation {
    condition     = var.ami_block_public_access == null ? true : contains(["block-new-sharing", "unblocked"], var.ami_block_public_access)
    error_message = "ami_block_public_access must be null, block-new-sharing or unblocked. Got \"${coalesce(var.ami_block_public_access, "null")}\"."
  }
}

variable "instance_metadata_defaults" {
  description = "Instance metadata (IMDS) defaults for instances launched from now on; running instances do not change, and a value set at launch wins. http_tokens: required (default, IMDSv2 only), optional or no-preference. http_put_response_hop_limit: 1 to 64, default 2 so that containers work, -1 for no preference. http_endpoint and instance_metadata_tags: enabled, disabled or no-preference (default). Null leaves the settings alone. Removing the value after it was set, or destroy, sets no preference for all four."
  type = object({
    http_tokens                 = optional(string, "required")
    http_put_response_hop_limit = optional(number, 2)
    http_endpoint               = optional(string, "no-preference")
    instance_metadata_tags      = optional(string, "no-preference")
  })
  default = {}

  validation {
    condition     = var.instance_metadata_defaults == null ? true : contains(["required", "optional", "no-preference"], var.instance_metadata_defaults.http_tokens)
    error_message = "instance_metadata_defaults.http_tokens must be required, optional or no-preference. Got \"${try(var.instance_metadata_defaults.http_tokens, "null")}\"."
  }

  validation {
    condition     = var.instance_metadata_defaults == null ? true : floor(var.instance_metadata_defaults.http_put_response_hop_limit) == var.instance_metadata_defaults.http_put_response_hop_limit && (var.instance_metadata_defaults.http_put_response_hop_limit == -1 || var.instance_metadata_defaults.http_put_response_hop_limit >= 1 && var.instance_metadata_defaults.http_put_response_hop_limit <= 64)
    error_message = "instance_metadata_defaults.http_put_response_hop_limit must be a whole number from 1 to 64, or -1 for no preference. Got ${try(var.instance_metadata_defaults.http_put_response_hop_limit, "null")}."
  }

  validation {
    condition     = var.instance_metadata_defaults == null ? true : contains(["enabled", "disabled", "no-preference"], var.instance_metadata_defaults.http_endpoint)
    error_message = "instance_metadata_defaults.http_endpoint must be enabled, disabled or no-preference. Got \"${try(var.instance_metadata_defaults.http_endpoint, "null")}\"."
  }

  validation {
    condition     = var.instance_metadata_defaults == null ? true : contains(["enabled", "disabled", "no-preference"], var.instance_metadata_defaults.instance_metadata_tags)
    error_message = "instance_metadata_defaults.instance_metadata_tags must be enabled, disabled or no-preference. Got \"${try(var.instance_metadata_defaults.instance_metadata_tags, "null")}\"."
  }

  validation {
    condition     = var.instance_metadata_defaults == null ? true : var.instance_metadata_defaults.http_tokens != "no-preference" || var.instance_metadata_defaults.http_put_response_hop_limit != -1 || var.instance_metadata_defaults.http_endpoint != "no-preference" || var.instance_metadata_defaults.instance_metadata_tags != "no-preference"
    error_message = "instance_metadata_defaults has no preference in all four fields, which AWS stores as nothing. Set at least one, or set instance_metadata_defaults = null."
  }
}

variable "serial_console_access" {
  description = "Access to the EC2 serial console in the Region. false (default) denies it, as AWS does in a new account. true allows it to users whose IAM policy allows it too. Null leaves the setting alone. Removing the value after it was set, or destroy, denies access."
  type        = bool
  default     = false
}
