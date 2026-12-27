locals {
  application = "platform"

  security_email = "security@example.com"

  # What AWS Config checks, in every account alike.
  checked_services = ["iam", "s3", "kms", "ec2"]

  # Regions from which the alert "somebody uses root" listens, besides your own. null is right for most: AWS records a sign-in as root in
  # us-east-1, us-east-2 or us-west-2. Does your organization close some of them? Then name only the open ones.
  alert_regions = null

  # The Glue catalog for tables in S3, Athena, Glue and Redshift.
  data_lake = false

  # What the projects use, and what exists once for it. These two are free, and so is containers.
  # mail, text-messages, traces and ai cost by use: see the README.
  uses = ["inventory", "zone-shifts"]
}
