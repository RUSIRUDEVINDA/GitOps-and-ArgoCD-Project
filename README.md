<div align="center">

# GitOps Demo: EKS, ArgoCD, Terraform and CircleCI

**A complete GitOps pipeline that takes a React app from `git push` to a running deployment on Amazon EKS, with no manual deploy step.**

![Terraform](https://img.shields.io/badge/Terraform-7B42BC?style=for-the-badge&logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-232F3E?style=for-the-badge&logo=amazonaws&logoColor=white)
![Amazon EKS](https://img.shields.io/badge/Amazon_EKS-FF9900?style=for-the-badge&logo=amazoneks&logoColor=white)
![Kubernetes](https://img.shields.io/badge/Kubernetes-326CE5?style=for-the-badge&logo=kubernetes&logoColor=white)
![Argo CD](https://img.shields.io/badge/Argo_CD-EF7B4D?style=for-the-badge&logo=argo&logoColor=white)
![CircleCI](https://img.shields.io/badge/CircleCI-343434?style=for-the-badge&logo=circleci&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-2496ED?style=for-the-badge&logo=docker&logoColor=white)
![React](https://img.shields.io/badge/React-20232A?style=for-the-badge&logo=react&logoColor=61DAFB)
![Node.js](https://img.shields.io/badge/Node.js-339933?style=for-the-badge&logo=nodedotjs&logoColor=white)
![NGINX](https://img.shields.io/badge/NGINX-009639?style=for-the-badge&logo=nginx&logoColor=white)
![Bootstrap](https://img.shields.io/badge/Bootstrap-7952B3?style=for-the-badge&logo=bootstrap&logoColor=white)
![GitHub](https://img.shields.io/badge/GitHub-181717?style=for-the-badge&logo=github&logoColor=white)

</div>

---

## Table of contents

- [Overview](#overview)
- [Architecture](#architecture)
- [How the pipeline works](#how-the-pipeline-works)
- [Tech stack](#tech-stack)
- [Repository structure](#repository-structure)
- [Prerequisites](#prerequisites)
- [Getting started](#getting-started)
- [Verifying the deployment](#verifying-the-deployment)
- [Cleaning up](#cleaning-up)
- [Troubleshooting](#troubleshooting)
- [Security notes](#security-notes)
- [Acknowledgements](#acknowledgements)

---

## Overview

This project demonstrates the **GitOps** model end to end:

- **Git is the single source of truth.** What is in the repository is what runs in the cluster.
- **CI builds, CD deploys.** CircleCI builds and publishes a container image, then records the new image tag in Git. ArgoCD notices the change and rolls it out. Nobody runs `kubectl apply` for a release.
- **Infrastructure is code.** The VPC, NAT gateways, IAM roles, EKS cluster and node group are all defined in Terraform, with remote state in S3.

The sample workload is a small React **ToDo** application served by NGINX.

## Architecture

```mermaid
flowchart LR
    Dev([Developer]) -- git push --> GH[(GitHub<br/>monorepo)]
    GH -- webhook --> CI[CircleCI]

    subgraph Pipeline [CircleCI workflow]
        direction TB
        B[build_and_push<br/>docker build + push] --> U[Update_manifest<br/>commit new image tag]
    end

    CI --> Pipeline
    B -- push image --> DH[(Docker Hub)]
    U -- commit tag, skip ci --> GH

    subgraph AWS [AWS - ap-southeast-2]
        direction TB
        subgraph EKS [Amazon EKS cluster]
            Argo[ArgoCD] -- sync --> App[myapp pods x2]
        end
        LB[Classic Load Balancer] --> App
    end

    GH -- polls kube-manifest/manifest --> Argo
    DH -- image pull --> App
    User([User]) -- HTTP :80 --> LB
```

**Infrastructure layout (provisioned by Terraform):**

```text
VPC 10.0.0.0/16
├── Public subnet 1  10.0.1.0/24  (AZ a)  ── NAT Gateway 1
├── Public subnet 2  10.0.2.0/24  (AZ b)  ── NAT Gateway 2
├── Private subnet 3 10.0.3.0/24  (AZ a)  ── EKS worker node
└── Private subnet 4 10.0.4.0/24  (AZ b)  ── EKS worker node
```

## How the pipeline works

1. A developer pushes a change to `main`.
2. CircleCI runs the `GitOpsflow` workflow from [`.circleci/config.yml`](.circleci/config.yml):
   - **`build_and_push`** builds the Docker image from `app-code/` and pushes it to Docker Hub, tagged `build-<short-commit-sha>`.
   - **`Update_manifest`** (runs after the build succeeds) edits the image tag in [`kube-manifest/manifest/deployment.yaml`](kube-manifest/manifest/deployment.yaml) and commits it back to the repo.
3. ArgoCD detects the new commit, compares it with the cluster and syncs the difference (`automated`, `prune`, `selfHeal`).
4. Kubernetes performs a rolling update and the new version goes live.

Design decisions worth knowing:

| Decision | Reason |
|---|---|
| Image tag is the **commit SHA** | Both jobs derive the same tag from the same commit. An earlier job-number approach drifted after reruns and pointed the manifest at an image that was never pushed. |
| Bot commit message ends in **`[skip ci]`** | Prevents the manifest commit from triggering another pipeline run in an endless loop. |
| Secrets are **CircleCI environment variables** | Nothing sensitive is committed to the repository. |
| **S3 native state locking** (`use_lockfile`) | Replaces the deprecated DynamoDB lock table. Requires Terraform 1.10 or newer. |

## Tech stack

| Area | Technology |
|---|---|
| Cloud | AWS: EKS, VPC, NAT Gateway, EC2, IAM, Elastic Load Balancing, S3 |
| Infrastructure as Code | Terraform (AWS provider 6.x), S3 remote state |
| Containers | Docker (multi-stage build), Docker Hub |
| Orchestration | Kubernetes 1.36 on Amazon EKS, Amazon Linux 2023 nodes |
| Continuous integration | CircleCI |
| Continuous delivery | Argo CD |
| Application | React 18, React Bootstrap, built with Node 18, served by NGINX |
| Source control | GitHub (monorepo) |

## Repository structure

```text
.
├── .circleci/
│   └── config.yml            # CI pipeline: build, push, update manifest
├── app-code/                 # React ToDo application + Dockerfile
│   ├── src/
│   ├── public/
│   └── Dockerfile            # Node 18 build stage, NGINX runtime stage
├── app-infra/                # Terraform
│   ├── todo-app/             # Root module: backend, provider, variables, tfvars
│   └── modules/
│       ├── vpc/              # VPC, subnets, internet gateway, route tables
│       ├── nat-gw/           # Elastic IPs, NAT gateways, private routing
│       ├── iam/              # Cluster and node group roles and policies
│       ├── eks/              # EKS control plane
│       └── node-group/       # Managed node group (2 x t3.small)
└── kube-manifest/            # What ArgoCD deploys
    ├── argocd-app.yaml       # ArgoCD Application definition
    └── manifest/
        ├── deployment.yaml   # 2 replicas; image tag updated by CI
        └── service.yaml      # Service type LoadBalancer on port 80
```

## Prerequisites

| Tool or account | Notes |
|---|---|
| AWS account and an IAM user for Terraform | The region must be permitted by any organization SCPs. See [Troubleshooting](#troubleshooting). |
| [Terraform](https://developer.hashicorp.com/terraform/install) **1.10 or newer** | Needed for S3 native locking |
| [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) | Run `aws sts get-caller-identity` to confirm credentials |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | |
| S3 bucket for Terraform state | Created beforehand, in the same region as the backend setting |
| GitHub repository | Fork or clone this one |
| [CircleCI](https://circleci.com) project connected to the repo | |
| [Docker Hub](https://hub.docker.com) account | With an access token |

## Getting started

### 1. Configure and provision the infrastructure

Edit [`app-infra/todo-app/backend.tf`](app-infra/todo-app/backend.tf) to use your own state bucket:

```hcl
terraform {
  backend "s3" {
    bucket       = "<your-state-bucket>"
    key          = "backend/ToDo-App.tfstate"
    region       = "ap-southeast-2"   # must match the bucket's region
    encrypt      = true
    use_lockfile = true               # native S3 locking, Terraform >= 1.10
  }
}
```

Review [`terraform.tfvars`](app-infra/todo-app/terraform.tfvars):

```hcl
REGION        = "ap-southeast-2"
EKS_VERSION   = "1.36"
PROJECT_NAME  = "ToDo-App"
VPC_CIDR      = "10.0.0.0/16"
PUB_SUB1_CIDR = "10.0.1.0/24"
PUB_SUB2_CIDR = "10.0.2.0/24"
PRI_SUB3_CIDR = "10.0.3.0/24"
PRI_SUB4_CIDR = "10.0.4.0/24"
```

> `REGION` is validated in [`variables.tf`](app-infra/todo-app/variables.tf) and only accepts `ap-southeast-2`, because that is the only region the author's SCP allows. Edit the validation block to use a different region.

Then provision:

```bash
cd app-infra/todo-app
terraform init
terraform plan -out=tfplan
terraform apply tfplan          # EKS takes roughly 10-15 minutes
```

Check which Kubernetes versions your region supports first (a hard-coded unsupported version fails the apply):

```bash
aws eks describe-cluster-versions --region ap-southeast-2 \
  --query 'clusterVersions[].[clusterVersion,versionStatus]' --output text
```

### 2. Connect kubectl to the cluster

```bash
aws eks update-kubeconfig --region ap-southeast-2 --name ToDo-App
kubectl get nodes               # expect 2 nodes in Ready state
```

### 3. Install Argo CD

```bash
kubectl create namespace argocd
kubectl apply -n argocd --server-side \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl get pods -n argocd -w   # wait until all pods are Running
```

Open the UI through a port-forward and log in as `admin`:

```bash
kubectl port-forward svc/argocd-server -n argocd 8443:443
# then browse to https://localhost:8443 (accept the self-signed certificate)

# initial admin password
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath="{.data.password}" | base64 -d
```

On PowerShell, decode with
`[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($p))`.
Change the password after the first login and delete the initial secret.

### 4. Configure CircleCI

1. In CircleCI, create a project for this repository (config path: `.circleci/config.yml`).
2. Under **Project Settings, Environment Variables**, add:

   | Variable | Value |
   |---|---|
   | `DOCKER_USERNAME` | Your Docker Hub username |
   | `DOCKER_PASSWORD` | Docker Hub **access token** with **Read & Write** scope |
   | `GITHUB_PERSONAL_TOKEN` | GitHub fine-grained token for this repo with **Contents: Read and write** |

3. Update the image name in [`deployment.yaml`](kube-manifest/manifest/deployment.yaml) and the repository URL in [`.circleci/config.yml`](.circleci/config.yml) to match your accounts.

### 5. Create the Argo CD application

```bash
kubectl apply -f kube-manifest/argocd-app.yaml
```

The [Application](kube-manifest/argocd-app.yaml) watches `kube-manifest/manifest` on `main` and deploys it into the `myapp` namespace with automated sync.

| Field | Purpose |
|---|---|
| `source.repoURL`, `path` | Which Git repo and folder to deploy |
| `destination.server` | `https://kubernetes.default.svc`, the cluster Argo CD runs in |
| `CreateNamespace=true` | Creates `myapp` if it does not exist |
| `selfHeal: true` | Reverts manual changes made directly in the cluster |
| `prune: true` | Deletes cluster resources that were removed from Git |

## Verifying the deployment

```bash
kubectl get application todo-app -n argocd      # Synced / Healthy
kubectl get pods -n myapp                       # 2 pods Running
kubectl get svc myapp-service -n myapp          # note the EXTERNAL-IP hostname
```

Open the hostname **over `http://`** (the load balancer only listens on port 80):

```text
http://<EXTERNAL-IP hostname>
```

Watch logs live:

```bash
kubectl logs -f -l app=myapp -n myapp --prefix
```

To see GitOps in action, change the heading in `app-code/src/App.js` and push. The pipeline runs, the manifest tag changes, and Argo CD rolls out the new pods without any manual step.

## Cleaning up

EKS, NAT gateways and load balancers are billed by the hour. Remove everything when you are finished.

```bash
# 1. Delete the Argo CD app first so the load balancer it created is removed.
#    Terraform does not know about that load balancer, and a leftover one
#    blocks terraform destroy.
kubectl delete -f kube-manifest/argocd-app.yaml

# 2. Destroy the infrastructure
cd app-infra/todo-app
terraform destroy
```

The S3 state bucket is not managed by this project and is not deleted.

## Troubleshooting

Problems hit while building this project, and how they were resolved:

| Symptom | Cause | Fix |
|---|---|---|
| `terraform init`: `301`, requested bucket from us-east-1, actual location ap-southeast-2 | Backend `region` differs from the bucket's region | Set the backend `region` to the bucket's region |
| `explicit deny in a service control policy` on `ec2:DescribeAvailabilityZones` | An organization SCP restricts allowed regions | Deploy in an allowed region, or change the SCP in the management account |
| `unsupported Kubernetes version 1.27` | That version is no longer offered by EKS | Pick a supported version (see the `describe-cluster-versions` command above) |
| `dynamodb_table` deprecation warning | DynamoDB locking is deprecated in the S3 backend | Use `use_lockfile = true` |
| `kubectl` returns an HTML error page, or connects to `localhost:8080` | No kubeconfig context is set | `aws eks update-kubeconfig ...` |
| `Variable names must not start with GITHUB_` | Added in GitHub's settings instead of CircleCI | Add the variable under CircleCI project settings |
| `unauthorized: access token has insufficient scopes` | Docker Hub token is read-only | Create a token with **Read & Write** permission |
| Pods in `ImagePullBackOff`, `not found` | Manifest references an image tag that was never pushed | Tag images with the commit SHA (already implemented) |
| Load balancer URL times out in the browser | The bare hostname makes the browser try HTTPS on port 443 | Type the full `http://` address |
| Port-forward fails on 8080 | Another process (for example IIS) owns the port | Use a different local port such as `8443` |

## Security notes

- No credentials are stored in the repository. Tokens live in CircleCI environment variables.
- Use a fine-grained GitHub token limited to this repository (**Contents: Read and write** only) and a Docker Hub access token rather than your account password.
- Terraform state and plan files (`*.tfstate`, `tfplan`) and `.terraform/` are excluded through [`.gitignore`](.gitignore).
- The Kubernetes API endpoint of the cluster is public. Restrict it with `public_access_cidrs`, or make it private, for anything beyond a lab.
- Run `terraform plan` and review it before every `apply`.

## Acknowledgements

Based on the **10WeeksofCloudOps** GitOps project by [Piyush Sachdeva](https://github.com/piyushsachdeva), adapted and extended with a current EKS version, AWS provider 6.x, S3 native state locking, commit-SHA image tagging, a loop-safe CircleCI pipeline and a declarative Argo CD application.
