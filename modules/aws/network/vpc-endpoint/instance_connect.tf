module "instance_connect_security_group" {
  source = "../security-group"
  count  = try(length(var.instance_connect.security_group_ids) == 0, false) ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "${var.name}-eice"
  tags        = var.tags
  vpc_id      = var.vpc_id

  egress = merge(
    { for pair in setproduct(keys(var.instance_connect.target_cidr_blocks), var.instance_connect.ports) : "cidr-${pair[0]}-${pair[1]}" => { cidr_ipv4 = var.instance_connect.target_cidr_blocks[pair[0]], from_port = pair[1] } },
    { for pair in setproduct(keys(var.instance_connect.target_ipv6_cidr_blocks), var.instance_connect.ports) : "ipv6-${pair[0]}-${pair[1]}" => { cidr_ipv6 = var.instance_connect.target_ipv6_cidr_blocks[pair[0]], from_port = pair[1] } },
    { for pair in setproduct(keys(var.instance_connect.target_security_group_ids), var.instance_connect.ports) : "group-${pair[0]}-${pair[1]}" => { security_group_id = var.instance_connect.target_security_group_ids[pair[0]], from_port = pair[1] } },
  )
}

resource "aws_ec2_instance_connect_endpoint" "this" {
  count = var.instance_connect == null ? 0 : 1

  subnet_id          = var.instance_connect.subnet_id
  security_group_ids = length(var.instance_connect.security_group_ids) > 0 ? values(var.instance_connect.security_group_ids) : [module.instance_connect_security_group[0].id]
  preserve_client_ip = var.instance_connect.preserve_client_ip
  ip_address_type    = var.instance_connect.ip_address_type

  tags = merge(local.tags, { Name = "${local.rendered_name}-eice" })
}
