resource "terraform_data" "fixed" {
  input = { type = var.type, encryption = var.encryption }

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.input.type == var.type
      error_message = "type of a warehouse cannot change: AWS would make a new, empty one and delete the old one with its data. It was made as ${self.input.type}, and you gave ${var.type}. Restore a snapshot into another module call instead, see the README."
    }

    postcondition {
      condition     = self.input.encryption == var.encryption
      error_message = "encryption of a warehouse cannot change here. It was made with ${self.input.encryption}, and you gave ${var.encryption}. Restore a snapshot into another module call instead, see the README."
    }
  }
}
