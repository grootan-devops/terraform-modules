output "payment_arn" {
  description = "Function that takes the messages of the payment company."
  type        = string
  value       = module.payment.alias_arn
}

output "order_status_arn" {
  description = "Function that says where an order is."
  type        = string
  value       = module.order_status.alias_arn
}

output "prices_queue_arn" {
  description = "Queue for the price lists of the suppliers."
  type        = string
  value       = module.prices_queue.arn
}

output "key_arn" {
  description = "Key of the queues in this layer."
  type        = string
  value       = module.key.arn
}

output "function_names" {
  description = "Names of all functions, for the dashboard."
  type        = map(string)
  value       = { invoice = module.invoice.id, prices = module.prices.id, payment = module.payment.id, order_status = module.order_status.id, stock = module.stock.id }
}

output "live" {
  description = "API that changes the screens of the customers. The browser connects to realtime_host, the shop sends to http_host."
  type        = object({ arn = string, http_host = string, realtime_host = string, publish_policy_json = string })
  value       = { arn = module.live.arn, http_host = module.live.http_host, realtime_host = module.live.realtime_host, publish_policy_json = module.live.publish_policy_json }
}

output "returns" {
  description = "Workflow of the returns, and the queue that gives the shop the token of each one."
  type        = object({ arn = string, queue_url = string, start_policy_json = string, consumer_policy_json = string })
  value       = { arn = module.returns.arn, queue_url = module.returns_queue.url, start_policy_json = module.returns.start_policy_json, consumer_policy_json = module.returns_queue.consumer_policy_json }
}

output "deployer_role_arns" {
  description = "Function to the role that your pipeline takes to release its code. Null without pipeline_role_arns."
  type        = map(string)
  value       = { invoice = module.invoice.deployer_role_arn, prices = module.prices.deployer_role_arn, payment = module.payment.deployer_role_arn, order_status = module.order_status.deployer_role_arn, stock = module.stock.deployer_role_arn }
}
