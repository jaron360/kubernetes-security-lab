################################################################################
# Bastion host
#
# A small EC2 instance in a private subnet used to reach the private cluster. It
# has kubectl + the AWS CLI preinstalled and an instance role mapped to the
# cluster as admin. It has no public IP and no inbound rules; you reach it with
# SSM Session Manager, and it goes out through the NAT gateway like the nodes.
################################################################################

# --- IAM: instance role + profile ---------------------------------------------

data "aws_iam_policy_document" "bastion_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "bastion" {
  name_prefix        = "${var.name}-bastion-"
  assume_role_policy = data.aws_iam_policy_document.bastion_assume.json
  description        = "Bastion host role for the ${var.name} EKS cluster"
  tags               = local.tags
}

# SSM Session Manager access (no SSH key or open port required).
resource "aws_iam_role_policy_attachment" "bastion_ssm" {
  role       = aws_iam_role.bastion.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Enough to run `aws eks update-kubeconfig`. Kubernetes authorization itself comes
# from the access entry in eks.tf, not from IAM.
resource "aws_iam_role_policy" "bastion_eks" {
  name_prefix = "eks-describe-"
  role        = aws_iam_role.bastion.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["eks:DescribeCluster", "eks:ListClusters"]
      Resource = "*"
    }]
  })
}

resource "aws_iam_instance_profile" "bastion" {
  name_prefix = "${var.name}-bastion-"
  role        = aws_iam_role.bastion.name
}

# --- Security group ------------------------------------------------------------

resource "aws_security_group" "bastion" {
  name_prefix = "${var.name}-bastion-"
  description = "Bastion host"
  vpc_id      = module.vpc.vpc_id
  tags        = merge(local.tags, { Name = "${var.name}-bastion" })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group_rule" "bastion_egress" {
  security_group_id = aws_security_group.bastion.id
  type              = "egress"
  protocol          = "-1"
  from_port         = 0
  to_port           = 0
  cidr_blocks       = ["0.0.0.0/0"]
  description       = "All outbound (SSM, Kubernetes API, package installs)"
}

# --- Instance ------------------------------------------------------------------

resource "aws_instance" "bastion" {
  ami                         = data.aws_ssm_parameter.al2023.value
  instance_type               = var.bastion_instance_type
  subnet_id                   = module.vpc.private_subnets[0]
  associate_public_ip_address = false
  vpc_security_group_ids      = [aws_security_group.bastion.id]
  iam_instance_profile        = aws_iam_instance_profile.bastion.name

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }

  user_data = <<-EOF
    #!/bin/bash
    set -euo pipefail
    dnf install -y unzip tar

    # AWS CLI v2 if not already present
    if ! command -v aws >/dev/null 2>&1; then
      curl -s "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip
      unzip -q /tmp/awscliv2.zip -d /tmp
      /tmp/aws/install
    fi

    # kubectl matching the cluster's minor version
    KVER=$(curl -Ls https://dl.k8s.io/release/stable-${var.kubernetes_version}.txt)
    curl -Ls "https://dl.k8s.io/release/$KVER/bin/linux/amd64/kubectl" -o /usr/local/bin/kubectl
    chmod +x /usr/local/bin/kubectl

    # Shared kubeconfig for every login user (ec2-user, ssm-user, root).
    # AL2023 ships the AWS CLI at /usr/bin/aws; the installer above uses
    # /usr/local/bin. Resolve whichever is on PATH.
    export PATH=/usr/local/bin:$PATH
    aws eks update-kubeconfig \
      --region ${var.region} --name ${module.eks.cluster_name} --kubeconfig /etc/kubeconfig
    chmod 644 /etc/kubeconfig
    echo 'export KUBECONFIG=/etc/kubeconfig' > /etc/profile.d/kube.sh
  EOF

  user_data_replace_on_change = true

  # Build the bastion only after the cluster exists so update-kubeconfig succeeds.
  depends_on = [module.eks]

  tags = merge(local.tags, { Name = "${var.name}-bastion" })
}
