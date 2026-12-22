mock_provider "aws" {
  mock_resource "aws_organizations_organizational_unit" {
    defaults = {
      id  = "ou-ab12-cdef3456"
      arn = "arn:aws:organizations::111122223333:ou/o-exampleorg/ou-ab12-cdef3456"
    }
  }
}

variables {
  application = "shop"
  environment = "prod"
  parent_id   = "r-ab12"
}

run "defaults_empty_tree" {
  command = plan

  assert {
    condition     = length(aws_organizations_organizational_unit.this) == 0
    error_message = "An empty organizational_units map must create no OU."
  }
}

run "tree_resolves_parents" {
  command = plan

  variables {
    organizational_units = {
      Workloads = {}
      Production = {
        parent = "Workloads"
      }
    }
  }

  assert {
    condition     = aws_organizations_organizational_unit.this["Workloads"].name == "Workloads"
    error_message = "The OU name must be the map key."
  }

  assert {
    condition     = aws_organizations_organizational_unit.this["Workloads"].parent_id == "r-ab12"
    error_message = "A top-level OU must sit under parent_id."
  }

  assert {
    condition     = aws_organizations_organizational_unit.this["Production"].parent_id == "ou-ab12-cdef3456"
    error_message = "A child OU must sit under its parent OU."
  }

  assert {
    condition = aws_organizations_organizational_unit.this["Production"].tags == tomap({
      Application = "shop"
      Environment = "prod"
      Name        = "Production"
      ManagedBy   = "Terraform"
    })
    error_message = "Each OU must carry the four mandatory tags with its own Name."
  }
}

run "rejects_unknown_parent" {
  command = plan

  variables {
    organizational_units = {
      Production = {
        parent = "Workloads"
      }
    }
  }

  expect_failures = [
    var.organizational_units,
  ]
}

run "rejects_self_parent" {
  command = plan

  variables {
    organizational_units = {
      Workloads = {
        parent = "Workloads"
      }
    }
  }

  expect_failures = [
    var.organizational_units,
  ]
}

run "rejects_bad_name" {
  command = plan

  variables {
    organizational_units = {
      "Work/loads" = {}
    }
  }

  expect_failures = [
    var.organizational_units,
  ]
}

run "rejects_bad_parent_id" {
  command = plan

  variables {
    parent_id = "root"
  }

  expect_failures = [
    var.parent_id,
  ]
}
