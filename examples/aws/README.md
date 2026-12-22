# AWS EKS example

This example creates EKS Cluster and S3 bucket infra requried for parseable, then installs Enterprise distributed Parseable. The sample has two workers: one for ingestor and one shared by querier, Prism.

**Testing only:** The public Parseable endpoints use HTTP without TLS, so credentials and ingestion traffic are not encrypted on that connection. The S3 data bucket has no versioning or backup configured. Add HTTPS and a data recovery policy before production use.

Run these commands from the repository root.

## Before you start

- Install Terraform 1.11 or later and the AWS CLI. Sign in with an admin IAM role or user allowed to create these resources. Use the same identity for both steps.
- Check `aws sts get-caller-identity` before applying: the ARN should identify your admin role or user, not `:root`. If it shows `:root`, switch to your admin identity first. AWS root credentials are for account setup, for deployment create identity.
- Get your public IP with `curl https://checkip.amazonaws.com`. The EKS API CIDR in Step 1 limits Kubernetes access.

If your organization uses IAM Identity Center, select its admin role with a named AWS CLI profile:

```bash
aws configure sso --profile parseable-admin
aws sso login --profile parseable-admin
export AWS_PROFILE=parseable-admin
```

Keep that profile active for both Terraform steps. If you already have a working admin profile, use it instead. No need to set up SSO again.

## Step 1: Create infrastructure

```bash
cp examples/aws/infra/terraform.tfvars.example examples/aws/infra/terraform.tfvars
# Edit examples/aws/infra/terraform.tfvars.

terraform -chdir=examples/aws/infra init
terraform -chdir=examples/aws/infra plan
terraform -chdir=examples/aws/infra apply
```

In `terraform.tfvars`, set a unique `s3_bucket_name` and your public IP as `cluster_endpoint_public_access_cidrs = ["YOUR_IP/32"]`. Change the region, network, or worker sizes if needed. The sample has two `t3.large` workers with 50 GiB node disks.

Step 1 (`infra/`) creates:

- **Network:** One VPC with two public and two private subnets across two availability zones. An internet gateway gives the public subnets internet access, one NAT gateway lets private workers download images without public IPs. The public subnets are ready for the load balancer created in Step 2.
- **EKS cluster and workers:** Two managed node groups, with one worker in each. The ingestor group hosts ingestor pods; the query group hosts querier and Prism. Kubernetes system pods can run on these workers too.
- **EKS add-ons and permissions:** Kubernetes networking, DNS, and the EBS CSI driver. An IAM role lets the driver create EBS volumes for Parseable's PVCs.
- **Parseable data bucket:** One private, encrypted S3 bucket, plus a bucket-scoped IAM policy and role so Parseable can use it without S3 access keys.

Step 2 reads the EKS cluster, S3 bucket, and IAM role details from the infra state, then installs Parseable into that cluster.

## Step 2: Install Parseable

```bash
cp examples/aws/app/terraform.tfvars.example examples/aws/app/terraform.tfvars
openssl rand -hex 8
# Set parseable_password, cluster_secret, and traefik_allowed_cidrs in examples/aws/app/terraform.tfvars.

terraform -chdir=examples/aws/app init
terraform -chdir=examples/aws/app plan
terraform -chdir=examples/aws/app apply
```

Use your public IP with `/32` for `traefik_allowed_cidrs`. To allow traffic from any IP for testing, set `traefik_allowed_cidrs = ["0.0.0.0/0"]` in `app/terraform.tfvars`. Parseable authentication is still required. This setting controls access to the Parseable ports; the EKS API CIDR in Step 1 is separate. Keep `cluster_secret` stable. By default, the app reads `infra/terraform.tfstate` and connects with `aws eks get-token`; Terraform does not need kubeconfig.
When changing Parseable credentials, set `parseable_env_revision = 2` in `app/terraform.tfvars` before applying. Increase it for each later change so Terraform updates the Secret and restarts the pods.

Step 2 (`app/`) creates:

- **Kubernetes namespace and Secret:** A `parseable` namespace and a Secret for the admin credentials and cluster secret. A service account connects Parseable to the S3 IAM role from Step 1.
- **Parseable Helm release:** Two ingestor pods, one querier, and one Prism. Ingestors use the ingestor worker; querier and Prism use the query worker.
- **StorageClass and PVCs:** A `parseable-gp3` StorageClass provisions EBS volumes. Each ingestor gets 5 GiB of staging storage; querier gets 15 GiB for hot tier; Prism gets 5 GiB for cache.
- **Traefik and a public load balancer:** One entry point for Parseable. Port 8000 goes to Prism; port 8001 goes to the ingestors.

## Step 3: Check the install

```bash
terraform -chdir=examples/aws/app output prism_endpoint
terraform -chdir=examples/aws/app output ingestor_endpoint
```

Both endpoints use the same load balancer hostname with different ports. If the hostname is still pending, run `terraform -chdir=examples/aws/app apply -refresh-only` after the LoadBalancer is ready.

For `kubectl` inspection, update kubeconfig yourself:

```bash
aws eks update-kubeconfig --region ap-south-1 --name parseable-eks
kubectl get pods,pvc,svc -n parseable
```

Change the region and cluster name if you changed the example values. This kubeconfig step is only for `kubectl`.

## If you want to use the published modules

Copy `infra/` and `app/` into your Terraform repository. Replace their local module sources:

```hcl
# infra/main.tf
source  = "parseablehq/parseable/kubernetes//modules/aws-infrastructure"
version = "~> 0.1.0"

# app/main.tf
source  = "parseablehq/parseable/kubernetes"
version = "~> 0.1.0"
```

## Store Terraform state in S3

By default, `infra/` and `app/` each keep their state locally. To share state, first create a private S3 bucket for Terraform state. This bucket is separate from the Parseable data bucket created by `infra/`. Allow your AWS identity to read and write state and lock files in it; enable bucket versioning for recovery. See the [S3 backend documentation](https://developer.hashicorp.com/terraform/language/backend/s3).

1. In `examples/aws/infra/versions.tf`, add this **inside the existing `terraform` block**. `bucket` is the existing state bucket; `key` is the object's path inside it:

   ```hcl
   backend "s3" {
     bucket       = "my-terraform-state-bucket"
     key          = "parseable/aws/infra/terraform.tfstate"
     region       = "ap-south-1"
     use_lockfile = true
   }
   ```

2. In `examples/aws/app/versions.tf`, replace the local `data "terraform_remote_state" "infra"` block with:

   ```hcl
   data "terraform_remote_state" "infra" {
     backend = "s3"
     config = {
       bucket = "my-terraform-state-bucket"
       key    = "parseable/aws/infra/terraform.tfstate"
       region = "ap-south-1"
     }
   }
   ```

   The bucket, key, and region must match Step 1 exactly. This block **reads infra outputs**; it does not choose where app state is saved. Leave the `locals` and provider blocks below it as they are.

3. In the **existing `terraform` block** in `examples/aws/app/versions.tf`, add a backend for app state. The bucket may be the same, but the key must be different:

   ```hcl
   backend "s3" {
     bucket       = "my-terraform-state-bucket"
     key          = "parseable/aws/app/terraform.tfstate"
     region       = "ap-south-1"
     use_lockfile = true
   }
   ```

## Remove the example

Destroy the app first, while EKS still exists. Then destroy infrastructure. S3 must be empty before Terraform can delete its bucket.

```bash
terraform -chdir=examples/aws/app destroy
terraform -chdir=examples/aws/infra destroy
```

## Architecture

```mermaid
flowchart LR
    User["Browser or ingest client"] --> LB["Public Traefik LoadBalancer"]
    LB -->|8000| Prism
    LB -->|8001| Ingestor["Ingestor on ingestor worker"]
    subgraph QueryWorker["Query worker"]
        Prism["Prism UI"]
        Querier["Querier"]
    end
    Prism --- Querier
    Querier --> S3["Private S3 bucket"]
    Ingestor --> S3
    EBS["EBS volumes"] --- Querier
    EBS --- Prism
    EBS --- Ingestor
```
