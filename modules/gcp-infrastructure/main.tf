resource "google_project_service" "required" {
  for_each = toset([
    "compute.googleapis.com",
    "container.googleapis.com",
    "iam.googleapis.com",
    "storage.googleapis.com",
  ])

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

resource "google_compute_network" "parseable" {
  name                    = "${var.name}-vpc"
  project                 = var.project_id
  auto_create_subnetworks = false

  depends_on = [google_project_service.required]
}

resource "google_compute_subnetwork" "nodes" {
  name                     = "${var.name}-nodes"
  project                  = var.project_id
  region                   = var.region
  network                  = google_compute_network.parseable.id
  ip_cidr_range            = var.network.nodes_cidr
  private_ip_google_access = true

  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = var.network.pods_cidr
  }

  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = var.network.services_cidr
  }
}

# Private workers use Cloud NAT to pull images and reach public APIs.
resource "google_compute_router" "parseable" {
  name    = "${var.name}-router"
  project = var.project_id
  region  = var.region
  network = google_compute_network.parseable.id
}

resource "google_compute_router_nat" "parseable" {
  name                               = "${var.name}-nat"
  project                            = var.project_id
  region                             = var.region
  router                             = google_compute_router.parseable.name
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}

resource "google_service_account" "nodes" {
  project      = var.project_id
  account_id   = "${var.name}-nodes"
  display_name = "${var.name} GKE nodes"

  depends_on = [google_project_service.required]
}

resource "google_project_iam_member" "nodes" {
  project = var.project_id
  role    = "roles/container.defaultNodeServiceAccount"
  member  = "serviceAccount:${google_service_account.nodes.email}"
}

resource "google_container_cluster" "parseable" {
  name                     = var.name
  project                  = var.project_id
  location                 = var.zone
  min_master_version       = var.kubernetes_version
  network                  = google_compute_network.parseable.id
  subnetwork               = google_compute_subnetwork.nodes.id
  networking_mode          = "VPC_NATIVE"
  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = false
  resource_labels          = var.labels

  node_config {
    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
  }

  release_channel {
    channel = "REGULAR"
  }

  addons_config {
    gce_persistent_disk_csi_driver_config {
      enabled = true
    }
  }

  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }

  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = false
    master_ipv4_cidr_block  = var.network.master_cidr
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  master_authorized_networks_config {
    dynamic "cidr_blocks" {
      for_each = var.master_authorized_cidrs
      content {
        cidr_block   = cidr_blocks.value
        display_name = "terraform-client-${cidr_blocks.key}"
      }
    }
  }

  # GKE removes this temporary default pool after cluster creation.
  lifecycle {
    ignore_changes = [node_config]
  }

  depends_on = [google_compute_router_nat.parseable, google_project_iam_member.nodes]
}

resource "google_container_node_pool" "parseable" {
  for_each = {
    ingestor = var.node_groups.ingestor
    query    = var.node_groups.query
  }

  name       = each.key
  project    = var.project_id
  location   = var.zone
  cluster    = google_container_cluster.parseable.name
  node_count = each.value.count

  node_config {
    machine_type    = each.value.machine_type
    disk_size_gb    = each.value.disk_size
    disk_type       = "pd-balanced"
    service_account = google_service_account.nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
    labels          = { role = each.key }
    metadata        = { "disable-legacy-endpoints" = "true" }

    workload_metadata_config {
      mode = "GKE_METADATA"
    }
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  depends_on = [google_project_iam_member.nodes]
}

resource "google_storage_bucket" "parseable" {
  name                        = var.bucket_name
  project                     = var.project_id
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false
  labels                      = var.labels

  depends_on = [google_project_service.required]
}

# The current Parseable chart mounts a GCS JSON key Secret for gcs-store.
resource "google_service_account" "parseable" {
  project      = var.project_id
  account_id   = "${var.name}-data"
  display_name = "${var.name} Cloud Storage"

  depends_on = [google_project_service.required]
}

resource "google_storage_bucket_iam_member" "objects" {
  bucket = google_storage_bucket.parseable.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.parseable.email}"
}

resource "google_storage_bucket_iam_member" "bucket" {
  bucket = google_storage_bucket.parseable.name
  role   = "roles/storage.legacyBucketReader"
  member = "serviceAccount:${google_service_account.parseable.email}"
}

resource "google_service_account_key" "parseable" {
  service_account_id = google_service_account.parseable.name
}
