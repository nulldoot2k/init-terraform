#!/bin/bash

# Terraform Project Initializer
# Usage: ./init-terraform-project.sh <project-name>

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_NAME=$1

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_error()   { echo -e "${RED}❌ $1${NC}"; }
print_success() { echo -e "${GREEN}✅ $1${NC}"; }
print_info()    { echo -e "${BLUE}ℹ️  $1${NC}"; }
print_warning() { echo -e "${YELLOW}⚠️  $1${NC}"; }

# ================================================================
# Validate project name
# ================================================================
if [ -z "$PROJECT_NAME" ]; then
    print_error "Vui lòng cung cấp tên dự án"
    echo "Sử dụng: ./init-terraform-project.sh <tên-dự-án>"
    exit 1
fi

PARENT_DIR="$(dirname "$SCRIPT_DIR")"
PROJECT_DIR="$PARENT_DIR/$PROJECT_NAME"

if [ -d "$PROJECT_DIR" ]; then
    print_error "Thư mục dự án '$PROJECT_NAME' đã tồn tại ở thư mục cha"
    exit 1
fi

# ================================================================
echo ""
echo "═══════════════════════════════════════════════════════"
echo "   TERRAFORM PROJECT INITIALIZER"
echo "═══════════════════════════════════════════════════════"
echo ""

# ================================================================
# BƯỚC 1: Chọn Cloud Provider
# ================================================================
echo "Chọn Cloud Provider:"
echo ""
echo "  1) BizFly Cloud"
echo "  2) AWS (Amazon Web Services)"
echo "  3) GCP (Google Cloud Platform)"
echo ""
read -p "Nhập lựa chọn (1-3): " PROVIDER_CHOICE

case $PROVIDER_CHOICE in
    1) PROVIDER="bizflycloud" ; print_info "Đã chọn: BizFly Cloud" ;;
    2) PROVIDER="aws"         ; print_info "Đã chọn: AWS" ;;
    3) PROVIDER="gcp"         ; print_info "Đã chọn: GCP" ;;
    *)
        print_error "Lựa chọn không hợp lệ"
        exit 1
        ;;
esac

# ================================================================
# BƯỚC 2: Chọn quy mô dự án
# ================================================================
echo ""
echo "───────────────────────────────────────────────────────"
echo "Chọn quy mô dự án:"
echo ""
echo "  1) Vừa và nhỏ  — 1 môi trường, cấu trúc đơn giản"
echo "  2) Mở rộng     — Nhiều môi trường, hỗ trợ modules tái sử dụng"
echo ""
read -p "Nhập lựa chọn (1-2): " SIZE_CHOICE

case $SIZE_CHOICE in
    1)
        PROJECT_TYPE="small"
        ENVIRONMENTS=("default")
        print_info "Quy mô: Vừa và nhỏ (1 môi trường)"
        ;;
    2)
        PROJECT_TYPE="large"
        echo ""
        echo "  Nhập tên các môi trường, cách nhau bởi dấu phẩy."
        echo "  Ví dụ: dev,staging,prod  hoặc  prod,uat"
        echo ""
        read -p "Tên môi trường: " ENV_INPUT

        # Parse: tách bởi dấu phẩy, trim spaces, bỏ trống
        IFS=',' read -ra RAW_ENVS <<< "$ENV_INPUT"
        ENVIRONMENTS=()
        for env in "${RAW_ENVS[@]}"; do
            env_trimmed="$(echo "$env" | tr -d '[:space:]')"
            [[ -z "$env_trimmed" ]] && continue
            ENVIRONMENTS+=("$env_trimmed")
        done

        if [ ${#ENVIRONMENTS[@]} -eq 0 ]; then
            print_error "Không có tên môi trường hợp lệ"
            exit 1
        fi

        print_info "Môi trường: ${ENVIRONMENTS[*]}"
        ;;
    *)
        print_error "Lựa chọn không hợp lệ"
        exit 1
        ;;
esac

# ================================================================
# BƯỚC 3: Chọn Modules
# ================================================================
echo ""
echo "───────────────────────────────────────────────────────"
echo "Chọn Modules cần tạo (nhập số, cách nhau bởi dấu cách hoặc dấu phẩy):"
echo ""

PROVIDER_SCRIPT="$SCRIPT_DIR/providers/${PROVIDER}.sh"
if [ ! -f "$PROVIDER_SCRIPT" ]; then
    print_error "Không tìm thấy provider script: $PROVIDER_SCRIPT"
    exit 1
fi

source "$PROVIDER_SCRIPT"

display_available_modules

echo ""
read -p "Nhập lựa chọn (ví dụ: 1 2 3 hoặc 1,2,3): " MODULE_CHOICES_INPUT

MODULE_CHOICES=$(echo "$MODULE_CHOICES_INPUT" | tr ',' ' ' | tr -s ' ')

SELECTED_MODULES=()
for choice in $MODULE_CHOICES; do
    [[ -z "$choice" ]] && continue
    if validate_module_choice "$choice"; then
        module_name=$(get_module_name "$choice")
        SELECTED_MODULES+=("$module_name")
    else
        print_warning "Bỏ qua lựa chọn không hợp lệ: $choice"
    fi
done

if [ ${#SELECTED_MODULES[@]} -eq 0 ]; then
    print_error "Không có module nào được chọn hợp lệ"
    exit 1
fi

echo ""
print_info "Modules đã chọn: ${SELECTED_MODULES[*]}"

# ================================================================
# BƯỚC 4: Tạo cấu trúc thư mục
# ================================================================
echo ""
print_info "Đang khởi tạo dự án: $PROJECT_NAME"
print_info "Provider   : $PROVIDER"
print_info "Quy mô     : $PROJECT_TYPE"
if [ "$PROJECT_TYPE" = "large" ]; then
    print_info "Môi trường : ${ENVIRONMENTS[*]}"
fi
echo ""

mkdir -p "$PROJECT_DIR"
cd "$PROJECT_DIR"

mkdir -p scripts

if [ "$PROJECT_TYPE" = "small" ]; then
    # Cấu trúc phẳng — không cần modules/ hay environments/
    : # thư mục gốc đã tạo, files sẽ tạo thẳng ở đây
else
    # Cấu trúc mở rộng
    mkdir -p modules
    for env in "${ENVIRONMENTS[@]}"; do
        mkdir -p "environments/$env"
    done
fi

# ================================================================
# Export variables để provider script dùng
# ================================================================
export PROJECT_NAME
export PROVIDER
export PROJECT_TYPE
export SELECTED_MODULES
export ENVIRONMENTS

# ================================================================
# BƯỚC 5: Generate files
# ================================================================
generate_root_files
generate_gitignore
generate_scripts

if [ "$PROJECT_TYPE" = "small" ]; then
    generate_simple_structure "${SELECTED_MODULES[@]}"
else
    generate_selected_modules "${SELECTED_MODULES[@]}"
    generate_environments "${ENVIRONMENTS[@]}" -- "${SELECTED_MODULES[@]}"
fi

# ================================================================
# Hướng dẫn bước tiếp theo
# ================================================================
print_success "Dự án '$PROJECT_NAME' đã được tạo thành công!"
echo ""
print_info "Bước tiếp theo:"

if [ "$PROJECT_TYPE" = "small" ]; then
    echo "  cd ../$PROJECT_NAME"
    echo "  cp terraform.tfvars.example terraform.tfvars"
    echo "  source scripts/setup-credentials.sh"
    echo "  terraform init"
else
    FIRST_ENV="${ENVIRONMENTS[0]}"
    echo "  cd ../$PROJECT_NAME/environments/$FIRST_ENV"
    echo "  cp terraform.tfvars.example terraform.tfvars"
    echo "  source ../../scripts/setup-credentials.sh"
    echo "  terraform init"
fi
echo ""
