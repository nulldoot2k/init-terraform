#!/bin/bash

# BizFly Cloud Provider Configuration
# Docs: https://docs.bizflycloud.vn/api_cli/terraform/configure/
# Registry: https://registry.terraform.io/providers/bizflycloud/bizflycloud/latest/docs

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

# ============================================================
# ROOT FILES
# ============================================================
generate_root_files() {
    # --- README.md ---
    cat > README.md << EOF
# $PROJECT_NAME

Terraform Infrastructure as Code - BizFly Cloud

## 📦 Modules

Modules được tạo:
$(for module in "${SELECTED_MODULES[@]}"; do echo "- $module"; done)

## 🚀 Quick Start

\`\`\`bash
# 1. Setup credentials (chỉ làm 1 lần)
cp scripts/setup-credentials.sh.example scripts/setup-credentials.sh
# Chỉnh sửa scripts/setup-credentials.sh với thông tin thực
source scripts/setup-credentials.sh

# 2. Vào môi trường dev
cd environments/dev
cp terraform.tfvars.example terraform.tfvars
# Chỉnh sửa terraform.tfvars (không cần điền credentials - đã set ở env vars)

# 3. Chạy terraform
terraform init
terraform plan
terraform apply
\`\`\`

## 🔐 Credentials

Có 2 cách xác thực với BizFly Cloud:

### Cách 1: Email + Password (đơn giản)
\`\`\`bash
export BIZFLYCLOUD_AUTH_METHOD="password"
export BIZFLYCLOUD_EMAIL="your@email.com"
export BIZFLYCLOUD_PASSWORD="yourpassword"
export BIZFLYCLOUD_PROJECT_ID="your-project-id"
export BIZFLYCLOUD_REGION="HaNoi"   # hoặc HoChiMinh
\`\`\`

### Cách 2: Application Credential (khuyến nghị cho CI/CD)
\`\`\`bash
export BIZFLYCLOUD_AUTH_METHOD="application_credential"
export BIZFLYCLOUD_APP_CREDENTIAL_ID="your-app-cred-id"
export BIZFLYCLOUD_APP_CREDENTIAL_SECRET="your-app-cred-secret"
export BIZFLYCLOUD_PROJECT_ID="your-project-id"
export BIZFLYCLOUD_REGION="HaNoi"
\`\`\`

> ⚠️  **KHÔNG bao giờ commit credentials vào git!**
> File \`scripts/setup-credentials.sh\` và \`*.tfvars\` đã được thêm vào \`.gitignore\`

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

## 📁 Cấu trúc thư mục

\`\`\`
$PROJECT_NAME/
├── modules/                  # Reusable modules
├── environments/
│   ├── dev/                  # Development
│   ├── staging/              # Staging
│   └── prod/                 # Production
├── scripts/
│   ├── setup-credentials.sh.example  ← copy thành setup-credentials.sh
│   ├── validate.sh
│   ├── plan.sh
│   └── apply.sh
└── .gitignore
\`\`\`
EOF
}

# ============================================================
# SELECTED MODULES (tạo thư mục & files cho từng module)
# ============================================================
generate_selected_modules() {
    local modules=("$@")

    for module in "${modules[@]}"; do
        case $module in
            network)          create_network_module ;;
            server)           create_server_module ;;
            volume)           create_volume_module ;;
            database)         create_database_module ;;
            loadbalancer)     create_loadbalancer_module ;;
            kubernetes)       create_kubernetes_module ;;
            cdn)              create_cdn_module ;;
            autoscaling)      create_autoscaling_module ;;
            dns)              create_dns_module ;;
            container_registry) create_container_registry_module ;;
        esac
    done
}

# ============================================================
# ENVIRONMENTS
# ============================================================
generate_environments() {
    # Nhận: generate_environments env1 env2 ... -- module1 module2 ...
    # Phân tách envs và modules qua dấu "--"
    local envs=()
    local modules=()
    local sep=0

    for arg in "$@"; do
        if [ "$arg" = "--" ]; then sep=1; continue; fi
        [ $sep -eq 0 ] && envs+=("$arg") || modules+=("$arg")
    done

    for ENV in "${envs[@]}"; do
        ENV_DIR="environments/$ENV"

        # --- backend.tf ---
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

        # --- main.tf ---
        cat > "$ENV_DIR/main.tf" << 'MAINEOF'
terraform {
  required_version = ">= 1.0"

  required_providers {
    bizflycloud = {
      source  = "bizflycloud/bizflycloud"
      version = "~> 0.3"
    }
  }
}

# ----------------------------------------------------------------
# CREDENTIALS: Đặt qua biến môi trường hoặc terraform.tfvars
# KHÔNG hardcode ở đây!
# ----------------------------------------------------------------
provider "bizflycloud" {
  auth_method = var.auth_method
  region_name = var.region

  email    = var.bizfly_email
  password = var.bizfly_password

  app_credential_id     = var.bizfly_app_credential_id
  app_credential_secret = var.bizfly_app_credential_secret

  project_id = var.bizfly_project_id
}
MAINEOF

        generate_main_modules "$ENV_DIR/main.tf" "${modules[@]}"
        generate_variables    "$ENV_DIR/variables.tf" "${modules[@]}"
        generate_outputs      "$ENV_DIR/outputs.tf" "${modules[@]}"
        generate_tfvars_example "$ENV" "${modules[@]}"
    done
}

# ============================================================
# SIMPLE STRUCTURE — Dự án vừa và nhỏ (flat, không có environments/)
# ============================================================
generate_simple_structure() {
    local modules=("$@")

    # --- versions.tf ---
    cat > "versions.tf" << 'EOF'
terraform {
  required_version = ">= 1.0"

  required_providers {
    bizflycloud = {
      source  = "bizflycloud/bizflycloud"
      version = "~> 0.3"
    }
  }
}
EOF

    # --- main.tf ---
    cat > "main.tf" << 'EOF'
# ----------------------------------------------------------------
# CREDENTIALS: Đặt qua biến môi trường hoặc terraform.tfvars
# KHÔNG hardcode ở đây!
# ----------------------------------------------------------------
provider "bizflycloud" {
  auth_method = var.auth_method
  region_name = var.region

  email    = var.bizfly_email
  password = var.bizfly_password

  app_credential_id     = var.bizfly_app_credential_id
  app_credential_secret = var.bizfly_app_credential_secret

  project_id = var.bizfly_project_id
}
EOF

    # Append module blocks trực tiếp vào main.tf
    for module in "${modules[@]}"; do
        case $module in
            network)
                cat >> "main.tf" << 'EOF'

module "network" {
  source = "./modules/network"

  name                 = var.project_name
  vpc_cidr             = var.vpc_cidr
  availability_zone    = var.availability_zone
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
}
EOF
                ;;
            server)
                cat >> "main.tf" << 'EOF'

module "server" {
  source = "./modules/server"

  name               = "${var.project_name}-web"
  flavor_name        = var.server_flavor_name
  ssh_key_name       = var.ssh_key_name
  os_image_id        = var.server_os_image_id
  availability_zone  = var.availability_zone
  network_id         = module.network.public_network_ids[0]
  firewall_ids       = [module.network.firewall_id]
  root_disk_type     = var.server_root_disk_type
  root_disk_size     = var.server_root_disk_size
  enable_floating_ip = true
}
EOF
                ;;
            volume)
                cat >> "main.tf" << 'EOF'

module "volume" {
  source = "./modules/volume"

  name              = "${var.project_name}-data"
  size              = var.volume_size
  volume_type       = var.volume_type
  availability_zone = var.availability_zone
  server_id         = module.server.server_id
  enable_backup     = var.volume_enable_backup
}
EOF
                ;;
            database)
                cat >> "main.tf" << 'EOF'

module "database" {
  source = "./modules/database"

  name              = "${var.project_name}-db"
  flavor_name       = var.db_flavor_name
  volume_size       = var.db_volume_size
  datastore_type    = var.db_datastore_type
  datastore_version = var.db_datastore_version
  availability_zone = var.availability_zone
  network_id        = module.network.private_network_ids[0]
  backup_enable     = var.db_backup_enable
}
EOF
                ;;
            loadbalancer)
                cat >> "main.tf" << 'EOF'

module "loadbalancer" {
  source = "./modules/loadbalancer"

  name              = "${var.project_name}-lb"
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
                cat >> "main.tf" << 'EOF'

module "kubernetes" {
  source = "./modules/kubernetes"

  name                   = "${var.project_name}-k8s"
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
                cat >> "main.tf" << 'EOF'

module "cdn" {
  source = "./modules/cdn"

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
                cat >> "main.tf" << 'EOF'

module "autoscaling" {
  source = "./modules/autoscaling"

  name              = "${var.project_name}-asg"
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
                cat >> "main.tf" << 'EOF'

module "dns" {
  source = "./modules/dns"

  zone_name   = var.dns_zone_name
  description = var.dns_description
  default_ttl = var.dns_default_ttl
  records     = var.dns_records
}
EOF
                ;;
            container_registry)
                cat >> "main.tf" << 'EOF'

module "container_registry" {
  source = "./modules/container_registry"

  name = "${var.project_name}-registry"
}
EOF
                ;;
        esac
    done

    # --- variables.tf & outputs.tf & tfvars.example ---
    generate_variables    "variables.tf" "${modules[@]}"
    generate_outputs      "outputs.tf"   "${modules[@]}"

    # tfvars.example — dùng "default" làm env label
    generate_tfvars_example "default" "${modules[@]}"
}

# ============================================================
# MAIN MODULE BLOCKS
# ============================================================
generate_main_modules() {
    local MAIN_FILE=$1
    shift
    local modules=("$@")

    for module in "${modules[@]}"; do
        case $module in
            network)
                cat >> "$MAIN_FILE" << 'EOF'

module "network" {
  source = "../../modules/network"

  name                 = "${var.project_name}-${var.environment}"
  vpc_cidr             = var.vpc_cidr
  availability_zone    = var.availability_zone
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
}
EOF
                ;;
            server)
                cat >> "$MAIN_FILE" << 'EOF'

module "server_web" {
  source = "../../modules/server"

  name               = "${var.project_name}-${var.environment}-web"
  flavor_name        = var.server_flavor_name
  ssh_key_name       = var.ssh_key_name
  os_image_id        = var.server_os_image_id
  availability_zone  = var.availability_zone
  network_id         = module.network.public_network_ids[0]
  firewall_ids       = [module.network.firewall_id]
  root_disk_type     = var.server_root_disk_type
  root_disk_size     = var.server_root_disk_size
  enable_floating_ip = true
}
EOF
                ;;
            volume)
                cat >> "$MAIN_FILE" << 'EOF'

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

module "database" {
  source = "../../modules/database"

  name                    = "${var.project_name}-${var.environment}-db"
  flavor_name             = var.db_flavor_name
  volume_size             = var.db_volume_size
  datastore_type          = var.db_datastore_type
  datastore_version       = var.db_datastore_version
  availability_zone       = var.availability_zone
  network_id              = module.network.private_network_ids[0]
  backup_enable           = var.db_backup_enable
  backup_retention        = var.db_backup_retention
  database_configurations = var.db_configurations
}
EOF
                ;;
            loadbalancer)
                cat >> "$MAIN_FILE" << 'EOF'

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

module "container_registry" {
  source = "../../modules/container_registry"

  name = "${var.project_name}-${var.environment}-registry"
}
EOF
                ;;
        esac
    done
}

# ============================================================
# VARIABLES (bao gồm credentials với sensitive = true)
# ============================================================
generate_variables() {
    local VAR_FILE=$1
    shift
    local modules=("$@")

    cat > "$VAR_FILE" << 'EOF'
# ================================================================
# CREDENTIALS - BizFly Cloud Authentication
# ================================================================
# CÁCH 1: Đặt qua biến môi trường (khuyến nghị, KHÔNG commit vào git)
#   export TF_VAR_bizfly_email="your@email.com"
#   export TF_VAR_bizfly_password="yourpassword"
#   export TF_VAR_bizfly_project_id="your-project-id"
#
# CÁCH 2: Tạo file terraform.tfvars (đã thêm vào .gitignore)
# ================================================================

variable "auth_method" {
  description = "Authentication method: 'password' or 'application_credential'"
  type        = string
  default     = "password"
}

variable "bizfly_email" {
  description = "BizFly Cloud account email (dùng khi auth_method = password)"
  type        = string
  default     = ""
  sensitive   = true
}

variable "bizfly_password" {
  description = "BizFly Cloud account password (dùng khi auth_method = password)"
  type        = string
  default     = ""
  sensitive   = true
}

variable "bizfly_app_credential_id" {
  description = "Application Credential ID (dùng khi auth_method = application_credential)"
  type        = string
  default     = ""
  sensitive   = true
}

variable "bizfly_app_credential_secret" {
  description = "Application Credential Secret (dùng khi auth_method = application_credential)"
  type        = string
  default     = ""
  sensitive   = true
}

variable "bizfly_project_id" {
  description = "BizFly Cloud Project ID"
  type        = string
  default     = ""
  sensitive   = true
}

# ================================================================
# GENERAL
# ================================================================

variable "region" {
  description = "BizFly Cloud region: HaNoi hoặc HoChiMinh"
  type        = string
  default     = "HaNoi"
}

variable "project_name" {
  description = "Project name (dùng để đặt tên tài nguyên)"
  type        = string
}

variable "environment" {
  description = "Environment: dev / staging / prod"
  type        = string
}

variable "availability_zone" {
  description = "Availability zone: HN1, HN2, HCM1, HCM2"
  type        = string
}

variable "ssh_key_name" {
  description = "Tên SSH key đã tạo trên BizFly Cloud dashboard"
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

# ================================================================
# NETWORK
# ================================================================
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

# ================================================================
# SERVER
# ================================================================
variable "server_flavor_name" {
  description = "Server flavor: 1c_1g, 2c_2g, 2c_4g, 4c_8g..."
  type        = string
}

variable "server_os_image_id" {
  description = "OS image ID (lấy từ BizFly dashboard hoặc data source)"
  type        = string
}

variable "server_root_disk_type" {
  description = "Root disk type: SSD hoặc HDD"
  type        = string
  default     = "SSD"
}

variable "server_root_disk_size" {
  description = "Root disk size (GB). Tối thiểu: Linux=20GB, Windows=40GB"
  type        = number
  default     = 20
}
EOF
            ;;
        volume)
            cat >> "$VAR_FILE" << 'EOF'

# ================================================================
# VOLUME
# ================================================================
variable "volume_size" {
  description = "Volume size (GB)"
  type        = number
}

variable "volume_type" {
  description = "Volume type: SSD hoặc HDD"
  type        = string
  default     = "SSD"
}

variable "volume_enable_backup" {
  description = "Bật tự động backup volume"
  type        = bool
  default     = false
}

variable "volume_backup_cron" {
  description = "Cron expression cho backup"
  type        = string
  default     = "0 2 * * *"
}
EOF
            ;;
        database)
            cat >> "$VAR_FILE" << 'EOF'

# ================================================================
# DATABASE
# ================================================================
variable "db_flavor_name" {
  description = "Database flavor"
  type        = string
}

variable "db_volume_size" {
  description = "Database volume size (GB)"
  type        = number
  default     = 20
}

variable "db_datastore_type" {
  description = "Datastore type: MySQL, PostgreSQL, MongoDB, Redis"
  type        = string
  default     = "MySQL"
}

variable "db_datastore_version" {
  description = "Datastore version"
  type        = string
  default     = "8.0"
}

variable "db_backup_enable" {
  description = "Bật tự động backup database"
  type        = bool
  default     = true
}

variable "db_backup_retention" {
  description = "Số ngày giữ backup"
  type        = number
  default     = 7
}

variable "db_configurations" {
  description = "Database configuration parameters"
  type        = map(string)
  default     = {}
}
EOF
            ;;
        loadbalancer)
            cat >> "$VAR_FILE" << 'EOF'

# ================================================================
# LOAD BALANCER
# ================================================================
variable "lb_type" {
  description = "Load balancer type: small, medium, large"
  type        = string
  default     = "small"
}

variable "lb_network_type" {
  description = "Network type: external hoặc internal"
  type        = string
  default     = "external"
}

variable "lb_protocol" {
  description = "Listener protocol: HTTP, HTTPS, TCP, UDP"
  type        = string
  default     = "HTTP"
}

variable "lb_protocol_port" {
  description = "Listener port"
  type        = number
  default     = 80
}

variable "lb_algorithm" {
  description = "Algorithm: ROUND_ROBIN, LEAST_CONNECTIONS, SOURCE_IP"
  type        = string
  default     = "ROUND_ROBIN"
}

variable "lb_backend_members" {
  description = "Danh sách backend members"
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

# ================================================================
# KUBERNETES
# ================================================================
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
  description = "Bật private network"
  type        = bool
  default     = true
}

variable "k8s_enable_load_balancer" {
  description = "Bật load balancer"
  type        = bool
  default     = false
}

variable "k8s_worker_pools" {
  description = "Danh sách worker pools"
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

# ================================================================
# CDN
# ================================================================
variable "cdn_domain_name" {
  description = "CDN domain name"
  type        = string
}

variable "cdn_origin" {
  description = "Origin server"
  type        = string
}

variable "cdn_origin_protocol" {
  description = "Origin protocol: http hoặc https"
  type        = string
  default     = "http"
}

variable "cdn_cache_time" {
  description = "Cache time (giây)"
  type        = number
  default     = 3600
}

variable "cdn_enable_https" {
  description = "Bật HTTPS"
  type        = bool
  default     = false
}

variable "cdn_enable_gzip" {
  description = "Bật GZIP"
  type        = bool
  default     = true
}
EOF
            ;;
        autoscaling)
            cat >> "$VAR_FILE" << 'EOF'

# ================================================================
# AUTO SCALING
# ================================================================
variable "asg_min_size" {
  description = "Số server tối thiểu"
  type        = number
  default     = 1
}

variable "asg_max_size" {
  description = "Số server tối đa"
  type        = number
  default     = 10
}

variable "asg_desired_capacity" {
  description = "Số server mong muốn"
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

# ================================================================
# DNS
# ================================================================
variable "dns_zone_name" {
  description = "DNS zone name (ví dụ: example.com)"
  type        = string
}

variable "dns_description" {
  description = "DNS zone description"
  type        = string
  default     = ""
}

variable "dns_default_ttl" {
  description = "Default TTL (giây)"
  type        = number
  default     = 3600
}

variable "dns_records" {
  description = "Danh sách DNS records"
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

# ============================================================
# OUTPUTS
# ============================================================
generate_outputs() {
    local OUT_FILE=$1
    shift
    local modules=("$@")

    cat > "$OUT_FILE" << 'EOF'
# Outputs - Thông tin sau khi terraform apply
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
  description = "VPC ID"
  value       = module.network.vpc_id
}
EOF
            ;;
        server)
            cat >> "$OUT_FILE" << 'EOF'

output "server_public_ip" {
  description = "Server public IP"
  value       = module.server_web.public_ip
}

output "server_private_ip" {
  description = "Server private IP"
  value       = module.server_web.private_ip
}
EOF
            ;;
        volume)
            cat >> "$OUT_FILE" << 'EOF'

output "volume_id" {
  description = "Volume ID"
  value       = module.volume_data.volume_id
}
EOF
            ;;
        database)
            cat >> "$OUT_FILE" << 'EOF'

output "database_instance_id" {
  description = "Database instance ID"
  value       = module.database.instance_id
}
EOF
            ;;
        loadbalancer)
            cat >> "$OUT_FILE" << 'EOF'

output "loadbalancer_vip" {
  description = "Load balancer VIP address"
  value       = module.loadbalancer.loadbalancer_vip_address
}
EOF
            ;;
        kubernetes)
            cat >> "$OUT_FILE" << 'EOF'

output "k8s_cluster_id" {
  description = "Kubernetes cluster ID"
  value       = module.kubernetes.cluster_id
}

output "k8s_kubeconfig" {
  description = "Kubeconfig (sensitive)"
  value       = module.kubernetes.kubeconfig
  sensitive   = true
}
EOF
            ;;
        cdn)
            cat >> "$OUT_FILE" << 'EOF'

output "cdn_cname" {
  description = "CDN CNAME"
  value       = module.cdn.cname
}
EOF
            ;;
        autoscaling)
            cat >> "$OUT_FILE" << 'EOF'

output "autoscaling_group_id" {
  description = "Auto scaling group ID"
  value       = module.autoscaling.autoscaling_group_id
}
EOF
            ;;
        dns)
            cat >> "$OUT_FILE" << 'EOF'

output "dns_nameservers" {
  description = "DNS nameservers"
  value       = module.dns.nameservers
}
EOF
            ;;
        container_registry)
            cat >> "$OUT_FILE" << 'EOF'

output "registry_url" {
  description = "Container registry URL"
  value       = module.container_registry.registry_url
}
EOF
            ;;
    esac
}

# ============================================================
# TFVARS EXAMPLE (config thông thường, KHÔNG chứa credentials)
# ============================================================
generate_tfvars_example() {
    local ENV=$1
    shift
    local modules=("$@")

    # Xác định output path theo project type
    if [ "${PROJECT_TYPE}" = "small" ]; then
        local TFVARS_FILE="terraform.tfvars.example"
    else
        local TFVARS_FILE="environments/$ENV/terraform.tfvars.example"
    fi

    # Default values
    SERVER_FLAVOR="1c_1g" ; DB_FLAVOR="1c_1g" ; ASG_FLAVOR="1c_1g"
    VPC_CIDR="10.0.0.0/16"
    PUBLIC_CIDRS='["10.0.1.0/24"]' ; PRIVATE_CIDRS='["10.0.11.0/24"]' ; VOLUME_SIZE=50

    case $ENV in
        dev|default)
            SERVER_FLAVOR="1c_1g" ; DB_FLAVOR="1c_1g" ; ASG_FLAVOR="1c_1g"
            VPC_CIDR="10.0.0.0/16"
            PUBLIC_CIDRS='["10.0.1.0/24"]' ; PRIVATE_CIDRS='["10.0.11.0/24"]' ; VOLUME_SIZE=50
            ;;
        staging|stag|uat)
            SERVER_FLAVOR="2c_2g" ; DB_FLAVOR="2c_2g" ; ASG_FLAVOR="1c_1g"
            VPC_CIDR="10.1.0.0/16"
            PUBLIC_CIDRS='["10.1.1.0/24"]' ; PRIVATE_CIDRS='["10.1.11.0/24"]' ; VOLUME_SIZE=100
            ;;
        prod|production)
            SERVER_FLAVOR="2c_4g" ; DB_FLAVOR="4c_4g" ; ASG_FLAVOR="2c_2g"
            VPC_CIDR="10.2.0.0/16"
            PUBLIC_CIDRS='["10.2.1.0/24"]' ; PRIVATE_CIDRS='["10.2.11.0/24"]' ; VOLUME_SIZE=200
            ;;
    esac

    cat > "$TFVARS_FILE" << EOF
# ================================================================
# terraform.tfvars.example
# Copy file này: cp terraform.tfvars.example terraform.tfvars
# File terraform.tfvars đã được .gitignore - không lo lộ secret!
# ================================================================

# --- CREDENTIALS ---
# Cách 1: Để trống ở đây, dùng biến môi trường thay thế (khuyến nghị)
#   source ../../scripts/setup-credentials.sh
#
# Cách 2: Điền trực tiếp vào đây (chỉ dùng local, KHÔNG commit git)
# auth_method   = "password"
# bizfly_email  = "your@email.com"
# bizfly_password  = "yourpassword"
# bizfly_project_id = "your-project-id"
#
# Hoặc dùng Application Credential:
# auth_method                  = "application_credential"
# bizfly_app_credential_id     = "your-app-cred-id"
# bizfly_app_credential_secret = "your-app-cred-secret"
# bizfly_project_id            = "your-project-id"

# --- GENERAL ---
region            = "HaNoi"     # HaNoi hoặc HoChiMinh
project_name      = "$PROJECT_NAME"
environment       = "$ENV"
availability_zone = "HN1"       # HN1, HN2, HCM1, HCM2
ssh_key_name      = "your-ssh-key-name"  # Tên key đã tạo trên dashboard
EOF

    for module in "${modules[@]}"; do
        case $module in
            network)
                cat >> "$TFVARS_FILE" << EOF

# --- NETWORK ---
vpc_cidr             = "$VPC_CIDR"
public_subnet_cidrs  = $PUBLIC_CIDRS
private_subnet_cidrs = $PRIVATE_CIDRS
EOF
                ;;
            server)
                cat >> "$TFVARS_FILE" << EOF

# --- SERVER ---
server_flavor_name    = "$SERVER_FLAVOR"
server_os_image_id    = "d17dc5d0-37df-4d4e-85dc-cef0ac739c1f"  # Ubuntu 22.04
server_root_disk_type = "SSD"
server_root_disk_size = 20
EOF
                ;;
            volume)
                cat >> "$TFVARS_FILE" << EOF

# --- VOLUME ---
volume_size          = $VOLUME_SIZE
volume_type          = "SSD"
volume_enable_backup = false
volume_backup_cron   = "0 2 * * *"
EOF
                ;;
            database)
                cat >> "$TFVARS_FILE" << EOF

# --- DATABASE ---
db_flavor_name       = "$DB_FLAVOR"
db_volume_size       = 20
db_datastore_type    = "MySQL"   # MySQL, PostgreSQL, MongoDB, Redis
db_datastore_version = "8.0"
db_backup_enable     = true
db_backup_retention  = 7
db_configurations    = {}
EOF
                ;;
            loadbalancer)
                cat >> "$TFVARS_FILE" << EOF

# --- LOAD BALANCER ---
lb_type          = "small"
lb_network_type  = "external"
lb_protocol      = "HTTP"
lb_protocol_port = 80
lb_algorithm     = "ROUND_ROBIN"
lb_backend_members = [
  # { address = "10.0.1.10", port = 80, weight = 1 }
]
EOF
                ;;
            kubernetes)
                cat >> "$TFVARS_FILE" << EOF

# --- KUBERNETES ---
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
                cat >> "$TFVARS_FILE" << EOF

# --- CDN ---
cdn_domain_name     = "cdn.example.com"
cdn_origin          = "origin.example.com"
cdn_origin_protocol = "http"
cdn_cache_time      = 3600
cdn_enable_https    = false
cdn_enable_gzip     = true
EOF
                ;;
            autoscaling)
                cat >> "$TFVARS_FILE" << EOF

# --- AUTO SCALING ---
asg_min_size         = 1
asg_max_size         = 5
asg_desired_capacity = 2
asg_flavor_name      = "$ASG_FLAVOR"
EOF
                ;;
            dns)
                cat >> "$TFVARS_FILE" << EOF

# --- DNS ---
dns_zone_name   = "example.com"
dns_description = "DNS zone for example.com"
dns_default_ttl = 3600
dns_records = [
  # { name = "www", type = "A", data = "1.2.3.4" },
  # { name = "@",   type = "A", data = "1.2.3.4" }
]
EOF
                ;;
            container_registry)
                # No additional tfvars needed
                ;;
        esac
    done
}

# ============================================================
# .GITIGNORE (đầy đủ)
# ============================================================
generate_gitignore() {
    cat > .gitignore << 'EOF'
# ================================================================
# Terraform - Files tự sinh (không cần commit)
# ================================================================
.terraform/
.terraform.lock.hcl
*.tfstate
*.tfstate.*
*.tfplan
terraform.tfplan
crash.log
crash.*.log
override.tf
override.tf.json
*_override.tf
*_override.tf.json

# ================================================================
# CREDENTIALS & SECRETS - QUAN TRỌNG: không bao giờ commit!
# ================================================================
*.tfvars
!*.tfvars.example

# Script chứa credentials thực
scripts/setup-credentials.sh

# Các file credential phổ biến
.env
.env.*
!.env.example
*.pem
*.key
*credentials*
*secrets*
*secret.json
*service-account*.json

# ================================================================
# IDE
# ================================================================
.idea/
.vscode/
*.swp
*.swo
.DS_Store
Thumbs.db

# ================================================================
# Logs & Cache
# ================================================================
*.log
.cache/
EOF
}

# ============================================================
# SCRIPTS (bao gồm setup-credentials.sh.example)
# ============================================================
generate_scripts() {
    # --- setup-credentials.sh.example ---
    cat > scripts/setup-credentials.sh.example << 'EOF'
#!/bin/bash
# ================================================================
# BizFly Cloud Credentials Setup
# ================================================================
# HƯỚNG DẪN:
#   1. Copy file này: cp setup-credentials.sh.example setup-credentials.sh
#   2. Điền thông tin thực vào setup-credentials.sh
#   3. Chạy: source scripts/setup-credentials.sh
#   4. File setup-credentials.sh đã được .gitignore - an toàn!
#
# Lấy thông tin tại: https://manage.bizflycloud.vn
# ================================================================

# ----------------------------------------------------------------
# CÁCH 1: Email + Password (đơn giản, cho local dev)
# ----------------------------------------------------------------
export TF_VAR_auth_method="password"
export TF_VAR_bizfly_email="your@email.com"
export TF_VAR_bizfly_password="yourpassword"
export TF_VAR_bizfly_project_id="your-project-id"
export TF_VAR_region="HaNoi"

# ----------------------------------------------------------------
# CÁCH 2: Application Credential (khuyến nghị cho CI/CD)
# Tạo tại: BizFly Dashboard → IAM → Application Credentials
# ----------------------------------------------------------------
# export TF_VAR_auth_method="application_credential"
# export TF_VAR_bizfly_app_credential_id="your-app-cred-id"
# export TF_VAR_bizfly_app_credential_secret="your-app-cred-secret"
# export TF_VAR_bizfly_project_id="your-project-id"
# export TF_VAR_region="HaNoi"

echo "✅ BizFly Cloud credentials đã được set!"
echo "   Auth method : $TF_VAR_auth_method"
echo "   Region      : $TF_VAR_region"
echo "   Project ID  : $TF_VAR_bizfly_project_id"
EOF
    chmod +x scripts/setup-credentials.sh.example

    # --- validate.sh ---
    cat > scripts/validate.sh << 'EOF'
#!/bin/bash
set -e

echo "🔍 Validating all environments..."
for env in dev staging prod; do
    echo "=== $env ==="
    cd "environments/$env"
    terraform fmt -check -diff || true
    terraform validate || true
    cd ../..
done
echo "✅ Validation complete"
EOF
    chmod +x scripts/validate.sh

    # --- plan.sh ---
    cat > scripts/plan.sh << 'EOF'
#!/bin/bash
set -e
ENV=${1:-dev}

if [ ! -f "scripts/setup-credentials.sh" ]; then
    echo "⚠️  Chưa có file credentials!"
    echo "   Chạy: cp scripts/setup-credentials.sh.example scripts/setup-credentials.sh"
    echo "   Sau đó điền thông tin và: source scripts/setup-credentials.sh"
    exit 1
fi

cd "environments/$ENV"
echo "📋 Planning environment: $ENV"
terraform plan -out=tfplan
echo "✅ Plan saved to environments/$ENV/tfplan"
EOF
    chmod +x scripts/plan.sh

    # --- apply.sh ---
    cat > scripts/apply.sh << 'EOF'
#!/bin/bash
set -e
ENV=${1:-dev}

if [ ! -f "scripts/setup-credentials.sh" ]; then
    echo "⚠️  Chưa có file credentials!"
    echo "   Chạy: cp scripts/setup-credentials.sh.example scripts/setup-credentials.sh"
    exit 1
fi

cd "environments/$ENV"
echo "🚀 Applying environment: $ENV"
terraform apply ${2:-tfplan}
echo "✅ Apply complete!"
EOF
    chmod +x scripts/apply.sh

    # --- destroy.sh ---
    cat > scripts/destroy.sh << 'EOF'
#!/bin/bash
set -e
ENV=${1:-dev}

echo "⚠️  Bạn sắp XÓA toàn bộ tài nguyên ở môi trường: $ENV"
read -p "Nhập 'yes' để xác nhận: " confirm
if [ "$confirm" != "yes" ]; then
    echo "❌ Hủy thao tác"
    exit 1
fi

cd "environments/$ENV"
terraform destroy
echo "✅ Destroy complete!"
EOF
    chmod +x scripts/destroy.sh
}
