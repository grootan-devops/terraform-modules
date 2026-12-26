variable "application" {
  description = "Name of the product, the first part of every name."
  type        = string
  nullable    = false
}

variable "environment" {
  description = "Label of this place, such as prod."
  type        = string
  nullable    = false
}

variable "archive" {
  description = "Bucket and key in the security account that take the files of all accounts."
  type        = object({ bucket_name = string, trail_key_arn = string })
  nullable    = false
}

variable "network_account_id" {
  description = "Account that plans the addresses of the company."
  type        = string
  nullable    = false
}
