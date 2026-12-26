override_resource {
  target = module.jobs.module.job_roles["bronze"].aws_iam_role.this
  values = { arn = "arn:aws:iam::111122223333:role/bronze" }
}

override_resource {
  target = module.jobs.module.job_roles["silver"].aws_iam_role.this
  values = { arn = "arn:aws:iam::111122223333:role/silver" }
}

override_resource {
  target = module.nightly.module.workflow.module.role[0].aws_iam_role.this
  values = { arn = "arn:aws:iam::111122223333:role/nightly" }
}

override_resource {
  target = module.best_sellers.module.role[0].aws_iam_role.this
  values = { arn = "arn:aws:iam::111122223333:role/best-sellers" }
}
