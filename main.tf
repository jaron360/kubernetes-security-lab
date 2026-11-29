data "aws_availability_zones" "available" {
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

data "aws_partition" "current" {}

# Latest Amazon Linux 2023 AMI for the bastion host.
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  # Two AZs for the cluster and node group.
  azs = slice(data.aws_availability_zones.available.names, 0, 2)

  # /16 split into:
  #   public   10.20.0.0/24, 10.20.1.0/24   -> load balancers
  #   private  10.20.16.0/24, 10.20.17.0/24 -> worker nodes + control plane ENIs
  public_subnets  = [for i, _ in local.azs : cidrsubnet(var.vpc_cidr, 8, i)]
  private_subnets = [for i, _ in local.azs : cidrsubnet(var.vpc_cidr, 8, i + 16)]

  tags = merge(
    {
      Project     = var.name
      Environment = var.environment
      ManagedBy   = "terraform"
    },
    var.tags,
  )
}
