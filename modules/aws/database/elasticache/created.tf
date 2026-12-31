resource "terraform_data" "created" {
  input = {
    at        = plantimestamp()
    joined    = local.joined
    memcached = local.memcached
    region    = data.aws_region.current.region
    type      = var.type
  }

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.output.type == var.type
      error_message = "This cache was made with type ${self.output.type}. Another type would delete it with its data. Set type = \"${self.output.type}\", or make a second cache with another name from a backup. If the first apply failed and there is no cache, see What can fail in the README."
    }

    postcondition {
      condition     = self.output.memcached == local.memcached
      error_message = "This cache was made ${self.output.memcached ? "with" : "without"} Memcached. A change from or to Memcached would delete it. Set engine as it was, or make a second cache with another name. If the first apply failed and there is no cache, see What can fail in the README."
    }

    postcondition {
      condition     = self.output.joined == local.joined
      error_message = "This cache was made ${self.output.joined ? "with" : "without"} global.id, and AWS cannot change that. Set global as it was, or make a second cache with another name. If the first apply failed and there is no cache, see What can fail in the README."
    }

    postcondition {
      condition     = self.output.region == data.aws_region.current.region
      error_message = "This cache was made in ${self.output.region}, and the provider now works in ${data.aws_region.current.region}. Terraform would delete it. Use the provider of ${self.output.region}, and make a second call for the other Region."
    }
  }
}
