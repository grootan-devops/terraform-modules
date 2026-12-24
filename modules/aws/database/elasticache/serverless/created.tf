resource "terraform_data" "created" {
  input = {
    memcached = !local.has_users
    region    = data.aws_region.current.region
  }

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.output.memcached == !local.has_users
      error_message = "This cache was made ${self.output.memcached ? "with" : "without"} Memcached. A change from or to Memcached needs a new, empty cache. Set engine as it was, or make a second cache with another name. If the first apply failed and there is no cache, see What can fail in the README."
    }

    postcondition {
      condition     = self.output.region == data.aws_region.current.region
      error_message = "This cache was made in ${self.output.region}, and the provider now works in ${data.aws_region.current.region}. Terraform would delete it. Use the provider of ${self.output.region}, and make a second call for the other Region."
    }
  }
}
