# Azure AKS example

This example creates an AKS cluster and Blob storage for Parseable, then installs Enterprise distributed Parseable. It uses two workers: one for ingestor and one shared by querier and Prism.

**Testing only:** The public Parseable endpoints use HTTP without TLS, so credentials and ingestion traffic are not encrypted on that connection. Blob soft delete and backup are not configured for Parseable data. Add HTTPS and a data recovery policy before production use.

Run these commands from the repository root.

## Before you start

- Install Terraform 1.11 or later and the Azure CLI. Sign in with an Azure identity that can create these resources:

  ```bash
  az login
  az account set --subscription <subscription-id>
  ```

- Get your public IP with `curl https://checkip.amazonaws.com`. Step 1 uses it to limit access to the Kubernetes API.

## Step 1: Create infrastructure

```bash
cp examples/azure/infra/terraform.tfvars.example examples/azure/infra/terraform.tfvars
# Edit examples/azure/infra/terraform.tfvars.

terraform -chdir=examples/azure/infra init
terraform -chdir=examples/azure/infra plan
terraform -chdir=examples/azure/infra apply
```

In `terraform.tfvars`, set `subscription_id`, a unique `storage_account_name`, and your public IP as `api_server_authorized_ip_ranges = ["YOUR_IP/32"]`. Change the location, network, or worker sizes if needed. The sample has two `Standard_D2s_v5` workers with 50 GiB node disks.

Step 1 (`infra/`) creates:

- **Resource group:** Holds this example's Azure resources.
- **Network and AKS identity:** One virtual network and a subnet for worker nodes. AKS gets an identity with permission to manage that subnet. Its managed Load Balancer gives workers outbound internet access, so this example creates no separate NAT Gateway or Internet Gateway.
- **AKS cluster and workers:** Two node pools, with one worker in each. The ingestor pool hosts ingestor; the query pool hosts querier and Prism and also serves as AKS's system pool.
- **Parseable data storage:** One Storage Account and a private Blob container. The app uses the account's access key to store Parseable data there.

Step 2 reads the AKS cluster and Blob storage details from the infra state, then installs Parseable into that cluster.

## Step 2: Install Parseable

```bash
cp examples/azure/app/terraform.tfvars.example examples/azure/app/terraform.tfvars
openssl rand -hex 8
# Set parseable_password, cluster_secret, and traefik_allowed_cidrs in examples/azure/app/terraform.tfvars.

terraform -chdir=examples/azure/app init
terraform -chdir=examples/azure/app plan
terraform -chdir=examples/azure/app apply
```

Use your public IP with `/32` for `traefik_allowed_cidrs`. To allow traffic from any IP for testing, set `traefik_allowed_cidrs = ["0.0.0.0/0"]` in `app/terraform.tfvars`. Parseable authentication is still required. This setting controls access to the Parseable ports; the AKS API access range in Step 1 is separate. Keep `cluster_secret` stable. The app reads the infra state for cluster details and connects to AKS.

When Parseable credentials or the Blob key change, increase `parseable_env_revision` in `app/terraform.tfvars` and apply again. Terraform then updates the Secret and restarts the pods.

Step 2 (`app/`) creates:

- **Kubernetes namespace and Secret:** A `parseable` namespace and a Secret for the admin credentials, cluster secret, and Blob access key.
- **Parseable Helm release:** One Enterprise ingestor, one querier, and one Prism. Each runs on the node pool assigned in Step 1.
- **PVCs:** AKS's `managed-csi` StorageClass provisions disks: 5 GiB for ingestor staging, 15 GiB for querier hot tier, and 5 GiB for Prism cache.
- **Traefik and a public load balancer:** One entry point for Parseable. Port 8000 goes to Prism; port 8001 goes to the ingestor.

The Blob key passes through both Terraform states. Protect both state files.

## Step 3: Check the install

```bash
terraform -chdir=examples/azure/app output prism_endpoint
terraform -chdir=examples/azure/app output ingestor_endpoint
```

Both endpoints use the same load balancer address with different ports. To inspect the pods with `kubectl`, fetch cluster credentials:

```bash
az aks get-credentials --resource-group parseable-aks-rg --name parseable-aks
kubectl get pods,pvc,svc -n parseable
```

Change the resource group and cluster name if you changed `name`. This credential step is only for `kubectl`.

## If you want to use the published modules

Copy `infra/` and `app/` into your Terraform repository. Replace their local module sources:

```hcl
# infra/main.tf
source  = "parseablehq/parseable/kubernetes//modules/azure-infrastructure"
version = "~> 0.1.0"

# app/main.tf
source  = "parseablehq/parseable/kubernetes"
version = "~> 0.1.0"
```

## Store Terraform state in Azure Blob storage

By default, `infra/` and `app/` each keep their state locally. To share state, first create a private Storage Account and Blob container for Terraform state. These are separate from the Storage Account and container that `infra/` creates for Parseable data. The signed-in Azure identity needs `Storage Blob Data Contributor` on the state container. The examples below use the Azure CLI login from **Before you start**. See the [Azure backend documentation](https://developer.hashicorp.com/terraform/language/backend/azurerm).

1. In `examples/azure/infra/versions.tf`, add this **inside the existing `terraform` block**. `container_name` is the existing state container; `key` is the state blob's name inside it:

   ```hcl
   backend "azurerm" {
     storage_account_name = "mytfstateaccount"
     container_name       = "tfstate"
     key                  = "parseable/azure/infra.tfstate"
     use_cli              = true
     use_azuread_auth     = true
   }
   ```

2. In `examples/azure/app/versions.tf`, replace the local `data "terraform_remote_state" "infra"` block with:

   ```hcl
   data "terraform_remote_state" "infra" {
     backend = "azurerm"
     config = {
       storage_account_name = "mytfstateaccount"
       container_name       = "tfstate"
       key                  = "parseable/azure/infra.tfstate"
       use_cli              = true
       use_azuread_auth     = true
     }
   }
   ```

   The account, container, and key must match Step 1 exactly. This block **reads infra outputs**; it does not choose where app state is saved. Leave the `locals` and provider blocks below it as they are.

3. In the **existing `terraform` block** in `examples/azure/app/versions.tf`, add a backend for app state. The account and container may be the same, but the key must be different:

   ```hcl
   backend "azurerm" {
     storage_account_name = "mytfstateaccount"
     container_name       = "tfstate"
     key                  = "parseable/azure/app.tfstate"
     use_cli              = true
     use_azuread_auth     = true
   }
   ```

## Remove the example

Destroy the app first, while AKS still exists. Then destroy infrastructure. Remove any data from the Blob container before deleting the Storage Account if the provider blocks deletion.

```bash
terraform -chdir=examples/azure/app destroy
terraform -chdir=examples/azure/infra destroy
```

## Architecture

```mermaid
flowchart LR
    User["Browser or ingest client"] --> LB["Public Traefik LoadBalancer"]
    LB -->|8000| Prism
    LB -->|8001| Ingestor["Ingestor on ingestor worker"]
    subgraph QueryWorker["Query/system worker"]
        Prism["Prism UI"]
        Querier["Querier"]
    end
    Prism --- Querier
    Querier --> Blob["Private Blob container"]
    Ingestor --> Blob
    Disk["Managed disks"] --- Querier
    Disk --- Prism
    Disk --- Ingestor
```
