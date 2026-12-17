terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
}
provider "aws" {
  region = "us-west-2"
}
provider "aws" {
  alias  = "dns"
  region = "us-west-2"
}

variable "signing_certificate" {
  description = "Public signing certificate from the Workspace SAML application, PEM encoded."
  type        = string
}
variable "image_digest" {
  description = "Set after pushing the image and configuring the DB reader and Workspace application."
  type        = string
  default     = null
}

module "web" {
  source    = "../../modules/cloud-web"
  providers = { aws = aws, aws.dns = aws.dns }

  name               = "example-web"
  hostname           = "dispatch.example.org"
  zone_id            = "Z0123456789"
  cluster_arn        = "arn:aws:ecs:us-west-2:123456789012:cluster/example"
  vpc_id             = "vpc-00000000000000001"
  private_subnet_ids = ["subnet-00000000000000001", "subnet-00000000000000002"]
  reader_secret_name = "example/web-reader"
  database = {
    host              = "db.example.org"
    name              = "dispatch"
    security_group_id = "sg-00000000000000001"
  }
  listener = {
    arn               = "arn:aws:elasticloadbalancing:us-west-2:123456789012:listener/app/example/1111111111111111/2222222222222222"
    alb_arn           = "arn:aws:elasticloadbalancing:us-west-2:123456789012:loadbalancer/app/example/1111111111111111"
    security_group_id = "sg-00000000000000002"
    dns_name          = "lb.example.org"
    zone_id           = "Z0123456789"
    priority          = 5
  }
  google = {
    idp_id              = "example"
    signing_certificate = var.signing_certificate
    pool_domain         = "example-web"
  }
  viewers      = ["viewer@example.org"]
  installation = { namespace = "example", label = "Example" }
  image_digest = var.image_digest
}

output "repository_url" { value = module.web.repository_url }
output "reader_secret_arn" { value = module.web.reader_secret_arn }
output "saml" { value = module.web.saml }
output "url" { value = module.web.url }
