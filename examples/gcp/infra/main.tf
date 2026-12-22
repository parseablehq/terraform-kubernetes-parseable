module "gcp_infrastructure" {
  # Registry: source = "parseablehq/parseable/kubernetes//modules/gcp-infrastructure"
  # Registry: version = "~> 0.1.0"
  source = "../../../modules/gcp-infrastructure"

  project_id              = var.project_id
  region                  = var.region
  zone                    = var.zone
  name                    = var.name
  kubernetes_version      = var.kubernetes_version
  network                 = var.network
  master_authorized_cidrs = var.master_authorized_cidrs
  node_groups             = var.node_groups
  bucket_name             = var.bucket_name
  labels                  = var.labels
}
