locals {
  application = "shop"

  # Processor that the image is built for: arm64, which costs less, or x86_64.
  architecture = "arm64"

  # Only these paths take files and bodies above 8 KB. The firewall blocks them everywhere else. [] blocks them on every path.
  upload_paths = ["/upload"]
}
