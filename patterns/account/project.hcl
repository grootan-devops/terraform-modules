locals {
  application = "platform"

  security_email = "security@example.com"

  # What AWS Config checks, in every account alike.
  checked_services = ["iam", "s3", "kms", "ec2"]

  # The Glue catalog for tables in S3, Athena, Glue and Redshift.
  data_lake = false
}
