override_resource {
  target = module.organization.aws_organizations_account.this["dev"]
  values = { id = "444455556666", arn = "arn:aws:organizations::111122223333:account/o-a1b2c3d4e5/444455556666" }
}

override_resource {
  target = module.organization.aws_organizations_account.this["network"]
  values = { id = "222233334444", arn = "arn:aws:organizations::111122223333:account/o-a1b2c3d4e5/222233334444" }
}

override_resource {
  target = module.organization.aws_organizations_account.this["prod"]
  values = { id = "555566667777", arn = "arn:aws:organizations::111122223333:account/o-a1b2c3d4e5/555566667777" }
}

override_resource {
  target = module.organization.aws_organizations_account.this["security"]
  values = { id = "333344445555", arn = "arn:aws:organizations::111122223333:account/o-a1b2c3d4e5/333344445555" }
}
