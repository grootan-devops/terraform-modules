provider "aws" {}

variables {
  application = "vpn-sbx"
  environment = "dev"
  name        = "offices"
}

run "setup_hub" {
  state_key = "hub"

  module {
    source = "../transit-gateway/hub"
  }

  variables {
    name            = "hub"
    amazon_side_asn = 64520
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    name                    = "alerts"
    deletion_window_in_days = 7
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }

  variables {
    name        = "alerts"
    kms_key_arn = run.setup_kms.arn
  }
}

run "setup_secret" {
  state_key = "secret"

  module {
    source = "../../security/secrets-manager"
  }

  variables {
    name                     = "keys"
    kms_key_arn              = run.setup_kms.arn
    secret                   = { recovery_window_in_days = 0 }
    secret_string_wo         = jsonencode({ tunnel1 = "a${substr(sha256("first1${run.setup_kms.arn}"), 0, 30)}", tunnel2 = "b${substr(sha256("first2${run.setup_kms.arn}"), 0, 30)}" })
    secret_string_wo_version = 1
  }
}

run "transit_gateway" {
  variables {
    target      = { type = "transit_gateway", transit_gateway_id = run.setup_hub.id }
    tunnel_logs = { create = true, retention_in_days = 1 }
    encryption  = "aws_key"
    alarms      = { create = true }
    alerts      = { all = { sns_topic_arn = run.setup_topic.arn } }

    connections = {
      secure = { ip_address = "172.0.0.1", bgp_asn = 4200000010, preshared_key_secret = { arn = run.setup_secret.arn, version_id = run.setup_secret.version_id } }

      old = {
        ip_address           = "172.0.0.2"
        routing              = "static"
        preshared_key_secret = { arn = run.setup_secret.arn }

        tunnel_options = {
          ike_versions          = ["ikev1", "ikev2"]
          encryption_algorithms = ["AES128", "AES256"]
          integrity_algorithms  = ["SHA1", "SHA2-256"]
          dh_groups             = [2, 14]
        }
      }
    }
  }

  assert {
    condition     = alltrue([for key in ["secure", "old"] : startswith(output.ids[key], "vpn-") && startswith(output.attachment_ids[key], "tgw-attach-") && startswith(output.arns[key], "arn:")])
    error_message = "AWS must create both connections, and attach them to the hub."
  }

  assert {
    condition     = alltrue([for stack in aws_cloudformation_stack.this : alltrue([for tunnel in jsondecode(stack.template_body).Resources.Connection.Properties.VpnTunnelOptionsSpecifications : startswith(tunnel.PreSharedKey, "{{resolve:secretsmanager:arn:")])])
    error_message = "The state must have only references to the pre-shared keys."
  }

  assert {
    condition     = length(output.alarm_arns) == 4 && startswith(aws_cloudwatch_event_rule.alert["all"].arn, "arn:")
    error_message = "AWS must accept the alarms and the alert."
  }
}

run "setup_new_keys" {
  state_key = "secret"

  module {
    source = "../../security/secrets-manager"
  }

  variables {
    name                     = "keys"
    kms_key_arn              = run.setup_kms.arn
    secret                   = { recovery_window_in_days = 0 }
    secret_string_wo         = jsonencode({ tunnel1 = "a${substr(sha256("second1${run.setup_kms.arn}"), 0, 30)}", tunnel2 = "b${substr(sha256("second2${run.setup_kms.arn}"), 0, 30)}" })
    secret_string_wo_version = 2
  }
}

run "transit_gateway_new_keys_logs_off" {
  variables {
    target = { type = "transit_gateway", transit_gateway_id = run.setup_hub.id }

    connections = {
      secure = { ip_address = "172.0.0.1", bgp_asn = 4200000010, preshared_key_secret = { arn = run.setup_new_keys.arn, version_id = run.setup_new_keys.version_id } }
    }
  }

  assert {
    condition     = output.ids["secure"] == run.transit_gateway.ids["secure"] && output.attachment_ids["secure"] == run.transit_gateway.attachment_ids["secure"] && run.setup_new_keys.version_id != run.setup_secret.version_id
    error_message = "New keys and logs that are turned off must keep the connection and its attachment."
  }
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../vpc"
  }

  variables {
    name       = "vpc"
    cidr_block = "10.97.0.0/24"
    encryption = "aws_key"
    subnets    = { app = { type = "isolated", cidr_blocks = { "${split(":", run.setup_hub.arn)[3]}a" = "10.97.0.0/28" } } }
  }
}

run "virtual_private_gateway" {
  state_key = "virtual_private_gateway"

  variables {
    name   = "vpc"
    target = { type = "virtual_private_gateway", vpc_id = run.setup_vpc.id }
    routes = { route_table_ids = run.setup_vpc.route_table_ids }

    connections = {
      bgp    = { ip_address = "172.0.0.3", bgp_asn = 65010, preshared_key_secret = { arn = run.setup_secret.arn } }
      static = { ip_address = "172.0.0.4", preshared_key_secret = { arn = run.setup_secret.arn }, routing = "static", static_routes = ["192.168.60.0/24"] }
    }
  }

  assert {
    condition     = startswith(output.vpn_gateway_id, "vgw-") && length(output.ids) == 2
    error_message = "Two connections must share one gateway on the VPC."
  }
}

run "concentrator" {
  state_key = "concentrator"

  variables {
    name        = "branches"
    target      = { type = "vpn_concentrator", transit_gateway_id = run.setup_hub.id }
    connections = { branch = { ip_address = "172.0.0.5", bgp_asn = 65050, preshared_key_secret = { arn = run.setup_secret.arn } } }
  }

  assert {
    condition     = startswith(output.concentrator_attachment_id, "tgw-attach-") && startswith(output.ids["branch"], "vpn-")
    error_message = "AWS must create the concentrator with one attachment, and the connection on it."
  }
}
