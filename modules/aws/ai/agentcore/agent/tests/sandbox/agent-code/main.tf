terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "bucket" {
  description = "Bucket that gets the code of the test agent."
  type        = string
  nullable    = false
}

resource "aws_s3_object" "code" {
  bucket         = var.bucket
  key            = "agent.zip"
  content_type   = "application/zip"
  content_base64 = "UEsDBBQAAAAIAAAAIVwdM2ZmTAEAAJgCAAAHAAAAbWFpbi5weY2STU8CMRCG7/0VTU9tsq4bT4TEAxoCB0UieyeVzrI1pV07BbIx/ne7XQRFTGxvnfedPvOhN43zgb6isxl1SCrvNrQOockR/A481b3gTiJMy3L+DG9bwDCVVhnwGe3eFklJCFkZiUhHa7CBXzaIIaHxKKioh8a0HMFUGX1xqj2EUlgGSW8TVK62mwZ5EuRgV04BF0dh546gVi09YOMsAr8pikvxGqQCz9m9syHiXZVtAyyjTDaN0SsZtLPX3X/sP+YHsOtQRzsGzw1Y3gELcWY9OfEceV9pA/ne6wC9lxzbotxyMi5TX751JLn6jr0zDDJskQ0pm4I0oW7Zx88E86fFHxnSvz5CcR1nlN4OiPkawoUKi19lfVHIbswRwmGsdKd9nFVKMZqMZ+VyNnocM9FxkdOKcM6KPN2YeVAMCpH12yL6bVtWzkOnE+QTUEsBAhQDFAAAAAgAAAAhXB0zZmZMAQAAmAIAAAcAAAAAAAAAAAAAAKQBAAAAAG1haW4ucHlQSwUGAAAAAAEAAQA1AAAAcQEAAAAA"
}

output "key" {
  description = "Name of the zip in the bucket."
  type        = string
  value       = aws_s3_object.code.key
}
