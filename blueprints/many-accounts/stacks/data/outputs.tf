output "database_password_arn" {
  description = "Secret with the password of the main user of the database."
  type        = string
  value       = module.database_password.arn
}

output "app_settings" {
  description = "Region to the secret that the shop reads there, and the policy to read it."
  type        = object({ arns = map(string), key_arns = map(string), reader_policy_json = string })
  value = {
    arns               = merge({ (local.region) = module.app_settings.arn }, module.app_settings.replica_arns)
    key_arns           = merge({ (local.region) = module.key.arn }, { for region, copy in local.copies : region => copy.kms_key_arn })
    reader_policy_json = module.app_settings.reader_policy_json
  }
}

output "carts" {
  description = "Table of the shopping carts. It has the same name in both Regions, and the policies are for both."
  type        = object({ name = string, reader_policy_json = string, writer_policy_json = string })
  value       = { name = module.carts.name, reader_policy_json = module.carts.reader_policy_json, writer_policy_json = module.carts.writer_policy_json }
}

output "pictures" {
  description = "Where the shop reads and writes pictures: with two Regions the ARN of one access point for both, else the name of the bucket."
  type        = object({ address = string, reader_policy_json = string, writer_policy_json = string })
  value = {
    address            = var.copy_region == null ? module.pictures.name : module.pictures_everywhere[0].arn
    reader_policy_json = var.copy_region == null ? module.pictures.reader_policy_json : module.pictures_everywhere[0].reader_policy_json
    writer_policy_json = var.copy_region == null ? module.pictures.writer_policy_json : module.pictures_everywhere[0].writer_policy_json
  }
}
