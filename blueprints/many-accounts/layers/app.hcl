locals {
  project = read_terragrunt_config(find_in_parent_folders("project.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  root    = dirname(find_in_parent_folders("root.hcl"))

  # Things that exist once in each Region have the names home and second.
  side = local.env.region == local.project.home_region ? "home" : "second"
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/stacks//app"
}

dependency "base" {
  config_path = "${get_original_terragrunt_dir()}/../base"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    vpc = {
      id              = "vpc-0123456789abcdef0"
      cidr_blocks     = [local.env.network.cidr_block]
      route_table_ids = { public = "rtb-0123456789abcdef0", app = "rtb-0123456789abcdef1", database = "rtb-0123456789abcdef2", hub = "rtb-0123456789abcdef3" }
    }
    subnet_ids         = { public = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"], app = ["subnet-0123456789abcdef2", "subnet-0123456789abcdef3"], database = ["subnet-0123456789abcdef4", "subnet-0123456789abcdef5"] }
    security_group_ids = { load_balancer = "sg-0123456789abcdef0", partner = "sg-0123456789abcdef1", app = "sg-0123456789abcdef2" }
    alarm_topic_arn    = "arn:aws:sns:${local.env.region}:${local.env.account_id}:alarms"
  }
}

dependency "home_base" {
  # Both Regions of prod have one domain, and its zone was made with the first one.
  config_path = "${local.root}/envs/${local.env.environment}/base"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    zone = { id = "Z0123456789ABCDEFGHI4", name = "${local.env.environment}-shop.example.com", name_servers = ["ns-1.awsdns-01.com", "ns-2.awsdns-02.net"] }
  }
}

dependency "data" {
  config_path = "${local.root}/envs/${local.env.environment}/data"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    app_settings = {
      arns     = { (local.env.region) = "arn:aws:secretsmanager:${local.env.region}:${local.env.account_id}:secret:app-AbCdEf" }
      key_arns = { (local.env.region) = "arn:aws:kms:${local.env.region}:${local.env.account_id}:key/mrk-0123456789abcdef0123456789abcdef" }
    }
    carts    = { name = "carts", reader_policy_json = "{}", writer_policy_json = "{}" }
    pictures = { address = "arn:aws:s3::${local.env.account_id}:accesspoint/abcdefghijkl.mrap", reader_policy_json = "{}", writer_policy_json = "{}" }
  }
}

dependency "database" {
  config_path = "${get_original_terragrunt_dir()}/../database"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    database = {
      writer_host = "shop.cluster-0123456789ab.eu-west-1.rds.amazonaws.com"
      reader_host = "shop.cluster-ro-0123456789ab.eu-west-1.rds.amazonaws.com"
      port        = 5432
      connect_policies_json = {
        own   = "{}"
        first = "{}"
      }
    }
  }
}

dependency "services" {
  # Another account: images, names and the check of addresses are in the network account.
  config_path = "${local.root}/envs/network/services"

  mock_outputs_allowed_terraform_commands = ["init", "validate"]
  mock_outputs = {
    internal_zone = { id = "Z0123456789ABCDEFGHI2", name = "internal.${local.project.parent_zone.name}" }
    shared_apps   = { arn = "arn:aws:vpc-lattice:${local.env.region}:${local.project.account_ids.network}:servicenetwork/sn-0123456789abcdef0", check_address_url = "https://check-address-0123456789abcdef0.7d67968.vpc-lattice-svcs.eu-west-1.on.aws", client_policy_json = "{}" }
    image_urls    = { shop-web = "${local.project.account_ids.network}.dkr.ecr.${local.project.home_region}.amazonaws.com/shop/web" }
  }
}

inputs = {
  vpc_id             = dependency.base.outputs.vpc.id
  subnet_ids         = dependency.base.outputs.subnet_ids
  security_group_ids = dependency.base.outputs.security_group_ids
  alarm_topic_arn    = dependency.base.outputs.alarm_topic_arn
  domain_name        = dependency.home_base.outputs.zone.name
  zone_id            = dependency.home_base.outputs.zone.id
  first_region       = local.side == "home"
  app_settings       = dependency.data.outputs.app_settings
  carts              = dependency.data.outputs.carts
  pictures           = dependency.data.outputs.pictures
  database           = dependency.database.outputs.database

  # Each Region pulls from the copy of the image near by.
  image       = "${replace(dependency.services.outputs.image_urls["shop-web"], local.project.home_region, local.env.region)}:${local.env.image_tag}"
  shared_apps = local.side == "home" ? dependency.services.outputs.shared_apps : null
  office_url  = can(local.env.office_network) ? "http://office.${dependency.services.outputs.internal_zone.name}:${local.project.office_port}" : null

  app_port              = local.project.app_port
  health_path           = local.project.health_path
  service               = local.env.service
  behind_accelerator    = local.env.behind_accelerator
  partner_account_ids   = try(local.env.partner_account_ids, {})
  partner_endpoint_ids  = try(local.env.partner_endpoint_ids, {})
  alarms                = local.env.alarms
  log_retention_in_days = local.env.log_retention_in_days
  protect               = local.env.protect
}
