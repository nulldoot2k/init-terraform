#!/bin/bash

# GCP Module Templates - Full version for 4 modules: network, compute, storage, sql

create_network_module() {
    local MODULE_DIR="modules/network"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "google_compute_network" "main" {
  name                    = "${var.name}-vpc"
  auto_create_subnetworks = false
  project                 = var.project_id
}

resource "google_compute_subnetwork" "public" {
  count         = length(var.public_subnets)
  name          = "${var.name}-public-${count.index + 1}"
  ip_cidr_range = var.public_subnets[count.index].cidr
  region        = var.region
  network       = google_compute_network.main.id
  project       = var.project_id

  private_ip_google_access = true
}

resource "google_compute_firewall" "allow_internal" {
  name    = "${var.name}-allow-internal"
  network = google_compute_network.main.name
  project = var.project_id

  allow {
    protocol = "tcp"
    ports    = ["0-65535"]
  }
  allow {
    protocol = "udp"
    ports    = ["0-65535"]
  }
  allow {
    protocol = "icmp"
  }

  source_ranges = [for s in var.public_subnets : s.cidr]
}

resource "google_compute_firewall" "allow_ssh" {
  name    = "${var.name}-allow-ssh"
  network = google_compute_network.main.name
  project = var.project_id

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["ssh"]
}

resource "google_compute_firewall" "allow_http_https" {
  name    = "${var.name}-allow-web"
  network = google_compute_network.main.name
  project = var.project_id

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["web"]
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "project_id" { type = string }
variable "region" { type = string }
variable "public_subnets" {
  type = list(object({
    cidr = string
  }))
}
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "network_name" { value = google_compute_network.main.name }
output "subnet_ids"   { value = google_compute_subnetwork.public[*].id }
EOF
}

create_compute_module() {
    local MODULE_DIR="modules/compute"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "google_compute_instance" "this" {
  name         = var.name
  machine_type = var.machine_type
  zone         = var.zone
  project      = var.project_id

  boot_disk {
    initialize_params {
      image = var.image
      size  = var.disk_size
      type  = var.disk_type
    }
  }

  network_interface {
    subnetwork = var.subnetwork

    dynamic "access_config" {
      for_each = var.enable_public_ip ? [1] : []
      content {}
    }
  }

  tags   = var.tags
  labels = var.labels

  metadata_startup_script = var.startup_script

  service_account {
    email  = var.service_account_email
    scopes = var.service_account_scopes
  }
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "project_id" { type = string }
variable "zone" { type = string }
variable "machine_type" { type = string default = "e2-micro" }
variable "image" { type = string default = "debian-cloud/debian-12" }
variable "disk_size" { type = number default = 20 }
variable "disk_type" { type = string default = "pd-standard" }
variable "subnetwork" { type = string }
variable "enable_public_ip" { type = bool default = true }
variable "tags" { type = list(string) default = [] }
variable "labels" { type = map(string) default = {} }
variable "startup_script" { type = string default = "" }
variable "service_account_email" { type = string default = "" }
variable "service_account_scopes" { type = list(string) default = ["cloud-platform"] }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "instance_id"   { value = google_compute_instance.this.id }
output "public_ip"     { value = google_compute_instance.this.network_interface[0].access_config[0].nat_ip }
output "private_ip"    { value = google_compute_instance.this.network_interface[0].network_ip }
EOF
}

create_storage_module() {
    local MODULE_DIR="modules/storage"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "google_storage_bucket" "this" {
  name                        = var.bucket_name
  project                     = var.project_id
  location                    = var.location
  storage_class               = var.storage_class
  uniform_bucket_level_access = var.uniform_bucket_level_access

  versioning {
    enabled = var.enable_versioning
  }

  dynamic "lifecycle_rule" {
    for_each = var.lifecycle_rules
    content {
      action { type = lifecycle_rule.value.action.type }
      condition {
        age = lookup(lifecycle_rule.value.condition, "age", null)
      }
    }
  }

  labels = var.labels
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "bucket_name" { type = string }
variable "project_id" { type = string }
variable "location" { type = string default = "ASIA-SOUTHEAST1" }
variable "storage_class" { type = string default = "STANDARD" }
variable "uniform_bucket_level_access" { type = bool default = true }
variable "enable_versioning" { type = bool default = false }
variable "lifecycle_rules" { type = any default = [] }
variable "labels" { type = map(string) default = {} }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "bucket_name" { value = google_storage_bucket.this.name }
output "bucket_url"  { value = google_storage_bucket.this.url }
EOF
}

create_sql_module() {
    local MODULE_DIR="modules/sql"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "google_sql_database_instance" "this" {
  name             = var.name
  database_version = var.database_version
  region           = var.region
  project          = var.project_id

  settings {
    tier              = var.tier
    availability_type = var.availability_type
    disk_size         = var.disk_size
    disk_type         = var.disk_type

    backup_configuration {
      enabled            = var.backup_enabled
      start_time         = var.backup_start_time
      binary_log_enabled = var.binary_log_enabled
    }

    ip_configuration {
      ipv4_enabled = var.ipv4_enabled
      private_network = var.private_network

      dynamic "authorized_networks" {
        for_each = var.authorized_networks
        content {
          name  = authorized_networks.value.name
          value = authorized_networks.value.value
        }
      }
    }
  }

  deletion_protection = var.deletion_protection
}

resource "google_sql_database" "this" {
  name     = var.database_name
  instance = google_sql_database_instance.this.name
  project  = var.project_id
}

resource "google_sql_user" "this" {
  name     = var.user_name
  instance = google_sql_database_instance.this.name
  password = var.user_password
  project  = var.project_id
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "project_id" { type = string }
variable "region" { type = string }
variable "database_version" { type = string default = "MYSQL_8_0" }
variable "tier" { type = string default = "db-f1-micro" }
variable "availability_type" { type = string default = "ZONAL" }
variable "disk_size" { type = number default = 10 }
variable "disk_type" { type = string default = "PD_SSD" }
variable "backup_enabled" { type = bool default = true }
variable "backup_start_time" { type = string default = "03:00" }
variable "binary_log_enabled" { type = bool default = false }
variable "ipv4_enabled" { type = bool default = true }
variable "private_network" { type = string default = null }
variable "authorized_networks" { type = list(object({ name = string, value = string })) default = [] }
variable "database_name" { type = string }
variable "user_name" { type = string }
variable "user_password" { type = string sensitive = true }
variable "deletion_protection" { type = bool default = true }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "instance_connection_name" { value = google_sql_database_instance.this.connection_name }
output "public_ip" { value = google_sql_database_instance.this.public_ip_address }
output "private_ip" { value = google_sql_database_instance.this.private_ip_address }
EOF
}

create_loadbalancer_module() {
    local MODULE_DIR="modules/loadbalancer"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "google_compute_global_address" "this" {
  name = "${var.name}-ip"
}

resource "google_compute_url_map" "this" {
  name            = "${var.name}-url-map"
  default_service = google_compute_backend_service.this.self_link
}

resource "google_compute_target_http_proxy" "this" {
  name    = "${var.name}-http-proxy"
  url_map = google_compute_url_map.this.self_link
}

resource "google_compute_global_forwarding_rule" "this" {
  name       = "${var.name}-forwarding-rule"
  target     = google_compute_target_http_proxy.this.self_link
  ip_address = google_compute_global_address.this.address
  port_range = "80"
}

resource "google_compute_backend_service" "this" {
  name        = "${var.name}-backend"
  protocol    = "HTTP"
  port_name   = "http"
  timeout_sec = 10

  backend {
    group = var.instance_group
  }

  health_checks = [google_compute_http_health_check.this.self_link]
}

resource "google_compute_http_health_check" "this" {
  name               = "${var.name}-health-check"
  request_path       = "/"
  check_interval_sec = 5
  timeout_sec        = 5
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "instance_group" { type = string }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "lb_ip_address" { value = google_compute_global_address.this.address }
EOF
}

create_kubernetes_module() {
    local MODULE_DIR="modules/kubernetes"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "google_container_cluster" "this" {
  name               = "${var.name}-gke"
  location           = var.region
  project            = var.project_id
  initial_node_count = 1

  node_config {
    machine_type = var.machine_type
  }

  min_master_version = var.kubernetes_version
  node_version       = var.kubernetes_version

  network    = var.network
  subnetwork = var.subnetwork
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "project_id" { type = string }
variable "region" { type = string }
variable "kubernetes_version" { type = string default = "1.28" }
variable "machine_type" { type = string default = "e2-medium" }
variable "network" { type = string }
variable "subnetwork" { type = string }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "cluster_name" { value = google_container_cluster.this.name }
output "endpoint" { value = google_container_cluster.this.endpoint }
EOF
}

# 7. Cloud CDN
create_cdn_module() {
    local MODULE_DIR="modules/cdn"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "google_compute_backend_bucket" "this" {
  name        = "${var.name}-backend-bucket"
  bucket_name = var.bucket_name
  enable_cdn  = true
}

resource "google_compute_url_map" "cdn" {
  name            = "${var.name}-url-map"
  default_service = google_compute_backend_bucket.this.self_link
}

resource "google_compute_target_https_proxy" "this" {
  name             = "${var.name}-https-proxy"
  url_map          = google_compute_url_map.cdn.self_link
  ssl_certificates = [var.ssl_certificate]
}

resource "google_compute_global_forwarding_rule" "cdn" {
  name       = "${var.name}-forwarding-rule"
  target     = google_compute_target_https_proxy.this.self_link
  ip_address = var.ip_address
  port_range = "443"
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "bucket_name" { type = string }
variable "ssl_certificate" { type = string }
variable "ip_address" { type = string }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "cdn_domain" { value = "https://${var.ip_address}" }
EOF
}

create_autoscaling_module() {
    local MODULE_DIR="modules/autoscaling"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "google_compute_instance_template" "this" {
  name_prefix  = "${var.name}-"
  machine_type = var.machine_type

  disk {
    source_image = var.image
    auto_delete  = true
    boot         = true
  }

  network_interface {
    subnetwork = var.subnetwork
  }
}

resource "google_compute_instance_group_manager" "this" {
  name   = "${var.name}-igm"
  zone   = var.zone
  target_size = var.desired_capacity

  version {
    instance_template = google_compute_instance_template.this.id
  }

  named_port {
    name = "http"
    port = 80
  }

  auto_healing_policies {
    health_check      = var.health_check
    initial_delay_sec = 300
  }
}

resource "google_compute_autoscaler" "this" {
  name   = "${var.name}-autoscaler"
  zone   = var.zone
  target = google_compute_instance_group_manager.this.id

  autoscaling_policy {
    min_replicas = var.min_size
    max_replicas = var.max_size

    cpu_utilization {
      target = 0.6
    }
  }
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "machine_type" { type = string default = "e2-medium" }
variable "image" { type = string }
variable "subnetwork" { type = string }
variable "zone" { type = string }
variable "desired_capacity" { type = number default = 2 }
variable "min_size" { type = number default = 1 }
variable "max_size" { type = number default = 5 }
variable "health_check" { type = string }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "instance_group_manager" { value = google_compute_instance_group_manager.this.name }
EOF
}

create_dns_module() {
    local MODULE_DIR="modules/dns"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "google_dns_managed_zone" "this" {
  name     = replace(var.zone_name, ".", "-")
  dns_name = "${var.zone_name}."
  description = var.description
}

resource "google_dns_record_set" "this" {
  count        = length(var.records)
  name         = var.records[count.index].name
  type         = var.records[count.index].type
  ttl          = lookup(var.records[count.index], "ttl", 300)
  managed_zone = google_dns_managed_zone.this.name

  rrdatas = [var.records[count.index].data]
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "zone_name" { type = string }
variable "description" { type = string default = "" }
variable "records" {
  type = list(object({
    name = string
    type = string
    data = string
    ttl  = optional(number)
  }))
  default = []
}
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "zone_name_servers" { value = google_dns_managed_zone.this.name_servers }
EOF
}

create_functions_module() {
    local MODULE_DIR="modules/functions"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "google_cloudfunctions_function" "this" {
  name                  = var.name
  description           = var.description
  runtime               = var.runtime
  available_memory_mb   = var.memory_mb
  source_archive_bucket = var.source_bucket
  source_archive_object = var.source_object
  trigger_http          = true
  entry_point           = var.entry_point
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" { type = string }
variable "description" { type = string default = "" }
variable "runtime" { type = string default = "nodejs20" }
variable "memory_mb" { type = number default = 256 }
variable "source_bucket" { type = string }
variable "source_object" { type = string }
variable "entry_point" { type = string default = "helloHttp" }
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "function_url" { value = google_cloudfunctions_function.this.https_trigger_url }
EOF
}
