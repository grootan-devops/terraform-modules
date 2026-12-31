# Hosting modules

Websites that AWS builds and serves from a Git repository.

| Module | Service | What it does |
| --- | --- | --- |
| [`amplify`](amplify/README.md) | Amplify Hosting | Hosts a static website or single-page app, with domains, redirects and headers. Your CI/CD uploads the files. Not the new Amplify (Gen 3) |

For a website that also has an API behind the same name, needs its own web firewall rules, or lives in a bucket of yours, take
[`network/cloudfront`](../network/cloudfront/README.md) with [`storage/s3/standard`](../storage/s3/standard/README.md).
