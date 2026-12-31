# Who did what in every account and Region. The files go to the security account.
module "trail" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cloudtrail?ref=<version>"

  application  = var.application
  environment  = var.environment
  name         = "company"
  organization = true
  bucket_name  = var.archive.bucket_name
  kms_key_arn  = var.archive.trail_key_arn
}

# The network account may now plan the addresses of all accounts.
module "address_admin" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/ipam?ref=<version>"

  application                = var.application
  environment                = var.environment
  name                       = "addresses"
  enabled                    = false
  delegated_admin_account_id = var.network_account_id
}
