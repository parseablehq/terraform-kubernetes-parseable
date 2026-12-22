# Google Cloud GKE example

This example creates a GKE cluster and Cloud Storage bucket for Parseable, then installs Enterprise distributed Parseable. It uses two workers: one for ingestor and one shared by querier and Prism.

**Testing only:** The public Parseable endpoints use HTTP without TLS, so credentials and ingestion traffic are not encrypted on that connection. The Cloud Storage data bucket has no versioning or backup configured. Add HTTPS and a data recovery policy before production use.

Run these commands from the repository root.

## Before you start

- Install Terraform 1.11 or later, the Google Cloud CLI, and `gke-gcloud-auth-plugin`.
- Use an existing Google Cloud project with billing enabled and an identity allowed to create these resources. Sign in for Terraform with:

  ```bash
  gcloud auth application-default login
  ```

- Get your public IP with `curl https://checkip.amazonaws.com`. Step 1 uses it to limit access to the Kubernetes API.

## Step 1: Create infrastructure

```bash
cp examples/gcp/infra/terraform.tfvars.example examples/gcp/infra/terraform.tfvars
# Edit examples/gcp/infra/terraform.tfvars.

terraform -chdir=examples/gcp/infra init
terraform -chdir=examples/gcp/infra plan
terraform -chdir=examples/gcp/infra apply
```

In `terraform.tfvars`, set `project_id`, a unique `bucket_name`, and your public IP as `master_authorized_cidrs = ["YOUR_IP/32"]`. Change the region, zone, network, or worker sizes if needed. The sample has two `e2-standard-2` workers with 50 GiB node disks.

Step 1 (`infra/`) creates:

- **Project APIs:** Enables Compute, GKE, IAM, and Cloud Storage APIs in your existing project.
- **Network:** One VPC and subnet for the cluster, with address ranges for nodes, pods, and services. Cloud Router and NAT let private workers download images without public IPs.
- **GKE cluster and workers:** Two node pools, with one worker in each. The ingestor pool hosts ingestor; the query pool hosts querier and Prism. The cluster enables the persistent disk CSI driver.
- **Parseable data bucket and access:** One private Cloud Storage bucket, plus a service account and JSON key so Parseable can use that bucket.

Step 2 reads the GKE cluster, Cloud Storage bucket, and service account key from the infra state, then installs Parseable into that cluster.

## Step 2: Install Parseable

```bash
cp examples/gcp/app/terraform.tfvars.example examples/gcp/app/terraform.tfvars
openssl rand -hex 8
# Set parseable_password, cluster_secret, and traefik_allowed_cidrs in examples/gcp/app/terraform.tfvars.

terraform -chdir=examples/gcp/app init
terraform -chdir=examples/gcp/app plan
terraform -chdir=examples/gcp/app apply
```

Use your public IP with `/32` for `traefik_allowed_cidrs`. To allow traffic from any IP for testing, set `traefik_allowed_cidrs = ["0.0.0.0/0"]` in `app/terraform.tfvars`. Parseable authentication is still required. This setting controls access to the Parseable ports; the GKE API access range in Step 1 is separate. Keep `cluster_secret` stable. The app reads the infra state for cluster details and connects through `gke-gcloud-auth-plugin` without a kubeconfig file.

If you change the Parseable password, set `parseable_env_revision = 2` in `app/terraform.tfvars` and apply again. Increase it for each later change so Terraform updates the Secret and restarts the pods.

Step 2 (`app/`) creates:

- **Kubernetes namespace and Secrets:** A `parseable` namespace, a Secret for the admin credentials and cluster secret, and a mounted Secret with the Cloud Storage JSON key.
- **Parseable Helm release:** One Enterprise ingestor, one querier, and one Prism. Each runs on the node pool assigned in Step 1.
- **PVCs:** GKE's `standard-rwo` StorageClass provisions disks: 5 GiB for ingestor staging, 15 GiB for querier hot tier, and 5 GiB for Prism cache.
- **Traefik and a public load balancer:** One entry point for Parseable. Port 8000 goes to Prism; port 8001 goes to the ingestor.

The JSON key passes through both Terraform states. Protect both state files. Organizations that block service account key creation cannot use this example as written.

## Step 3: Check the install

```bash
terraform -chdir=examples/gcp/app output prism_endpoint
terraform -chdir=examples/gcp/app output ingestor_endpoint
```

Both endpoints use the same load balancer address with different ports. To inspect the pods with `kubectl`, fetch cluster credentials:

```bash
gcloud container clusters get-credentials parseable-gke --zone asia-south1-a --project <project-id>
kubectl get pods,pvc,svc -n parseable
```

Change the cluster name and zone if you changed the example values. This credential step is only for `kubectl`.

## If you want to use the published modules

Copy `infra/` and `app/` into your Terraform repository. Replace their local module sources:

```hcl
# infra/main.tf
source  = "parseablehq/parseable/kubernetes//modules/gcp-infrastructure"
version = "~> 0.1.0"

# app/main.tf
source  = "parseablehq/parseable/kubernetes"
version = "~> 0.1.0"
```

## Store Terraform state in Cloud Storage

By default, `infra/` and `app/` each keep their state locally. To share state, first create a private Cloud Storage bucket for Terraform state. This bucket is separate from the Parseable data bucket created by `infra/`. Give your authenticated identity access to the state bucket and enable object versioning for recovery. The examples below use the Application Default Credentials from **Before you start**. See the [GCS backend documentation](https://developer.hashicorp.com/terraform/language/backend/gcs).

1. In `examples/gcp/infra/versions.tf`, add this **inside the existing `terraform` block**. `bucket` is the existing state bucket; `prefix` is the path for infra state objects inside it:

   ```hcl
   backend "gcs" {
     bucket = "my-terraform-state-bucket"
     prefix = "parseable/gcp/infra"
   }
   ```

2. In `examples/gcp/app/versions.tf`, replace the local `data "terraform_remote_state" "infra"` block with:

   ```hcl
   data "terraform_remote_state" "infra" {
     backend = "gcs"
     config = {
       bucket = "my-terraform-state-bucket"
       prefix = "parseable/gcp/infra"
     }
   }
   ```

   The bucket and prefix must match Step 1 exactly. This block **reads infra outputs**; it does not choose where app state is saved. Leave the `locals` and provider blocks below it as they are.

3. In the **existing `terraform` block** in `examples/gcp/app/versions.tf`, add a backend for app state. The bucket may be the same, but the prefix must be different:

   ```hcl
   backend "gcs" {
     bucket = "my-terraform-state-bucket"
     prefix = "parseable/gcp/app"
   }
   ```

## Remove the example

Destroy the app first, while GKE still exists. Then destroy infrastructure. The bucket has `force_destroy = false`, so empty it before destroying infrastructure if it contains data.

```bash
terraform -chdir=examples/gcp/app destroy
terraform -chdir=examples/gcp/infra destroy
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
    Querier --> GCS["Private Cloud Storage bucket"]
    Ingestor --> GCS
    Disk["Persistent disks"] --- Querier
    Disk --- Prism
    Disk --- Ingestor
```
