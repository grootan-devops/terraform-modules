resource "aws_s3files_file_system_policy" "this" {
  file_system_id = aws_s3files_file_system.this.id
  policy         = local.file_system_policy

  lifecycle {
    precondition {
      condition     = length(local.file_system_policy) <= 20000
      error_message = "The rendered file system policy has ${length(local.file_system_policy)} characters. Allowed: at most 20000 (S3 Files limit). Reduce the number of clients or use shorter role ARNs."
    }
  }
}
