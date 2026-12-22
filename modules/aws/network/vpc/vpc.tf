resource "aws_vpc" "this" {
  cidr_block                           = var.cidr_block
  instance_tenancy                     = "default"
  enable_dns_support                   = var.dns.enable_dns_support
  enable_dns_hostnames                 = var.dns.enable_dns_hostnames
  enable_network_address_usage_metrics = true
  assign_generated_ipv6_cidr_block     = var.ipv6.enabled ? true : null

  tags = local.tags

  lifecycle {
    # Subnet /64s are cidrsubnet(<VPC block>, 8, n), which assumes the Amazon-provided /56. Known
    # only after apply.
    postcondition {
      condition     = !var.ipv6.enabled ? true : try(split("/", self.ipv6_cidr_block)[1] == "56", false)
      error_message = "ipv6.enabled = true expects AWS to assign an Amazon-provided /56 to VPC ${self.id}; got \"${coalesce(self.ipv6_cidr_block, "none")}\". The subnet /64 numbering (cidrsubnet(<VPC block>, 8, n)) needs a /56."
    }
  }
}

# V3: Docker's default bridge network is 172.17.0.0/16. Hosts and build agents that run Docker in
# such a VPC lose routes to the overlapping addresses. A warning, not an error.
check "docker_bridge_overlap" {
  assert {
    condition     = !can(cidrnetmask(var.cidr_block)) || try(cidrhost("${split("/", var.cidr_block)[0]}/16", 0) != "172.17.0.0", true)
    error_message = "cidr_block ${var.cidr_block} overlaps 172.17.0.0/16, Docker's default bridge network. Containers on Docker hosts in this VPC cannot reach the overlapping addresses unless the bridge is moved (bip in daemon.json)."
  }
}
