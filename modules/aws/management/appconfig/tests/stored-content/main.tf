terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "content" {
  description = "Content of the profile flags as it is written in the code."
  type        = string
}

variable "stored_content" {
  description = "The same content as AWS stores it, with its own fields."
  type        = string
}

resource "terraform_data" "content" {
  for_each = toset(["flags"])

  input = sha256(var.content)
}

resource "aws_appconfig_hosted_configuration_version" "this" {
  for_each = toset(["flags"])

  application_id           = "app1234"
  configuration_profile_id = "pro1234"
  content                  = var.stored_content
  content_type             = "application/json"
}
