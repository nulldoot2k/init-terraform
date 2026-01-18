#!/bin/bash

# BizFly Cloud Module Templates

create_network_module() {
    local MODULE_DIR="modules/network"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "bizflycloud_vpc" "main" {
  name        = "${var.name}-vpc"
  description = "VPC for ${var.name}"
  cidr_block  = var.vpc_cidr
}

resource "bizflycloud_network" "public" {
  count = length(var.public_subnet_cidrs)
  
  name             = "${var.name}-public-${count.index + 1}"
  vpc_id           = bizflycloud_vpc.main.id
  cidr             = var.public_subnet_cidrs[count.index]
  network_type     = "public"
  availability_zone = var.availability_zone
}

resource "bizflycloud_network" "private" {
  count = length(var.private_subnet_cidrs)
  
  name             = "${var.name}-private-${count.index + 1}"
  vpc_id           = bizflycloud_vpc.main.id
  cidr             = var.private_subnet_cidrs[count.index]
  network_type     = "private"
  availability_zone = var.availability_zone
}

resource "bizflycloud_firewall" "web" {
  name        = "${var.name}-web-fw"
  description = "Firewall for web servers"
  
  inbound_rules {
    protocol    = "tcp"
    port_range  = "80"
    cidr        = "0.0.0.0/0"
  }
  
  inbound_rules {
    protocol    = "tcp"
    port_range  = "443"
    cidr        = "0.0.0.0/0"
  }
  
  inbound_rules {
    protocol    = "tcp"
    port_range  = "22"
    cidr        = "0.0.0.0/0"
  }
  
  outbound_rules {
    protocol    = "any"
    port_range  = "any"
    cidr        = "0.0.0.0/0"
  }
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" {
  description = "Name prefix for resources"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
}

variable "availability_zone" {
  description = "Availability zone"
  type        = string
}

variable "public_subnet_cidrs" {
  description = "List of public subnet CIDR blocks"
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "List of private subnet CIDR blocks"
  type        = list(string)
  default     = []
}
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "vpc_id" {
  description = "VPC ID"
  value       = bizflycloud_vpc.main.id
}

output "public_network_ids" {
  description = "List of public network IDs"
  value       = bizflycloud_network.public[*].id
}

output "private_network_ids" {
  description = "List of private network IDs"
  value       = bizflycloud_network.private[*].id
}

output "firewall_id" {
  description = "Firewall ID"
  value       = bizflycloud_firewall.web.id
}
EOF
}

create_server_module() {
    local MODULE_DIR="modules/server"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "bizflycloud_server" "this" {
  name              = var.name
  flavor_name       = var.flavor_name
  ssh_key           = var.ssh_key_name
  os_type           = "linux"
  os_id             = var.os_image_id
  category          = var.category
  availability_zone = var.availability_zone
  
  network_plan   = var.network_plan
  root_disk_type = var.root_disk_type
  root_disk_size = var.root_disk_size
  
  network {
    network_id = var.network_id
  }
  
  firewall_ids = var.firewall_ids
}

resource "bizflycloud_loadbalancer_floatingip" "this" {
  count = var.enable_floating_ip ? 1 : 0
  
  name              = "${var.name}-fip"
  type              = "public"
  availability_zone = var.availability_zone
}

resource "bizflycloud_server_floating_ip_association" "this" {
  count = var.enable_floating_ip ? 1 : 0
  
  server_id      = bizflycloud_server.this.id
  floating_ip_id = bizflycloud_loadbalancer_floatingip.this[0].id
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" {
  description = "Server name"
  type        = string
}

variable "flavor_name" {
  description = "Server flavor (instance type)"
  type        = string
}

variable "ssh_key_name" {
  description = "SSH key name"
  type        = string
}

variable "os_image_id" {
  description = "OS image ID"
  type        = string
}

variable "category" {
  description = "Server category"
  type        = string
  default     = "premium"
}

variable "availability_zone" {
  description = "Availability zone"
  type        = string
}

variable "network_plan" {
  description = "Network plan"
  type        = string
  default     = "free_datatransfer"
}

variable "root_disk_type" {
  description = "Root disk type (SSD or HDD)"
  type        = string
  default     = "SSD"
}

variable "root_disk_size" {
  description = "Root disk size in GB"
  type        = number
  default     = 20
}

variable "network_id" {
  description = "Network ID"
  type        = string
}

variable "firewall_ids" {
  description = "List of firewall IDs"
  type        = list(string)
  default     = []
}

variable "enable_floating_ip" {
  description = "Enable floating IP"
  type        = bool
  default     = true
}
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "server_id" {
  description = "Server ID"
  value       = bizflycloud_server.this.id
}

output "server_name" {
  description = "Server name"
  value       = bizflycloud_server.this.name
}

output "private_ip" {
  description = "Private IP address"
  value       = bizflycloud_server.this.lan_ip
}

output "public_ip" {
  description = "Public IP address (floating IP)"
  value       = var.enable_floating_ip ? bizflycloud_loadbalancer_floatingip.this[0].ip_address : null
}
EOF
}

create_volume_module() {
    local MODULE_DIR="modules/volume"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "bizflycloud_volume" "this" {
  name              = var.name
  size              = var.size
  volume_type       = var.volume_type
  category          = var.category
  availability_zone = var.availability_zone
}

resource "bizflycloud_volume_attachment" "this" {
  count = var.server_id != "" ? 1 : 0
  
  volume_id = bizflycloud_volume.this.id
  server_id = var.server_id
}

resource "bizflycloud_scheduled_volume_backup" "this" {
  count = var.enable_backup ? 1 : 0
  
  name        = "${var.name}-backup"
  volume_id   = bizflycloud_volume.this.id
  cron_expression = var.backup_cron
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" {
  description = "Volume name"
  type        = string
}

variable "size" {
  description = "Volume size in GB"
  type        = number
}

variable "volume_type" {
  description = "Volume type (SSD or HDD)"
  type        = string
  default     = "SSD"
}

variable "category" {
  description = "Volume category"
  type        = string
  default     = "premium"
}

variable "availability_zone" {
  description = "Availability zone"
  type        = string
}

variable "server_id" {
  description = "Server ID to attach volume to (leave empty for unattached)"
  type        = string
  default     = ""
}

variable "enable_backup" {
  description = "Enable scheduled backup"
  type        = bool
  default     = false
}

variable "backup_cron" {
  description = "Backup schedule cron expression"
  type        = string
  default     = "0 2 * * *"
}
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "volume_id" {
  description = "Volume ID"
  value       = bizflycloud_volume.this.id
}

output "volume_name" {
  description = "Volume name"
  value       = bizflycloud_volume.this.name
}
EOF
}

create_database_module() {
    local MODULE_DIR="modules/database"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "bizflycloud_cloud_database_instance" "this" {
  name              = var.name
  flavor_name       = var.flavor_name
  volume_size       = var.volume_size
  volume_type       = var.volume_type
  datastore_type    = var.datastore_type
  datastore_version = var.datastore_version
  availability_zone = var.availability_zone
  
  network_id = var.network_id
  
  backup {
    enable    = var.backup_enable
    retention = var.backup_retention
  }
}

resource "bizflycloud_cloud_database_configuration" "this" {
  count = length(var.database_configurations) > 0 ? 1 : 0
  
  name          = "${var.name}-config"
  datastore     = var.datastore_type
  datastore_version = var.datastore_version
  
  dynamic "configuration" {
    for_each = var.database_configurations
    content {
      name  = configuration.key
      value = configuration.value
    }
  }
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" {
  description = "Database instance name"
  type        = string
}

variable "flavor_name" {
  description = "Flavor name (instance type)"
  type        = string
}

variable "volume_size" {
  description = "Volume size in GB"
  type        = number
  default     = 20
}

variable "volume_type" {
  description = "Volume type (SSD or HDD)"
  type        = string
  default     = "SSD"
}

variable "datastore_type" {
  description = "Datastore type (MySQL, PostgreSQL, MongoDB, Redis)"
  type        = string
  default     = "MySQL"
}

variable "datastore_version" {
  description = "Datastore version"
  type        = string
  default     = "8.0"
}

variable "availability_zone" {
  description = "Availability zone"
  type        = string
}

variable "network_id" {
  description = "Network ID"
  type        = string
}

variable "backup_enable" {
  description = "Enable automatic backups"
  type        = bool
  default     = true
}

variable "backup_retention" {
  description = "Backup retention days"
  type        = number
  default     = 7
}

variable "database_configurations" {
  description = "Database configuration parameters"
  type        = map(string)
  default     = {}
}
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "instance_id" {
  description = "Database instance ID"
  value       = bizflycloud_cloud_database_instance.this.id
}

output "instance_name" {
  description = "Database instance name"
  value       = bizflycloud_cloud_database_instance.this.name
}
EOF
}

create_loadbalancer_module() {
    local MODULE_DIR="modules/loadbalancer"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "bizflycloud_loadbalancer" "this" {
  name              = var.name
  type              = var.type
  network_type      = var.network_type
  availability_zone = var.availability_zone
}

resource "bizflycloud_loadbalancer_listener" "this" {
  name             = "${var.name}-listener"
  load_balancer_id = bizflycloud_loadbalancer.this.id
  protocol         = var.protocol
  protocol_port    = var.protocol_port
  
  default_pool_id = bizflycloud_loadbalancer_pool.this.id
}

resource "bizflycloud_loadbalancer_pool" "this" {
  name             = "${var.name}-pool"
  load_balancer_id = bizflycloud_loadbalancer.this.id
  algorithm        = var.algorithm
  protocol         = var.pool_protocol
  
  session_persistence {
    type = var.session_persistence_type
  }
  
  health_monitor {
    type           = var.health_check_protocol
    delay          = var.health_check_delay
    timeout        = var.health_check_timeout
    max_retries    = var.health_check_max_retries
    http_method    = var.health_check_http_method
    url_path       = var.health_check_url_path
    expected_codes = var.health_check_expected_codes
  }
}

resource "bizflycloud_loadbalancer_member" "this" {
  count = length(var.backend_members)
  
  pool_id       = bizflycloud_loadbalancer_pool.this.id
  address       = var.backend_members[count.index].address
  protocol_port = var.backend_members[count.index].port
  weight        = lookup(var.backend_members[count.index], "weight", 1)
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" {
  description = "Load balancer name"
  type        = string
}

variable "type" {
  description = "Load balancer type (small, medium, large)"
  type        = string
  default     = "small"
}

variable "network_type" {
  description = "Network type (external, internal)"
  type        = string
  default     = "external"
}

variable "availability_zone" {
  description = "Availability zone"
  type        = string
}

variable "protocol" {
  description = "Listener protocol (HTTP, HTTPS, TCP, UDP)"
  type        = string
  default     = "HTTP"
}

variable "protocol_port" {
  description = "Listener port"
  type        = number
  default     = 80
}

variable "algorithm" {
  description = "Load balancing algorithm (ROUND_ROBIN, LEAST_CONNECTIONS, SOURCE_IP)"
  type        = string
  default     = "ROUND_ROBIN"
}

variable "pool_protocol" {
  description = "Backend pool protocol"
  type        = string
  default     = "HTTP"
}

variable "session_persistence_type" {
  description = "Session persistence type (SOURCE_IP, HTTP_COOKIE, APP_COOKIE)"
  type        = string
  default     = "SOURCE_IP"
}

variable "health_check_protocol" {
  description = "Health check protocol (HTTP, HTTPS, TCP, PING)"
  type        = string
  default     = "HTTP"
}

variable "health_check_delay" {
  description = "Health check delay in seconds"
  type        = number
  default     = 5
}

variable "health_check_timeout" {
  description = "Health check timeout in seconds"
  type        = number
  default     = 3
}

variable "health_check_max_retries" {
  description = "Health check max retries"
  type        = number
  default     = 3
}

variable "health_check_http_method" {
  description = "Health check HTTP method"
  type        = string
  default     = "GET"
}

variable "health_check_url_path" {
  description = "Health check URL path"
  type        = string
  default     = "/"
}

variable "health_check_expected_codes" {
  description = "Health check expected HTTP codes"
  type        = string
  default     = "200"
}

variable "backend_members" {
  description = "List of backend members"
  type = list(object({
    address = string
    port    = number
    weight  = optional(number)
  }))
  default = []
}
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "loadbalancer_id" {
  description = "Load balancer ID"
  value       = bizflycloud_loadbalancer.this.id
}

output "loadbalancer_vip_address" {
  description = "Load balancer VIP address"
  value       = bizflycloud_loadbalancer.this.vip_address
}

output "listener_id" {
  description = "Listener ID"
  value       = bizflycloud_loadbalancer_listener.this.id
}

output "pool_id" {
  description = "Pool ID"
  value       = bizflycloud_loadbalancer_pool.this.id
}
EOF
}

create_kubernetes_module() {
    local MODULE_DIR="modules/kubernetes"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "bizflycloud_kubernetes" "this" {
  name              = var.name
  version           = var.kubernetes_version
  vpc_id            = var.vpc_id
  availability_zone = var.availability_zone
  
  master_flavor = var.master_flavor
  
  enable_private_network = var.enable_private_network
  enable_load_balancer   = var.enable_load_balancer
}

resource "bizflycloud_kubernetes_worker_pool" "this" {
  count = length(var.worker_pools)
  
  cluster_id        = bizflycloud_kubernetes.this.id
  name              = var.worker_pools[count.index].name
  flavor            = var.worker_pools[count.index].flavor
  desired_size      = var.worker_pools[count.index].desired_size
  min_size          = lookup(var.worker_pools[count.index], "min_size", var.worker_pools[count.index].desired_size)
  max_size          = lookup(var.worker_pools[count.index], "max_size", var.worker_pools[count.index].desired_size)
  availability_zone = var.availability_zone
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" {
  description = "Kubernetes cluster name"
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version"
  type        = string
  default     = "v1.28.0"
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "availability_zone" {
  description = "Availability zone"
  type        = string
}

variable "master_flavor" {
  description = "Master node flavor"
  type        = string
  default     = "2c_2g"
}

variable "enable_private_network" {
  description = "Enable private network"
  type        = bool
  default     = true
}

variable "enable_load_balancer" {
  description = "Enable load balancer"
  type        = bool
  default     = false
}

variable "worker_pools" {
  description = "List of worker pools"
  type = list(object({
    name         = string
    flavor       = string
    desired_size = number
    min_size     = optional(number)
    max_size     = optional(number)
  }))
  default = []
}
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "cluster_id" {
  description = "Kubernetes cluster ID"
  value       = bizflycloud_kubernetes.this.id
}

output "cluster_name" {
  description = "Kubernetes cluster name"
  value       = bizflycloud_kubernetes.this.name
}

output "kubeconfig" {
  description = "Kubeconfig content"
  value       = bizflycloud_kubernetes.this.kubeconfig
  sensitive   = true
}
EOF
}

create_cdn_module() {
    local MODULE_DIR="modules/cdn"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "bizflycloud_cdn" "this" {
  domain_name = var.domain_name
  origin      = var.origin
  
  origin_protocol = var.origin_protocol
  cache_time      = var.cache_time
  
  enable_https = var.enable_https
  enable_gzip  = var.enable_gzip
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "domain_name" {
  description = "CDN domain name"
  type        = string
}

variable "origin" {
  description = "Origin server"
  type        = string
}

variable "origin_protocol" {
  description = "Origin protocol (http, https)"
  type        = string
  default     = "http"
}

variable "cache_time" {
  description = "Cache time in seconds"
  type        = number
  default     = 3600
}

variable "enable_https" {
  description = "Enable HTTPS"
  type        = bool
  default     = false
}

variable "enable_gzip" {
  description = "Enable GZIP compression"
  type        = bool
  default     = true
}
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "cdn_id" {
  description = "CDN ID"
  value       = bizflycloud_cdn.this.id
}

output "cdn_domain" {
  description = "CDN domain"
  value       = bizflycloud_cdn.this.domain_name
}

output "cname" {
  description = "CDN CNAME"
  value       = bizflycloud_cdn.this.cname
}
EOF
}

create_autoscaling_module() {
    local MODULE_DIR="modules/autoscaling"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "bizflycloud_autoscaling_group" "this" {
  name              = var.name
  min_size          = var.min_size
  max_size          = var.max_size
  desired_capacity  = var.desired_capacity
  availability_zone = var.availability_zone
  
  launch_configuration {
    flavor_name       = var.flavor_name
    os_id             = var.os_image_id
    ssh_key           = var.ssh_key_name
    network_id        = var.network_id
    root_disk_type    = var.root_disk_type
    root_disk_size    = var.root_disk_size
  }
  
  health_check_grace_period = var.health_check_grace_period
}

resource "bizflycloud_autoscaling_policy" "scale_up" {
  count = var.enable_scale_up_policy ? 1 : 0
  
  name               = "${var.name}-scale-up"
  autoscaling_group  = bizflycloud_autoscaling_group.this.id
  scaling_adjustment = var.scale_up_adjustment
  adjustment_type    = "ChangeInCapacity"
  cooldown           = var.scale_up_cooldown
}

resource "bizflycloud_autoscaling_policy" "scale_down" {
  count = var.enable_scale_down_policy ? 1 : 0
  
  name               = "${var.name}-scale-down"
  autoscaling_group  = bizflycloud_autoscaling_group.this.id
  scaling_adjustment = var.scale_down_adjustment
  adjustment_type    = "ChangeInCapacity"
  cooldown           = var.scale_down_cooldown
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" {
  description = "Auto scaling group name"
  type        = string
}

variable "min_size" {
  description = "Minimum size"
  type        = number
  default     = 1
}

variable "max_size" {
  description = "Maximum size"
  type        = number
  default     = 10
}

variable "desired_capacity" {
  description = "Desired capacity"
  type        = number
  default     = 2
}

variable "availability_zone" {
  description = "Availability zone"
  type        = string
}

variable "flavor_name" {
  description = "Server flavor"
  type        = string
}

variable "os_image_id" {
  description = "OS image ID"
  type        = string
}

variable "ssh_key_name" {
  description = "SSH key name"
  type        = string
}

variable "network_id" {
  description = "Network ID"
  type        = string
}

variable "root_disk_type" {
  description = "Root disk type"
  type        = string
  default     = "SSD"
}

variable "root_disk_size" {
  description = "Root disk size in GB"
  type        = number
  default     = 20
}

variable "health_check_grace_period" {
  description = "Health check grace period in seconds"
  type        = number
  default     = 300
}

variable "enable_scale_up_policy" {
  description = "Enable scale up policy"
  type        = bool
  default     = true
}

variable "scale_up_adjustment" {
  description = "Scale up adjustment"
  type        = number
  default     = 1
}

variable "scale_up_cooldown" {
  description = "Scale up cooldown in seconds"
  type        = number
  default     = 300
}

variable "enable_scale_down_policy" {
  description = "Enable scale down policy"
  type        = bool
  default     = true
}

variable "scale_down_adjustment" {
  description = "Scale down adjustment"
  type        = number
  default     = -1
}

variable "scale_down_cooldown" {
  description = "Scale down cooldown in seconds"
  type        = number
  default     = 300
}
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "autoscaling_group_id" {
  description = "Auto scaling group ID"
  value       = bizflycloud_autoscaling_group.this.id
}

output "autoscaling_group_name" {
  description = "Auto scaling group name"
  value       = bizflycloud_autoscaling_group.this.name
}
EOF
}

create_dns_module() {
    local MODULE_DIR="modules/dns"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "bizflycloud_dns" "this" {
  name        = var.zone_name
  description = var.description
  ttl         = var.default_ttl
}

resource "bizflycloud_dns_record" "this" {
  count = length(var.records)
  
  zone_id = bizflycloud_dns.this.id
  name    = var.records[count.index].name
  type    = var.records[count.index].type
  data    = var.records[count.index].data
  ttl     = lookup(var.records[count.index], "ttl", var.default_ttl)
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "zone_name" {
  description = "DNS zone name"
  type        = string
}

variable "description" {
  description = "DNS zone description"
  type        = string
  default     = ""
}

variable "default_ttl" {
  description = "Default TTL"
  type        = number
  default     = 3600
}

variable "records" {
  description = "List of DNS records"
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
output "zone_id" {
  description = "DNS zone ID"
  value       = bizflycloud_dns.this.id
}

output "zone_name" {
  description = "DNS zone name"
  value       = bizflycloud_dns.this.name
}

output "nameservers" {
  description = "DNS nameservers"
  value       = bizflycloud_dns.this.nameservers
}
EOF
}

create_container_registry_module() {
    local MODULE_DIR="modules/container_registry"
    mkdir -p "$MODULE_DIR"
    
    cat > "$MODULE_DIR/main.tf" << 'EOF'
resource "bizflycloud_container_registry" "this" {
  name = var.name
}
EOF

    cat > "$MODULE_DIR/variables.tf" << 'EOF'
variable "name" {
  description = "Container registry name"
  type        = string
}
EOF

    cat > "$MODULE_DIR/outputs.tf" << 'EOF'
output "registry_id" {
  description = "Container registry ID"
  value       = bizflycloud_container_registry.this.id
}

output "registry_name" {
  description = "Container registry name"
  value       = bizflycloud_container_registry.this.name
}

output "registry_url" {
  description = "Container registry URL"
  value       = bizflycloud_container_registry.this.url
}
EOF
}
