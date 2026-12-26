variables {
  pgp_public_key      = join("", [for i in range(150) : "A"])
  ssh_public_key      = format("ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQ%s", join("", [for i in range(350) : "A"]))
  signing_certificate = "-----BEGIN CERTIFICATE-----\nMIIBexample\n-----END CERTIFICATE-----\n"
}
