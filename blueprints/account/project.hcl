locals {
  application = "platform"

  security_email = "security@example.com"

  # What AWS Config checks, in every account alike.
  checked_services = ["iam", "s3", "kms", "ec2"]

  # The Glue catalog for tables in S3, Athena, Glue and Redshift.
  data_lake = false

  # What the projects use, and what exists once for it. These two are free. mail, traces and ai cost by use: see the README.
  uses = ["inventory", "zone-shifts"]
}
