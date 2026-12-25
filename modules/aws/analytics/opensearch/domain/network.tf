resource "aws_opensearch_vpc_endpoint" "this" {
  for_each = var.vpc_endpoints

  domain_arn = aws_opensearch_domain.this.arn

  vpc_options {
    subnet_ids         = each.value.subnet_ids
    security_group_ids = each.value.security_group_ids
  }
}

resource "aws_opensearch_authorize_vpc_endpoint_access" "this" {
  for_each = var.vpc_endpoint_accounts

  domain_name = aws_opensearch_domain.this.domain_name
  account     = each.value
}

resource "aws_opensearch_outbound_connection" "this" {
  for_each = var.connections

  connection_alias  = each.key
  connection_mode   = "DIRECT"
  accept_connection = local.remote_domains[each.key].account_id == local.account_id && local.remote_domains[each.key].region == local.region

  connection_properties {
    cross_cluster_search {
      skip_unavailable = each.value.skip_when_down ? "ENABLED" : "DISABLED"
    }
  }

  local_domain_info {
    owner_id    = local.account_id
    region      = local.region
    domain_name = aws_opensearch_domain.this.domain_name
  }

  remote_domain_info {
    owner_id    = local.remote_domains[each.key].account_id
    region      = local.remote_domains[each.key].region
    domain_name = local.remote_domains[each.key].name
  }
}

resource "aws_opensearch_inbound_connection_accepter" "this" {
  for_each = var.accept_connections

  connection_id = each.value

  depends_on = [aws_opensearch_domain.this]
}
