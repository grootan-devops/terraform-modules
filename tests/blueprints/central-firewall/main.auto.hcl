override_resource {
  target = module.spoke_vpc["orders"].aws_subnet.this["hub/eu-central-1a"]
  values = { id = "subnet-1123456789abcdef0" }
}

override_resource {
  target = module.spoke_vpc["orders"].aws_subnet.this["hub/eu-central-1b"]
  values = { id = "subnet-2123456789abcdef0" }
}

override_resource {
  target = module.spoke_vpc["billing"].aws_subnet.this["hub/eu-central-1a"]
  values = { id = "subnet-3123456789abcdef0" }
}

override_resource {
  target = module.spoke_vpc["billing"].aws_subnet.this["hub/eu-central-1b"]
  values = { id = "subnet-4123456789abcdef0" }
}

override_resource {
  target = module.spoke_attachment["orders"].aws_ec2_transit_gateway_vpc_attachment.this
  values = { id = "tgw-attach-1123456789abcdef0" }
}

override_resource {
  target = module.spoke_attachment["billing"].aws_ec2_transit_gateway_vpc_attachment.this
  values = { id = "tgw-attach-2123456789abcdef0" }
}

override_resource {
  target = aws_networkfirewall_rule_group.between_vpcs
  values = { arn = "arn:aws:network-firewall:eu-central-1:111122223333:stateful-rulegroup/between-vpcs" }
}

override_resource {
  target = aws_networkfirewall_rule_group.allowed_domains
  values = { arn = "arn:aws:network-firewall:eu-central-1:111122223333:stateful-rulegroup/allowed-domains" }
}

override_resource {
  target = aws_networkfirewall_firewall_policy.central
  values = { arn = "arn:aws:network-firewall:eu-central-1:111122223333:firewall-policy/platform-prod-central" }
}

override_resource {
  target = aws_networkfirewall_firewall.central
  values = {
    arn = "arn:aws:network-firewall:eu-central-1:111122223333:firewall/platform-prod-central"
    firewall_status = [{
      sync_states = [
        { availability_zone = "eu-central-1a", attachment = [{ endpoint_id = "vpce-1123456789abcdef0", subnet_id = "subnet-0123456789abcdef1" }] },
        { availability_zone = "eu-central-1b", attachment = [{ endpoint_id = "vpce-2123456789abcdef0", subnet_id = "subnet-0123456789abcdef2" }] },
      ]
    }]
  }
}
