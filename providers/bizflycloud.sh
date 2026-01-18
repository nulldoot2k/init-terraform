#!/bin/bash

# BizFly Cloud Provider Configuration

# Load module templates
MODULES_SCRIPT="$SCRIPT_DIR/modules_templates/bizflycloud_modules.sh"
if [ -f "$MODULES_SCRIPT" ]; then
    source "$MODULES_SCRIPT"
fi

# Module definitions - 10 products
BIZFLY_MODULES=(
    "network:VPC Network & Firewall"
    "server:Cloud Server"
    "volume:Block Storage (Volume)"
    "database:Cloud Database"
    "loadbalancer:Load Balancer"
    "kubernetes:Kubernetes (K8S)"
    "cdn:CDN (Content Delivery)"
    "autoscaling:Auto Scaling"
    "dns:Cloud DNS"
    "container_registry:Container Registry"
)

display_available_modules() {
    local idx=1
    for module in "${BIZFLY_MODULES[@]}"; do
        local module_name="${module%%:*}"
        local module_desc="${module##*:}"
        echo "  $idx) $module_desc"
        ((idx++))
    done
}

validate_module_choice() {
    local choice=$1
    if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le ${#BIZFLY_MODULES[@]} ]; then
        return 0
    fi
    return 1
}

get_module_name() {
    local choice=$1
    local idx=$((choice - 1))
    local module="${BIZFLY_MODULES[$idx]}"
    echo "${module%%:*}"
}

generate_root_files() {
    cat > README.md << EOF
# $PROJECT_NAME

Terraform Infrastructure as Code - BizFly Cloud

## 📦 Modules

Modules được tạo:
$(for module in "${SELECTED_MODULES[@]}"; do echo "- $module"; done)

## 🚀 Quick Start

\`\`\`bash
# Development
cd environments/dev
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform plan
terraform apply
\`\`\`

## 🔐 Security

Configure BizFly Cloud credentials:
\`\`\`bash
export BIZFLYCLOUD_EMAIL="your-email@example.com"
export BIZFLYCLOUD_PASSWORD="your-password"
export BIZFLYCLOUD_REGION="HN"  # or HCM
\`\`\`

## 📚 BizFly Cloud Products

- **VPC Network**: Virtual Private Cloud with Firewall
- **Cloud Server**: Virtual machines with flexible configurations
- **Block Storage**: SSD/HDD volumes with backup
- **Cloud Database**: MySQL, PostgreSQL, MongoDB, Redis
- **Load Balancer**: L4/L7 load balancing
- **Kubernetes**: Managed Kubernetes cluster
- **CDN**: Content delivery network
- **Auto Scaling**: Automatic scaling for servers
- **Cloud DNS**: DNS zone management
- **Container Registry**: Private Docker registry
EOF
}

generate_selected_modules() {
    local modules=("$@")
    
    for module in "${modules[@]}"; do
        case $module in
            network)
                create_network_module
                ;;
            server)
                create_server_module
                ;;
            volume)
                create_volume_module
                ;;
            database)
                create_database_module
                ;;
            loadbalancer)
                create_loadbalancer_module
                ;;
            kubernetes)
                create_kubernetes_module
                ;;
            cdn)
                create_cdn_module
                ;;
            autoscaling)
                create_autoscaling_module
                ;;
            dns)
                create_dns_module
                ;;
            container_registry)
                create_container_registry_module
                ;;
        esac
    done
}

generate_environments() {
    local modules=("$@")
    
    for ENV in dev staging prod; do
        ENV_DIR="environments/$ENV"
        
        # Backend
        cat > "$ENV_DIR/backend.tf" << EOF
terraform {
  backend "s3" {
    bucket   = "terraform-state-$PROJECT_NAME"
    key      = "$ENV/terraform.tfstate"
    region   = "HN"
    endpoint = "https://s3.hn.bizflycloud.vn"
    
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    force_path_style            = true
  }
}
EOF

        # Main
        cat > "$ENV_DIR/main.tf" << 'MAINEOF'
terraform {
  required_version = ">= 1.0"
  
  required_providers {
    bizflycloud = {
      source  = "bizflycloud/bizflycloud"
      version = "~> 0.13"
    }
  }
}

provider "bizflycloud" {
  region_name = var.region
}
MAINEOF

        # Add module blocks based on selected modules
        generate_main_modules "$ENV_DIR/main.tf" "${modules[@]}"
        
        # Variables
        generate_variables "$ENV_DIR/variables.tf" "${modules[@]}"
        
        # Outputs
        generate_outputs "$ENV_DIR/outputs.tf" "${modules[@]}"
        
        # tfvars example
        generate_tfvars_example "$ENV" "${modules[@]}"
    done
}

generate_main_modules() {
    local MAIN_FILE=$1
    shift
    local modules=("$@")
    
    for module in "${modules[@]}"; do
        case $module in
            network)
                cat >> "$MAIN_FILE" << 'EOF'

# Network Module
module "network" {
  source = "../../modules/network"
  
  name                = "${var.project_name}-${var.environment}"
  vpc_cidr            = var.vpc_cidr
  availability_zone   = var.availability_zone
  public_subnet_cidrs = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
}
EOF
                ;;
            server)
                cat >> "$MAIN_FILE" << 'EOF'

# Server Module
module "server_web" {
  source = "../../modules/server"
  
  name              = "${var.project_name}-${var.environment}-web"
  flavor_name       = var.server_flavor_name
  ssh_key_name      = var.ssh_key_name
  os_image_id       = var.server_os_image_id
  availability_zone = var.availability_zone
  network_id        = module.network.public_network_ids[0]
  firewall_ids      = [module.network.firewall_id]
  root_disk_type    = var.server_root_disk_type
  root_disk_size    = var.server_root_disk_size
  enable_floating_ip = true
}
EOF
                ;;
            volume)
                cat >> "$MAIN_FILE" << 'EOF'

# Volume Module
module "volume_data" {
  source = "../../modules/volume"
  
  name              = "${var.project_name}-${var.environment}-data"
  size              = var.volume_size
  volume_type       = var.volume_type
  availability_zone = var.availability_zone
  server_id         = module.server_web.server_id
  enable_backup     = var.volume_enable_backup
  backup_cron       = var.volume_backup_cron
}
EOF
                ;;
            database)
                cat >> "$MAIN_FILE" << 'EOF'

# Database Module
module "database" {
  source = "../../modules/database"
  
  name                     = "${var.project_name}-${var.environment}-db"
  flavor_name              = var.db_flavor_name
  volume_size              = var.db_volume_size
  datastore_type           = var.db_datastore_type
  datastore_version        = var.db_datastore_version
  availability_zone        = var.availability_zone
  network_id               = module.network.private_network_ids[0]
  backup_enable            = var.db_backup_enable
  backup_retention         = var.db_backup_retention
  database_configurations  = var.db_configurations
}
EOF
                ;;
            loadbalancer)
                cat >> "$MAIN_FILE" << 'EOF'

# Load Balancer Module
module "loadbalancer" {
  source = "../../modules/loadbalancer"
  
  name              = "${var.project_name}-${var.environment}-lb"
  type              = var.lb_type
  network_type      = var.lb_network_type
  availability_zone = var.availability_zone
  protocol          = var.lb_protocol
  protocol_port     = var.lb_protocol_port
  algorithm         = var.lb_algorithm
  backend_members   = var.lb_backend_members
}
EOF
                ;;
            kubernetes)
                cat >> "$MAIN_FILE" << 'EOF'

# Kubernetes Module
module "kubernetes" {
  source = "../../modules/kubernetes"
  
  name                   = "${var.project_name}-${var.environment}-k8s"
  kubernetes_version     = var.k8s_version
  vpc_id                 = module.network.vpc_id
  availability_zone      = var.availability_zone
  master_flavor          = var.k8s_master_flavor
  enable_private_network = var.k8s_enable_private_network
  enable_load_balancer   = var.k8s_enable_load_balancer
  worker_pools           = var.k8s_worker_pools
}
EOF
                ;;
            cdn)
                cat >> "$MAIN_FILE" << 'EOF'

# CDN Module
module "cdn" {
  source = "../../modules/cdn"
  
  domain_name     = var.cdn_domain_name
  origin          = var.cdn_origin
  origin_protocol = var.cdn_origin_protocol
  cache_time      = var.cdn_cache_time
  enable_https    = var.cdn_enable_https
  enable_gzip     = var.cdn_enable_gzip
}
EOF
                ;;
            autoscaling)
                cat >> "$MAIN_FILE" << 'EOF'

# Auto Scaling Module
module "autoscaling" {
  source = "../../modules/autoscaling"
  
  name              = "${var.project_name}-${var.environment}-asg"
  min_size          = var.asg_min_size
  max_size          = var.asg_max_size
  desired_capacity  = var.asg_desired_capacity
  availability_zone = var.availability_zone
  flavor_name       = var.asg_flavor_name
  os_image_id       = var.server_os_image_id
  ssh_key_name      = var.ssh_key_name
  network_id        = module.network.public_network_ids[0]
}
EOF
                ;;
            dns)
                cat >> "$MAIN_FILE" << 'EOF'

# DNS Module
module "dns" {
  source = "../../modules/dns"
  
  zone_name   = var.dns_zone_name
  description = var.dns_description
  default_ttl = var.dns_default_ttl
  records     = var.dns_records
}
EOF
                ;;
            container_registry)
                cat >> "$MAIN_FILE" << 'EOF'

# Container Registry Module
module "container_registry" {
  source = "../../modules/container_registry"
  
  name = "${var.project_name}-${var.environment}-registry"
}
EOF
                ;;
        esac
    done
}

generate_variables() {
    local VAR_FILE=$1
    shift
    local modules=("$@")
    
    cat > "$VAR_FILE" << 'EOF'
variable "region" {
  description = "BizFly Cloud region (HN or HCM)"
  type        = string
}

variable "project_name" {
  description = "Project name"
  type        = string
}

variable "environment" {
  description = "Environment (dev/staging/prod)"
  type        = string
}

variable "availability_zone" {
  description = "Availability zone"
  type        = string
}

variable "ssh_key_name" {
  description = "SSH key name"
  type        = string
}
EOF

    for module in "${modules[@]}"; do
        append_module_variables "$VAR_FILE" "$module"
    done
}

append_module_variables() {
    local VAR_FILE=$1
    local module=$2
    
    case $module in
        network)
            cat >> "$VAR_FILE" << 'EOF'

# Network Variables
variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDR blocks"
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "Private subnet CIDR blocks"
  type        = list(string)
  default     = []
}
EOF
            ;;
        server)
            cat >> "$VAR_FILE" << 'EOF'

# Server Variables
variable "server_flavor_name" {
  description = "Server flavor"
  type        = string
}

variable "server_os_image_id" {
  description = "OS image ID"
  type        = string
}

variable "server_root_disk_type" {
  description = "Root disk type"
  type        = string
  default     = "SSD"
}

variable "server_root_disk_size" {
  description = "Root disk size in GB"
  type        = number
  default     = 20
}
EOF
            ;;
        volume)
            cat >> "$VAR_FILE" << 'EOF'

# Volume Variables
variable "volume_size" {
  description = "Volume size in GB"
  type        = number
}

variable "volume_type" {
  description = "Volume type"
  type        = string
  default     = "SSD"
}

variable "volume_enable_backup" {
  description = "Enable volume backup"
  type        = bool
  default     = false
}

variable "volume_backup_cron" {
  description = "Backup cron schedule"
  type        = string
  default     = "0 2 * * *"
}
EOF
            ;;
        database)
            cat >> "$VAR_FILE" << 'EOF'

# Database Variables
variable "db_flavor_name" {
  description = "Database flavor"
  type        = string
}

variable "db_volume_size" {
  description = "Database volume size"
  type        = number
  default     = 20
}

variable "db_datastore_type" {
  description = "Datastore type"
  type        = string
  default     = "MySQL"
}

variable "db_datastore_version" {
  description = "Datastore version"
  type        = string
  default     = "8.0"
}

variable "db_backup_enable" {
  description = "Enable database backup"
  type        = bool
  default     = true
}

variable "db_backup_retention" {
  description = "Backup retention days"
  type        = number
  default     = 7
}

variable "db_configurations" {
  description = "Database configurations"
  type        = map(string)
  default     = {}
}
EOF
            ;;
        loadbalancer)
            cat >> "$VAR_FILE" << 'EOF'

# Load Balancer Variables
variable "lb_type" {
  description = "Load balancer type"
  type        = string
  default     = "small"
}

variable "lb_network_type" {
  description = "Network type"
  type        = string
  default     = "external"
}

variable "lb_protocol" {
  description = "Protocol"
  type        = string
  default     = "HTTP"
}

variable "lb_protocol_port" {
  description = "Protocol port"
  type        = number
  default     = 80
}

variable "lb_algorithm" {
  description = "Load balancing algorithm"
  type        = string
  default     = "ROUND_ROBIN"
}

variable "lb_backend_members" {
  description = "Backend members"
  type = list(object({
    address = string
    port    = number
    weight  = optional(number)
  }))
  default = []
}
EOF
            ;;
        kubernetes)
            cat >> "$VAR_FILE" << 'EOF'

# Kubernetes Variables
variable "k8s_version" {
  description = "Kubernetes version"
  type        = string
  default     = "v1.28.0"
}

variable "k8s_master_flavor" {
  description = "Master node flavor"
  type        = string
  default     = "2c_2g"
}

variable "k8s_enable_private_network" {
  description = "Enable private network"
  type        = bool
  default     = true
}

variable "k8s_enable_load_balancer" {
  description = "Enable load balancer"
  type        = bool
  default     = false
}

variable "k8s_worker_pools" {
  description = "Worker pools"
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
            ;;
        cdn)
            cat >> "$VAR_FILE" << 'EOF'

# CDN Variables
variable "cdn_domain_name" {
  description = "CDN domain name"
  type        = string
}

variable "cdn_origin" {
  description = "Origin server"
  type        = string
}

variable "cdn_origin_protocol" {
  description = "Origin protocol"
  type        = string
  default     = "http"
}

variable "cdn_cache_time" {
  description = "Cache time in seconds"
  type        = number
  default     = 3600
}

variable "cdn_enable_https" {
  description = "Enable HTTPS"
  type        = bool
  default     = false
}

variable "cdn_enable_gzip" {
  description = "Enable GZIP"
  type        = bool
  default     = true
}
EOF
            ;;
        autoscaling)
            cat >> "$VAR_FILE" << 'EOF'

# Auto Scaling Variables
variable "asg_min_size" {
  description = "Minimum size"
  type        = number
  default     = 1
}

variable "asg_max_size" {
  description = "Maximum size"
  type        = number
  default     = 10
}

variable "asg_desired_capacity" {
  description = "Desired capacity"
  type        = number
  default     = 2
}

variable "asg_flavor_name" {
  description = "Instance flavor"
  type        = string
}
EOF
            ;;
        dns)
            cat >> "$VAR_FILE" << 'EOF'

# DNS Variables
variable "dns_zone_name" {
  description = "DNS zone name"
  type        = string
}

variable "dns_description" {
  description = "DNS zone description"
  type        = string
  default     = ""
}

variable "dns_default_ttl" {
  description = "Default TTL"
  type        = number
  default     = 3600
}

variable "dns_records" {
  description = "DNS records"
  type = list(object({
    name = string
    type = string
    data = string
    ttl  = optional(number)
  }))
  default = []
}
EOF
            ;;
        container_registry)
            # No additional variables needed
            ;;
    esac
}

generate_outputs() {
    local OUT_FILE=$1
    shift
    local modules=("$@")
    
    cat > "$OUT_FILE" << 'EOF'
# Outputs
EOF

    for module in "${modules[@]}"; do
        append_module_outputs "$OUT_FILE" "$module"
    done
}

append_module_outputs() {
    local OUT_FILE=$1
    local module=$2
    
    case $module in
        network)
            cat >> "$OUT_FILE" << 'EOF'

output "vpc_id" {
  value = module.network.vpc_id
}
EOF
            ;;
        server)
            cat >> "$OUT_FILE" << 'EOF'

output "server_public_ip" {
  value = module.server_web.public_ip
}
EOF
            ;;
        volume)
            cat >> "$OUT_FILE" << 'EOF'

output "volume_id" {
  value = module.volume_data.volume_id
}
EOF
            ;;
        database)
            cat >> "$OUT_FILE" << 'EOF'

output "database_instance_id" {
  value = module.database.instance_id
}
EOF
            ;;
        loadbalancer)
            cat >> "$OUT_FILE" << 'EOF'

output "loadbalancer_vip" {
  value = module.loadbalancer.loadbalancer_vip_address
}
EOF
            ;;
        kubernetes)
            cat >> "$OUT_FILE" << 'EOF'

output "k8s_cluster_id" {
  value = module.kubernetes.cluster_id
}
EOF
            ;;
        cdn)
            cat >> "$OUT_FILE" << 'EOF'

output "cdn_cname" {
  value = module.cdn.cname
}
EOF
            ;;
        autoscaling)
            cat >> "$OUT_FILE" << 'EOF'

output "autoscaling_group_id" {
  value = module.autoscaling.autoscaling_group_id
}
EOF
            ;;
        dns)
            cat >> "$OUT_FILE" << 'EOF'

output "dns_nameservers" {
  value = module.dns.nameservers
}
EOF
            ;;
        container_registry)
            cat >> "$OUT_FILE" << 'EOF'

output "registry_url" {
  value = module.container_registry.registry_url
}
EOF
            ;;
    esac
}

generate_tfvars_example() {
    local ENV=$1
    shift
    local modules=("$@")
    
    case $ENV in
        dev)
            SERVER_FLAVOR="1c_1g"
            DB_FLAVOR="1c_1g"
            ASG_FLAVOR="1c_1g"
            VPC_CIDR="10.0.0.0/16"
            PUBLIC_CIDRS='["10.0.1.0/24"]'
            PRIVATE_CIDRS='["10.0.11.0/24"]'
            VOLUME_SIZE=50
            ;;
        staging)
            SERVER_FLAVOR="2c_2g"
            DB_FLAVOR="2c_2g"
            ASG_FLAVOR="1c_1g"
            VPC_CIDR="10.1.0.0/16"
            PUBLIC_CIDRS='["10.1.1.0/24"]'
            PRIVATE_CIDRS='["10.1.11.0/24"]'
            VOLUME_SIZE=100
            ;;
        prod)
            SERVER_FLAVOR="2c_4g"
            DB_FLAVOR="4c_4g"
            ASG_FLAVOR="2c_2g"
            VPC_CIDR="10.2.0.0/16"
            PUBLIC_CIDRS='["10.2.1.0/24"]'
            PRIVATE_CIDRS='["10.2.11.0/24"]'
            VOLUME_SIZE=200
            ;;
    esac
    
    cat > "environments/$ENV/terraform.tfvars.example" << EOF
region            = "HN"  # HN or HCM
project_name      = "$PROJECT_NAME"
environment       = "$ENV"
availability_zone = "HN1"  # HN1, HN2, HCM1, HCM2
ssh_key_name      = "your-ssh-key-name"
EOF

    for module in "${modules[@]}"; do
        case $module in
            network)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# Network Configuration
vpc_cidr             = "$VPC_CIDR"
public_subnet_cidrs  = $PUBLIC_CIDRS
private_subnet_cidrs = $PRIVATE_CIDRS
EOF
                ;;
            server)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# Server Configuration
server_flavor_name    = "$SERVER_FLAVOR"
server_os_image_id    = "d17dc5d0-37df-4d4e-85dc-cef0ac739c1f"  # Ubuntu 22.04
server_root_disk_type = "SSD"
server_root_disk_size = 20
EOF
                ;;
            volume)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# Volume Configuration
volume_size          = $VOLUME_SIZE
volume_type          = "SSD"
volume_enable_backup = false
volume_backup_cron   = "0 2 * * *"
EOF
                ;;
            database)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# Database Configuration
db_flavor_name       = "$DB_FLAVOR"
db_volume_size       = 20
db_datastore_type    = "MySQL"
db_datastore_version = "8.0"
db_backup_enable     = true
db_backup_retention  = 7
db_configurations    = {}
EOF
                ;;
            loadbalancer)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# Load Balancer Configuration
lb_type           = "small"
lb_network_type   = "external"
lb_protocol       = "HTTP"
lb_protocol_port  = 80
lb_algorithm      = "ROUND_ROBIN"
lb_backend_members = [
  # { address = "10.0.1.10", port = 80, weight = 1 }
]
EOF
                ;;
            kubernetes)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# Kubernetes Configuration
k8s_version                = "v1.28.0"
k8s_master_flavor          = "2c_2g"
k8s_enable_private_network = true
k8s_enable_load_balancer   = false
k8s_worker_pools = [
  { name = "pool-1", flavor = "2c_2g", desired_size = 2 }
]
EOF
                ;;
            cdn)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# CDN Configuration
cdn_domain_name     = "cdn.example.com"
cdn_origin          = "origin.example.com"
cdn_origin_protocol = "http"
cdn_cache_time      = 3600
cdn_enable_https    = false
cdn_enable_gzip     = true
EOF
                ;;
            autoscaling)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# Auto Scaling Configuration
asg_min_size         = 1
asg_max_size         = 5
asg_desired_capacity = 2
asg_flavor_name      = "$ASG_FLAVOR"
EOF
                ;;
            dns)
                cat >> "environments/$ENV/terraform.tfvars.example" << EOF

# DNS Configuration
dns_zone_name    = "example.com"
dns_description  = "DNS zone for example.com"
dns_default_ttl  = 3600
dns_records = [
  # { name = "www", type = "A", data = "1.2.3.4" },
  # { name = "@", type = "A", data = "1.2.3.4" }
]
EOF
                ;;
            container_registry)
                # No additional tfvars needed
                ;;
        esac
    done
}

generate_gitignore() {
    cat > .gitignore << 'EOF'
# Terraform
.terraform/
.terraform.lock.hcl
*.tfstate
*.tfstate.*
*.tfplan

# Variables
*.tfvars
!*.tfvars.example

# IDE
.idea/
.vscode/

# OS
.DS_Store
EOF
}

generate_scripts() {
    cat > scripts/validate.sh << 'EOF'
#!/bin/bash
set -e

for env in dev staging prod; do
    echo "=== $env ==="
    cd "environments/$env"
    terraform fmt -check -diff || true
    terraform validate || true
    cd ../..
done
EOF
    chmod +x scripts/validate.sh

    cat > scripts/plan.sh << 'EOF'
#!/bin/bash
set -e
ENV=${1:-dev}
cd "environments/$ENV"
terraform plan -out=tfplan
EOF
    chmod +x scripts/plan.sh

    cat > scripts/apply.sh << 'EOF'
#!/bin/bash
set -e
ENV=${1:-dev}
cd "environments/$ENV"
terraform apply ${2:-tfplan}
EOF
    chmod +x scripts/apply.sh
}
