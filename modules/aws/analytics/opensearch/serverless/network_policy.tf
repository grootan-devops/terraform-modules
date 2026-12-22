resource "aws_opensearchserverless_security_policy" "network" {
  name        = local.network_policy_name
  type        = "network"
  description = "Network access for collection ${local.rendered_name}."
  policy      = local.network_policy

  lifecycle {
    # L3: AWS quota for a network policy document.
    precondition {
      condition     = length(local.network_policy) <= 10240
      error_message = "The network policy for ${local.rendered_name} is ${length(local.network_policy)} characters. Allowed: at most 10,240 (AOSS quota). Reduce network.vpc_endpoint_ids."
    }
  }
}
