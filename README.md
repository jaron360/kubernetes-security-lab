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
