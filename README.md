<h1 align="center">☸️ Private EKS Cluster with Bastion Access</h1>

<p align="center">
  <strong>A private Amazon EKS cluster — worker nodes in private subnets, API endpoint off the public internet — reached through a bastion host.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/IaC-Terraform-7B42BC?logo=terraform&logoColor=white" alt="Terraform">
  <img src="https://img.shields.io/badge/Cloud-AWS-232F3E?logo=amazonwebservices&logoColor=FF9900" alt="AWS">
  <img src="https://img.shields.io/badge/Orchestration-Amazon_EKS-FF9900?logo=amazoneks&logoColor=white" alt="Amazon EKS">
  <img src="https://img.shields.io/badge/Terraform-%E2%89%A5%201.5.7-844FBA" alt="Terraform version">
</p>

---

Terraform for a **private** Amazon EKS cluster you deploy, then administer from a small
bastion host inside the VPC. The control plane is not exposed to the internet; the
worker nodes sit in private subnets and reach AWS through NAT.

- A **VPC** across 2 Availability Zones — 2 public subnets (NAT gateway / load balancers) and 2 private subnets (bastion, nodes, control-plane ENIs).
- An **EKS cluster** with a **private-only API endpoint**.
- One **managed node group** of `t3.medium` workers in the private subnets.
- A **bastion EC2 instance** in a private subnet with no public IP, preloaded with `kubectl` and the AWS CLI and mapped to the cluster as admin. You reach it with SSM Session Manager.

```
   You ── SSM Session Manager (AWS API, no inbound ports) ──┐
                                                            ▼
┌──────────────────────────────────────────────────────────────────────┐
│ VPC  10.20.0.0/16                                                     │
│                                                                      │
│  ┌── public subnets ─────┐   ┌── private subnets ──────────────────┐ │
│  │                       │   │                                     │ │
│  │   Internet Gateway    │   │  ┌──────────────┐  443  ┌─────────┐ │ │
│  │          ▲            │   │  │   Bastion    │──────▶│   EKS   │ │ │
│  │          │            │   │  │kubectl+awscli│       │ control │ │ │
│  │     NAT Gateway ◀─────┼───┼──┤              │       │  plane  │ │ │
│  │                       │   │  └──────────────┘       └─────────┘ │ │
│  │                       │   │  ┌──────┐  ┌──────┐                 │ │
│  │                ◀──────┼───┼──│ node │  │ node │                 │ │
│  │                       │   │  │t3.med│  │t3.med│                 │ │
│  └───────────────────────┘   │  └──────┘  └──────┘                 │ │
│                              └─────────────────────────────────────┘ │
└──────────────────────────────────────────────────────────────────────┘
        All private-subnet egress (SSM, ECR, packages) goes through NAT.
```

## Repository layout

| File | Purpose |
|---|---|
| `versions.tf` | Terraform + AWS provider constraints, provider config, default tags |
| `variables.tf` | Input variables with validation |
| `main.tf` | Data sources (AZs, AL2023 AMI, partition), subnet math, common tags |
| `network.tf` | VPC module: subnets, NAT, DNS, EKS subnet tags |
| `eks.tf` | EKS cluster, private endpoint, add-ons, node group, bastion access entry |
| `bastion.tf` | Bastion IAM role, security group, and instance (kubectl + awscli) |
| `outputs.tf` | Cluster info, kubectl command, bastion connection commands |
| `terraform.tfvars.example` | Copy to `terraform.tfvars` and edit |

---

## Prerequisites

You need the Terraform CLI, the AWS CLI with credentials, and — to use the bastion over
SSM — the Session Manager plugin. `kubectl` runs **on the bastion** (preinstalled), so
you don't strictly need it locally.

### 1. An AWS account with credentials

An IAM user or role that can create EC2, VPC, EKS, IAM, and CloudWatch resources
(`AdministratorAccess` is simplest for a personal lab). Configure and verify:

```bash
aws configure
aws sts get-caller-identity      # should print your account + identity
```

> The identity you run Terraform with is automatically granted cluster-admin (via an EKS
> access entry), so use the same credentials consistently.

### 2. Install Terraform (>= 1.5.7)

- **macOS:** `brew tap hashicorp/tap && brew install hashicorp/tap/terraform`
- **Windows:** `winget install HashiCorp.Terraform`
- **Linux / manual:** see [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install)

```bash
terraform version      # v1.5.7 or newer
```

### 3. Install the AWS CLI (v2)

- **macOS:** `brew install awscli`
- **Windows:** `winget install Amazon.AWSCLI`
- **Linux:** see the [AWS CLI install guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)

### 4. Install the SSM Session Manager plugin (to reach the bastion via CLI)

Follow the [Session Manager plugin install guide](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html),
or on macOS: `brew install --cask session-manager-plugin`. (Not needed if you use the
AWS console's browser shell.)

---

## Deploy

Run everything from the **project root** (the folder with the `.tf` files).

```bash
git clone https://github.com/jaron360/AWS-WAF-Lab.git
cd AWS-WAF-Lab

cp terraform.tfvars.example terraform.tfvars   # optional: edit region, sizes, etc.

terraform init      # downloads the AWS/EKS/VPC modules and providers
terraform plan      # previews ~69 resources
terraform apply     # type "yes"  (or: terraform apply -auto-approve)
```

`apply` takes roughly 15 minutes — the EKS control plane and node group are the slow
parts. The bastion is built last, after the cluster is live, so its preinstalled
kubeconfig points at a ready cluster.

---

## Connect to the cluster

The API endpoint is private, so you administer the cluster **from the bastion**, which is
inside the VPC. The bastion has no public IP and no inbound rules; Session Manager reaches
it through the AWS API, and its agent connects out through the NAT gateway.

Use the same AWS credentials (account and profile) you deployed with. Session Manager
only sees instances in the account and region of your current credentials.

```bash
# Open a shell on the bastion
aws ssm start-session --target "$(terraform output -raw bastion_instance_id)" --region "$(terraform output -raw region)"
# ...or just:  $(terraform output -raw bastion_ssm_command)
```

Or use the browser: **EC2 console → select the bastion → Connect → Session Manager**.

Once on the bastion, `kubectl` is already configured:

```bash
kubectl get nodes          # the 2 t3.medium nodes, Ready
kubectl get pods -A        # core add-ons: coredns, kube-proxy, vpc-cni, pod-identity
```

> SSM needs the agent to register after boot (~1-2 minutes) before `start-session` works.

### Run a sample workload

From the bastion:

```bash
kubectl create deployment hello --image=nginx --replicas=2
kubectl expose deployment hello --port=80 --type=ClusterIP
kubectl get pods -o wide        # watch them schedule across both nodes
```

---

## Configuration

| Variable | Default | Notes |
|---|---|---|
| `region` | `us-east-1` | Deployment region |
| `name` | `eks-homelab` | Name prefix for all resources |
| `vpc_cidr` | `10.20.0.0/16` | VPC address space |
| `single_nat_gateway` | true | One NAT GW to save cost; false = one per AZ |
| `kubernetes_version` | `1.34` | EKS Kubernetes minor version |
| `cluster_endpoint_public_access` | false | Keep false for a private cluster; true exposes the API publicly |
| `cluster_endpoint_public_access_cidrs` | `["0.0.0.0/0"]` | Only used if public access is enabled; restrict to your IP |
| `node_instance_type` | `t3.medium` | Worker node instance type |
| `node_min_size` / `node_desired_size` / `node_max_size` | 1 / 2 / 3 | Node group scaling |
| `node_disk_size` | 20 | Root EBS volume per node (GiB) |
| `bastion_instance_type` | `t3.micro` | Bastion instance size |

---

## Security posture

What protects this setup:

- **Private API endpoint.** The Kubernetes control plane is not reachable from the internet; only hosts inside the VPC (the bastion, the nodes) can reach it.
- **Nodes in private subnets** with no public IPs; outbound only, via NAT.
- **Private bastion reached only through SSM** — no public IP, no inbound ports, no SSH key, and every session is logged.
- **EKS access entries** (API auth mode) grant admin to your Terraform identity and the bastion role — no shared `aws-auth` ConfigMap to mismanage.
- **IMDSv2 required** on the bastion and nodes; **encrypted** EBS volumes everywhere.
- **Least-privilege bastion IAM** — only `AmazonSSMManagedInstanceCore` plus `eks:DescribeCluster`; Kubernetes authorization comes from the access entry, not broad IAM.

Known gaps (fine for a lab, revisit for production):

- No VPC endpoints for SSM/ECR/S3/STS — the bastion and nodes reach AWS over NAT. Adding endpoints removes the dependency on NAT and reduces NAT cost.
- No cluster logging/GuardDuty/Network Policy enabled by default.

---

## Cost

Not free. Rough on-demand estimate (us-east-1):

| Resource | Approx. cost |
|---|---|
| EKS control plane | ~$0.10/hour (~$73/month) |
| NAT Gateway | ~$32/month + data processing |
| 2× t3.medium nodes | ~$60/month on-demand |
| Bastion t3.micro | free-tier eligible, else a few $/month |
| EBS volumes | a few $/month |

**Run `terraform destroy` when you're done** — the control plane and NAT bill by the hour.

---

## Tear down

```bash
terraform destroy
```

Run from the project root. Removes the cluster, node group, bastion, NAT, and VPC.

---

## Troubleshooting

- **`VpcLimitExceeded` on apply.** The region is at its VPC quota (default 5). Remove an unused VPC, request a quota increase, or switch region (`-var="region=us-east-2"`).
- **`terraform destroy` says "Nothing to destroy" but resources exist.** You're running it from the wrong directory. Run Terraform from the project root where `terraform.tfstate` lives.
- **`kubectl` on the bastion says "couldn't get current server API group list" / timeout.** Give the node group a couple of minutes, and confirm you're on the bastion (the API is private — it won't work from your laptop). Re-run `aws eks update-kubeconfig --region <region> --name <name>` if needed.
- **`aws ssm start-session` fails with TargetNotConnected.** The SSM agent hasn't registered yet (~1-2 min after boot), or the bastion lost egress. Wait and retry. Also confirm your CLI credentials are for the account you deployed into (`aws sts get-caller-identity`); Session Manager can't see instances in other accounts.
- **Instances with public IPs can't reach the internet even though routes look right.** Check VPC Block Public Access: `aws ec2 describe-vpc-block-public-access-options`. In `block-ingress` mode, AWS drops traffic through the internet gateway except from NAT gateways. That's why the bastion lives in a private subnet and goes out through NAT.
- **Nodes stuck `NotReady` / never join.** Usually NAT egress — nodes must reach the EKS and ECR endpoints. Confirm the NAT gateway and private route table exist.
