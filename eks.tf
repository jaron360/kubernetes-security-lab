module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.name
  kubernetes_version = var.kubernetes_version

  # Private cluster: the Kubernetes API endpoint is reachable only from inside the
  # VPC. Public access is off by default; the bastion (section bastion.tf) is how
  # you reach the API from outside.
  endpoint_private_access      = true
  endpoint_public_access       = var.cluster_endpoint_public_access
  endpoint_public_access_cidrs = var.cluster_endpoint_public_access_cidrs

  # Use the EKS access-entry API for auth and make the identity running Terraform
  # a cluster administrator.
  authentication_mode                      = "API"
  enable_cluster_creator_admin_permissions = true

  # Grant the bastion's instance role cluster-admin via an access entry, so kubectl
  # on the bastion works out of the box.
  access_entries = {
    bastion = {
      principal_arn = aws_iam_role.bastion.arn
      policy_associations = {
        admin = {
          policy_arn = "arn:${data.aws_partition.current.partition}:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
  }

  # Allow the bastion to reach the control plane on 443 (the private API endpoint).
  security_group_additional_rules = {
    bastion_api = {
      description              = "Bastion to Kubernetes API"
      protocol                 = "tcp"
      from_port                = 443
      to_port                  = 443
      type                     = "ingress"
      source_security_group_id = aws_security_group.bastion.id
    }
  }

  vpc_id                   = module.vpc.vpc_id
  subnet_ids               = module.vpc.private_subnets
  control_plane_subnet_ids = module.vpc.private_subnets

  # Core cluster add-ons managed by EKS. vpc-cni is installed before the nodes
  # join so pod networking is ready when they come up.
  addons = {
    coredns                = {}
    eks-pod-identity-agent = {}
    kube-proxy             = {}
    vpc-cni = {
      before_compute = true
    }
  }

  # A single managed node group of t3.medium workers.
  eks_managed_node_groups = {
    default = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = [var.node_instance_type]
      capacity_type  = "ON_DEMAND"

      min_size     = var.node_min_size
      desired_size = var.node_desired_size
      max_size     = var.node_max_size

      # Encrypted gp3 root volume.
      block_device_mappings = {
        xvda = {
          device_name = "/dev/xvda"
          ebs = {
            volume_size           = var.node_disk_size
            volume_type           = "gp3"
            encrypted             = true
            delete_on_termination = true
          }
        }
      }

      # IMDSv2 required. Hop limit 2 so ordinary pods can still reach instance
      # metadata if a workload needs it.
      metadata_options = {
        http_endpoint               = "enabled"
        http_tokens                 = "required"
        http_put_response_hop_limit = 2
      }

      labels = {
        role = "general"
      }

      tags = local.tags
    }
  }

  tags = local.tags
}
