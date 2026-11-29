module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.7"

  name = var.name
  cidr = var.vpc_cidr

  azs             = local.azs
  public_subnets  = local.public_subnets
  private_subnets = local.private_subnets

  # Worker nodes sit in private subnets and reach the EKS/ECR endpoints through NAT.
  enable_nat_gateway = true
  single_nat_gateway = var.single_nat_gateway

  # Required so the cluster's private API endpoint resolves inside the VPC.
  enable_dns_support   = true
  enable_dns_hostnames = true

  # Do not auto-assign public IPs; nodes are private.
  map_public_ip_on_launch = false

  # Tags the EKS load balancer controllers use to discover where to place
  # internet-facing (public) and internal (private) load balancers.
  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = 1
  }

  tags = local.tags
}
