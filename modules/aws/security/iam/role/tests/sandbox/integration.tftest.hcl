variables {
  application      = "itest"
  environment      = "dev"
  name             = "iamrole"
  trusted_services = ["lambda.amazonaws.com"]
}

run "minimal" {
  assert {
    condition     = output.name == "itest-dev-iamrole"
    error_message = "S1: the minimal role must be created with the rendered name."
  }

  assert {
    condition     = startswith(output.unique_id, "AROA")
    error_message = "S1: unique_id must be a role ID."
  }
}

run "tag_only_change" {
  variables {
    tags = {
      Probe = "tag-update"
    }
  }

  assert {
    condition     = output.unique_id == run.minimal.unique_id
    error_message = "S12: a tag-only change must update the role in place."
  }
}

run "boundary_set" {
  variables {
    permissions_boundary_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == "arn:aws:iam::aws:policy/ReadOnlyAccess"
    error_message = "S5: the boundary must be attached."
  }
}

run "boundary_unset" {
  variables {
    permissions_boundary_arn = null
  }

  assert {
    condition     = aws_iam_role.this.permissions_boundary == null || aws_iam_role.this.permissions_boundary == ""
    error_message = "S5: the boundary must be removed."
  }

  assert {
    condition     = output.unique_id == run.minimal.unique_id
    error_message = "S5: setting and unsetting the boundary must not replace the role."
  }
}

run "policies" {
  variables {
    inline_policies = {
      read_tags = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"iam:ListRoleTags\",\"Resource\":\"arn:aws:iam::*:role/itest-dev-iamrole\"}]}"
    }
    managed_policy_arns = {
      read_only = "arn:aws:iam::aws:policy/ReadOnlyAccess"
    }
  }

  assert {
    condition     = aws_iam_role_policies_exclusive.this.policy_names == toset(["read_tags"])
    error_message = "The inline exclusive resource must list the inline policy."
  }

  assert {
    condition     = aws_iam_role_policy_attachments_exclusive.this.policy_arns == toset(["arn:aws:iam::aws:policy/ReadOnlyAccess"])
    error_message = "The attachments exclusive resource must list the attachment."
  }
}

run "trust_conditions" {
  variables {
    trusted_services = ["lambda.amazonaws.com", "events.amazonaws.com"]
    trust_conditions = {
      "events.amazonaws.com" = {
        source_arns = ["arn:aws:events:*:*:rule/itest-*"]
      }
    }
  }

  assert {
    condition     = length(jsondecode(aws_iam_role.this.assume_role_policy).Statement) == 2
    error_message = "The trust policy must hold a shared and a conditioned statement."
  }
}

run "max_session_duration" {
  variables {
    max_session_duration = 43200
  }

  assert {
    condition     = aws_iam_role.this.max_session_duration == 43200
    error_message = "S10: 43200 must be accepted."
  }
}

run "service_role_path" {
  variables {
    path = "/service-role/"
  }

  assert {
    condition     = strcontains(output.arn, ":role/service-role/itest-dev-iamrole")
    error_message = "S11: the ARN must contain the path."
  }
}

run "long_name" {
  variables {
    name = "iamrole-long-name-for-the-sandbox-truncation-check-xxxxxxxxx"
  }

  assert {
    condition     = length(output.name) == 64 && length(aws_iam_role.this.tags["Name"]) == 70
    error_message = "S4: a 70-character rendered name must create a 64-character role with the full Name tag."
  }
}
