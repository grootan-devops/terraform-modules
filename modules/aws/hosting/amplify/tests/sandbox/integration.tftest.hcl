provider "aws" {}

variables {
  application = "amplify-sbx"
  environment = "dev"
  name        = "test"
}

run "website" {
  variables {
    redirects      = [{ source = "/<*>", target = "/index.html", status = "404-200" }]
    custom_headers = yamlencode({ customHeaders = [{ pattern = "**", headers = [{ key = "X-Frame-Options", value = "DENY" }] }] })

    branches = {
      main    = { stage = "PRODUCTION", skew_protection = true, ttl_seconds = 60 }
      preview = { display_name = "pre" }
    }

    alarms = { create = true, thresholds = { client_errors = 100, latency = 3, requests = 1000 } }
  }

  assert {
    condition     = can(regex(":amplify:.*:apps/d", output.arn)) && endswith(output.branch_urls["preview"], ".amplifyapp.com") && length(output.alarm_arns) == 4
    error_message = "AWS must create the app, both branches and every alarm."
  }
}

run "headers_can_change" {
  variables {
    custom_headers = yamlencode({ customHeaders = [{ pattern = "**", headers = [{ key = "X-Frame-Options", value = "SAMEORIGIN" }] }] })
  }

  assert {
    condition     = strcontains(aws_amplify_app.this.custom_headers, "SAMEORIGIN")
    error_message = "AWS must take a change of the headers."
  }
}
