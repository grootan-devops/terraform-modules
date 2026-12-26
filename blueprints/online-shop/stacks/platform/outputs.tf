output "site" {
  description = "The shop on the internet: its address, and its name in CloudFront."
  type        = object({ url = string, arn = string, distribution_id = string })
  value       = { url = "https://${var.domain_name}", arn = module.site.arn, distribution_id = module.site.id }
}

output "private_url" {
  description = "The shop for the warehouse and the team, without the internet."
  type        = string
  value       = "https://${local.private_name}"
}

output "load_balancer" {
  description = "The private load balancer. shop_target_group_arn goes into the TargetGroupBinding of your app, the rest to alarms and pictures."
  type        = object({ arn = string, arn_suffix = string, shop_target_group_arn = string, alarm_arns = map(string) })
  value = {
    arn                   = module.load_balancer.arn
    arn_suffix            = module.load_balancer.arn_suffix
    shop_target_group_arn = module.load_balancer.target_group_arns["shop"]
    alarm_arns            = module.load_balancer.alarm_arns
  }
}

output "cluster" {
  description = "The Kubernetes cluster. autoscaling_group_names are its groups of servers."
  type        = object({ name = string, arn = string, autoscaling_group_names = map(string), alarm_arns = map(string) })
  value = {
    name                    = module.cluster.id
    arn                     = module.cluster.arn
    autoscaling_group_names = module.cluster.autoscaling_group_names
    alarm_arns              = module.cluster.alarm_arns
  }
}

output "settings_path" {
  description = "Path in Parameter Store with all addresses. The pods get only this one."
  type        = string
  value       = "/${var.application}/${var.environment}/settings/"
}

output "pictures_bucket" {
  description = "Bucket for the pictures of the products, below pictures/."
  type        = string
  value       = module.pictures.name
}
