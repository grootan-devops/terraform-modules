provider "aws" {}

variables {
  application = "macie-sbx"
  environment = "dev"
  name        = "test"
}

run "macie" {
  variables {
    data_identifiers = { number = { regex = "SBX-[0-9]{8}", keywords = ["customer"] } }
    filters          = { low = { archive = true, criteria = { "severity.description" = { eq = ["Low"] } } } }
  }

  assert {
    condition     = output.id != "" && length(output.data_identifier_ids) == 1
    error_message = "AWS must accept Macie, the pattern and the filter."
  }
}

run "only_macie" {
  assert {
    condition     = output.id == run.macie.id && length(output.data_identifier_ids) == 0
    error_message = "Macie must stay when the rest goes."
  }
}
