provider "aws" {}

variables {
  application = "ecr-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "every_feature" {
  variables {
    kms_key_arn = run.setup_kms.arn
    defaults    = { force_delete = true, keep_last = 10, changeable_tags = ["latest"] }

    repositories = {
      api    = {}
      worker = { immutable_tags = false, archive_unused_after_days = 60, delete_archived_after_days = 90, push_from = [split(":", run.setup_kms.arn)[4]], pull_from_lambda_in_accounts = [split(":", run.setup_kms.arn)[4]] }
    }

    public_repositories = { cli = { description = "Sandbox test, please ignore", architectures = ["x86-64"], force_delete = true } }
    pull_through_cache  = { ecr-sbx-k8s = { upstream = "kubernetes" } }
  }

  assert {
    condition     = strcontains(output.repository_urls["api"], ".dkr.ecr.") && startswith(output.public_repository_urls["cli"], "public.ecr.aws/")
    error_message = "AWS must accept private and public repositories with their policies."
  }
}

run "without_access_and_cache" {
  variables {
    kms_key_arn  = run.setup_kms.arn
    defaults     = { force_delete = true }
    repositories = { api = {}, worker = {} }
  }

  assert {
    condition     = length(aws_ecr_repository_policy.this) == 0 && aws_ecr_repository.this["worker"].image_tag_mutability == "IMMUTABLE"
    error_message = "The rights must go and the repositories must stay."
  }
}
