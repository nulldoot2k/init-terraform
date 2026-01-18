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
NC='\033[0m' # No Color

# Functions
print_error() {
    echo -e "${RED}❌ $1${NC}"
}

print_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

print_info() {
    echo -e "${BLUE}ℹ️  $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

# Validate project name
if [ -z "$PROJECT_NAME" ]; then
    print_error "Vui lòng cung cấp tên dự án"
    echo "Sử dụng: ./init-terraform-project.sh <tên-dự-án>"
    exit 1
fi

# Tạo project ở thư mục CHA (ngoài terraform/)
PARENT_DIR="$(dirname "$SCRIPT_DIR")"
PROJECT_DIR="$PARENT_DIR/$PROJECT_NAME"

if [ -d "$PROJECT_DIR" ]; then
    print_error "Thư mục dự án '$PROJECT_NAME' đã tồn tại ở thư mục cha"
    exit 1
fi

# Provider selection
echo ""
echo "═══════════════════════════════════════════════════════"
echo "   TERRAFORM PROJECT INITIALIZER"
echo "═══════════════════════════════════════════════════════"
echo ""
echo "Chọn Cloud Provider:"
echo ""
echo "  1) BizFly Cloud"
echo "  2) AWS (Amazon Web Services)"
echo "  3) GCP (Google Cloud Platform)"
echo ""
read -p "Nhập lựa chọn (1-3): " PROVIDER_CHOICE

case $PROVIDER_CHOICE in
    1)
        PROVIDER="bizflycloud"
        print_info "Đã chọn: BizFly Cloud"
        ;;
    2)
        PROVIDER="aws"
        print_info "Đã chọn: AWS"
        ;;
    3)
        PROVIDER="gcp"
        print_info "Đã chọn: GCP"
        ;;
    *)
        print_error "Lựa chọn không hợp lệ"
        exit 1
        ;;
esac

# Module selection
echo ""
echo "───────────────────────────────────────────────────────"
echo "Chọn Modules cần tạo (nhập số, cách nhau bởi dấu cách hoặc dấu phẩy):"
echo ""

# Load provider script
PROVIDER_SCRIPT="$SCRIPT_DIR/providers/${PROVIDER}.sh"
if [ ! -f "$PROVIDER_SCRIPT" ]; then
    print_error "Không tìm thấy provider script: $PROVIDER_SCRIPT"
    exit 1
fi

source "$PROVIDER_SCRIPT"

display_available_modules

echo ""
read -p "Nhập lựa chọn (ví dụ: 1 2 3 hoặc 1,2,3): " MODULE_CHOICES_INPUT

# Xử lý input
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

echo ""
print_info "Đang khởi tạo dự án: $PROJECT_NAME"
print_info "Provider: $PROVIDER"
echo ""

# Tạo cấu trúc project ở thư mục cha
mkdir -p "$PROJECT_DIR"
cd "$PROJECT_DIR"

mkdir -p modules
mkdir -p environments/{dev,staging,prod}
mkdir -p scripts

# Export variables
export PROJECT_NAME
export PROVIDER
export SELECTED_MODULES

# Generate files
generate_root_files
generate_selected_modules "${SELECTED_MODULES[@]}"
generate_environments "${SELECTED_MODULES[@]}"

generate_gitignore
generate_scripts

print_success "Dự án đã được tạo thành công: $PROJECT_NAME"
echo ""
print_info "Bước tiếp theo:"
echo "  cd ../$PROJECT_NAME/environments/dev"
echo "  cp terraform.tfvars.example terraform.tfvars"
echo "  terraform init"
echo ""
