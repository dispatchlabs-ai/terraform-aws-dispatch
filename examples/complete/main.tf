provider "aws" {
  region = "us-east-1"
}
provider "aws" {
  alias  = "edge"
  region = "us-east-1"
}
module "dispatch" {
  source             = "../.."
  providers          = { aws = aws, aws.edge = aws.edge }
  name               = "dispatch-example"
  availability_zones = ["us-east-1a", "us-east-1b"]
  vpc_cidr           = "10.80.0.0/16"
  # Foundation-only. See README before supplying images/application and activation.
}
