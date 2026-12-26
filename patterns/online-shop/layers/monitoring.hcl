locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//monitoring"
}

dependency "network" {
  config_path = "${get_original_terragrunt_dir()}/../network"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    subnet_ids      = { public = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], app = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"], database = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"] }
    alarm_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alarms"
  }
}

dependency "data" {
  config_path = "${get_original_terragrunt_dir()}/../data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    database     = { id = "shop", arn = "arn:aws:rds:eu-west-1:111122223333:cluster:shop", host = "shop.proxy-0123456789ab.eu-west-1.rds.amazonaws.com", port = 5432, connect_policy_json = "{}" }
    files_bucket = { name = "files", arn = "arn:aws:s3:::files" }
  }
}

dependency "functions" {
  config_path = "${get_original_terragrunt_dir()}/../functions"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    function_names = { invoice = "invoice", prices = "prices", payment = "payment", order_status = "order-status", stock = "stock" }
  }
}

dependency "platform" {
  config_path = "${get_original_terragrunt_dir()}/../platform"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    site          = { url = "https://shop.example.com", arn = "arn:aws:cloudfront::111122223333:distribution/E1ABCDEFGHIJKL", distribution_id = "E1ABCDEFGHIJKL" }
    load_balancer = { arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/app/0123456789abcdef", arn_suffix = "app/app/0123456789abcdef", shop_target_group_arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/shop/0123456789abcdef", alarm_arns = { target_errors = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:app-target_errors", shop_unhealthy_targets = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:app-shop_unhealthy_targets" } }
    cluster       = { name = "main", arn = "arn:aws:eks:eu-west-1:111122223333:cluster/main", autoscaling_group_names = { main = "eks-main" }, alarm_arns = {} }
  }
}

inputs = {
  subnet_ids            = dependency.network.outputs.subnet_ids
  alarm_topic_arn       = dependency.network.outputs.alarm_topic_arn
  database              = dependency.data.outputs.database
  files_bucket          = dependency.data.outputs.files_bucket
  function_names        = dependency.functions.outputs.function_names
  site_url              = dependency.platform.outputs.site.url
  site_arn              = dependency.platform.outputs.site.arn
  load_balancer         = dependency.platform.outputs.load_balancer
  cluster               = dependency.platform.outputs.cluster
  warehouse             = local.project.warehouse
  connect_warehouse     = local.env.connect_warehouse
  code_released         = local.env.code_released
  hours_without_orders  = local.env.hours_without_orders
  check_resilience      = local.env.check_resilience
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
  zones                 = local.env.network.zones
}
