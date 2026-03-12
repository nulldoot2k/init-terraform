#!/bin/bash

# Terraform Project Deleter
# Usage: ./delete-terraform-project.sh <project-name>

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
# Validate input
# ================================================================
if [ -z "$PROJECT_NAME" ]; then
    print_error "Vui lòng cung cấp tên dự án"
    echo "Sử dụng: ./delete-terraform-project.sh <tên-dự-án>"
    exit 1
fi

# Resolve project path (cùng logic với init-terraform-project.sh)
PARENT_DIR="$(dirname "$SCRIPT_DIR")"
PROJECT_DIR="$PARENT_DIR/$PROJECT_NAME"

echo ""
echo "═══════════════════════════════════════════════════════"
echo "   TERRAFORM PROJECT DELETER"
echo "═══════════════════════════════════════════════════════"
echo ""

# ================================================================
# Kiểm tra dự án có tồn tại không
# ================================================================
if [ ! -d "$PROJECT_DIR" ]; then
    print_warning "Dự án '$PROJECT_NAME' không tồn tại tại: $PROJECT_DIR"
    print_info "Bỏ qua, không có gì để xóa."
    echo ""
    exit 0
fi

# ================================================================
# Hiển thị thông tin trước khi xóa
# ================================================================
print_info "Tìm thấy dự án tại: $PROJECT_DIR"
echo ""

# ================================================================
# Cảnh báo nếu còn tfstate (tài nguyên cloud có thể vẫn đang chạy)
# ================================================================
TFSTATE_FILES=$(find "$PROJECT_DIR" -name "*.tfstate" 2>/dev/null | grep -v ".backup" || true)
if [ -n "$TFSTATE_FILES" ]; then
    echo ""
    print_warning "PHÁT HIỆN FILE TFSTATE!"
    print_warning "Điều này có nghĩa là tài nguyên cloud có thể ĐANG CHẠY."
    echo ""
    echo "  File tfstate tìm thấy:"
    echo "$TFSTATE_FILES" | while read -r f; do echo "    - $f"; done
    echo ""
    print_warning "Hãy chạy 'terraform destroy' trong từng environment trước khi xóa project!"
    echo ""
    read -p "Bạn có chắc muốn tiếp tục xóa project (kể cả tfstate)? [yes/N]: " confirm_tfstate
    if [ "$confirm_tfstate" != "yes" ]; then
        print_info "Hủy thao tác. Dự án được giữ nguyên."
        exit 0
    fi
fi

# ================================================================
# Xác nhận xóa
# ================================================================
print_warning "Bạn sắp XÓA VĨNH VIỄN dự án: $PROJECT_NAME"
print_warning "Đường dẫn: $PROJECT_DIR"
echo ""
read -p "Nhập tên dự án để xác nhận ('$PROJECT_NAME'): " confirm_name

if [ "$confirm_name" != "$PROJECT_NAME" ]; then
    print_error "Tên không khớp. Hủy thao tác."
    exit 1
fi

# ================================================================
# Xóa dự án
# ================================================================
echo ""
print_info "Đang xóa dự án '$PROJECT_NAME'..."

rm -rf "$PROJECT_DIR"

# Xác nhận đã xóa
if [ ! -d "$PROJECT_DIR" ]; then
    echo ""
    print_success "Dự án '$PROJECT_NAME' đã được xóa thành công!"
    print_info "Đường dẫn: $PROJECT_DIR"
else
    print_error "Không thể xóa dự án. Kiểm tra quyền truy cập thư mục."
    exit 1
fi

echo ""
