################################################################################
# General
################################################################################

variable "region" {
  description = "AWS region to deploy into."
  type        = string
  default     = "us-east-1"
}

variable "name" {
  description = "Name prefix for the cluster and all supporting resources."
  type        = string
  default     = "eks-homelab"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,28}[a-z0-9]$", var.name))
    error_message = "name must be lowercase alphanumeric with hyphens, 3-30 characters."
  }
}

variable "environment" {
  description = "Environment tag value."
  type        = string
  default     = "lab"
}

variable "tags" {
  description = "Additional tags applied to every resource."
  type        = map(string)
  default     = {}
}

################################################################################
# Networking
################################################################################

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block."
  }
}

variable "single_nat_gateway" {
  description = <<-EOT
    Use one NAT Gateway for all private subnets (true) instead of one per AZ (false).
    true keeps cost down for a lab; false is more highly available. Nodes need NAT
    egress to reach the EKS and ECR endpoints.
  EOT
  type        = bool
  default     = true
}

################################################################################
# Cluster
################################################################################

variable "kubernetes_version" {
  description = "EKS Kubernetes minor version."
  type        = string
  default     = "1.34"
}

variable "cluster_endpoint_public_access" {
  description = <<-EOT
    Whether the Kubernetes API endpoint is reachable from the public internet.
    false makes this a private cluster (reachable only inside the VPC, e.g. via the
    bastion). Leave false unless you specifically need public API access.
  EOT
  type        = bool
  default     = false
}

variable "cluster_endpoint_public_access_cidrs" {
  description = <<-EOT
    CIDRs allowed to reach the public API endpoint. Only used when
    cluster_endpoint_public_access is true. Restrict to your own IP
    (["203.0.113.4/32"]); find yours with: curl -s https://checkip.amazonaws.com
  EOT
  type        = list(string)
  default     = ["0.0.0.0/0"]

  validation {
    condition     = length(var.cluster_endpoint_public_access_cidrs) > 0
    error_message = "Provide at least one CIDR."
  }

  validation {
    condition     = alltrue([for c in var.cluster_endpoint_public_access_cidrs : can(cidrhost(c, 0))])
    error_message = "Every entry must be a valid IPv4 CIDR block."
  }
}

################################################################################
# Node group
################################################################################

variable "node_instance_type" {
  description = "EC2 instance type for the managed node group worker nodes."
  type        = string
  default     = "t3.medium"
}

variable "node_min_size" {
  description = "Minimum number of worker nodes."
  type        = number
  default     = 1
}

variable "node_desired_size" {
  description = "Desired number of worker nodes."
  type        = number
  default     = 2
}

variable "node_max_size" {
  description = "Maximum number of worker nodes."
  type        = number
  default     = 3
}

variable "node_disk_size" {
  description = "Root EBS volume size in GiB per node."
  type        = number
  default     = 20
}

################################################################################
# Bastion
################################################################################

variable "bastion_instance_type" {
  description = "EC2 instance type for the bastion host."
  type        = string
  default     = "t3.micro"
}
