output "shop_api" {
  description = "API for the phone app and the payment company."
  type        = object({ id = string, url = string })
  value       = { id = module.shop_api.id, url = module.shop_api.url }
}

output "supplier_api" {
  description = "API for the price lists of the suppliers."
  type        = object({ id = string, url = string })
  value       = { id = module.supplier_api.id, url = module.supplier_api.url }
}
