output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Endpoint of the Kubernetes API server."
  value       = module.eks.cluster_endpoint
}

output "cluster_version" {
  description = "Kubernetes version running on the control plane."
  value       = module.eks.cluster_version
}

output "cluster_security_group_id" {
  description = "Security group ID attached to the EKS control plane."
  value       = module.eks.cluster_security_group_id
}

output "node_security_group_id" {
  description = "Security group ID shared by the worker nodes."
  value       = module.eks.node_security_group_id
}

output "oidc_provider_arn" {
  description = "IRSA OIDC provider ARN for workloads that use IAM roles for service accounts."
  value       = module.eks.oidc_provider_arn
}

output "node_group" {
  description = "Managed node group details."
  value       = module.eks.eks_managed_node_groups
  sensitive   = true
}

output "vpc_id" {
  description = "VPC ID."
  value       = module.vpc.vpc_id
}

output "region" {
  description = "AWS region the cluster is deployed in."
  value       = var.region
}

output "configure_kubectl" {
  description = "Command to point kubectl at this cluster (run from inside the VPC, e.g. the bastion)."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}

output "bastion_instance_id" {
  description = "Instance ID of the bastion host."
  value       = aws_instance.bastion.id
}

output "bastion_private_ip" {
  description = "Private IP of the bastion host (it has no public IP)."
  value       = aws_instance.bastion.private_ip
}

output "bastion_ssm_command" {
  description = "Open a shell on the bastion via SSM Session Manager (no SSH key or open port needed)."
  value       = "aws ssm start-session --target ${aws_instance.bastion.id} --region ${var.region}"
}
