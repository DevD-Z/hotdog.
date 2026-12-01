#!/usr/bin/env bash
# ============================================================
#  Hotdog Rejoin Tool - Termux Installer
#  ใช้งาน:
#    bash setup.sh                 # ติดตั้ง + เปิดโปรแกรมทันที
#    bash setup.sh --no-run        # ติดตั้งอย่างเดียว
#    curl -fsSL <URL>/setup.sh | bash
# ============================================================
set -euo pipefail

# >>> แก้ลิงก์นี้เป็น URL ตรงของไฟล์ main (Raw GitHub / CDN ของคุณ)
MAIN_URL="${MAIN_URL:-https://raw.githubusercontent.com/DevD-Z/hotdog./refs/heads/main/main}"

INSTALL_DIR="${INSTALL_DIR:-$HOME/hotdog}"
BIN_PATH="$INSTALL_DIR/main"
RUN_AFTER=1

C_RESET=$'\033[0m'
C_INFO=$'\033[1;36m'
C_OK=$'\033[1;32m'
C_WARN=$'\033[1;33m'
C_ERR=$'\033[1;31m'

info() { echo -e "${C_INFO}[+] $*${C_RESET}"; }
ok()   { echo -e "${C_OK}[✓] $*${C_RESET}"; }
warn() { echo -e "${C_WARN}[!] $*${C_RESET}"; }
err()  { echo -e "${C_ERR}[-] $*${C_RESET}" >&2; }

for arg in "$@"; do
    case "$arg" in
        --no-run) RUN_AFTER=0 ;;
        --url=*)  MAIN_URL="${arg#*=}" ;;
        -h|--help)
            echo "วิธีใช้: bash setup.sh [--no-run] [--url=URL]"
            echo "  --no-run    ติดตั้งอย่างเดียว ไม่เปิดโปรแกรม"
            echo "  --url=URL   ระบุ URL ของไฟล์ main แทนค่าที่ตั้งไว้ในไฟล์"
            exit 0
            ;;
        *) err "ไม่รู้จักตัวเลือก: $arg"; exit 1 ;;
    esac
done

# ---------- ตรวจสอบว่าเป็น Termux ----------
if [ -z "${PREFIX:-}" ] || [ ! -d "${PREFIX:-/nonexistent}" ]; then
    err "กรุณารันคำสั่งนี้ในแอป Termux เท่านั้น"
    exit 1
fi
LAUNCHER="$PREFIX/bin/hotdog"

# ---------- ตรวจสอบสถาปัตยกรรม ----------
ARCH="$(uname -m)"
case "$ARCH" in
    aarch64|arm64) ok "สถาปัตยกรรม: $ARCH (รองรับ)" ;;
    *) err "ไม่รองรับสถาปัตยกรรมนี้: $ARCH (ต้องเป็น aarch64/arm64)"; exit 1 ;;
esac

# ---------- หาไฟล์ main ----------
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]:-}" ]; then
    SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
fi

SEARCH_PATHS=()
if [ -n "${MAIN_SRC:-}" ]; then
    SEARCH_PATHS+=("$MAIN_SRC")
fi
if [ -n "$SCRIPT_DIR" ]; then
    SEARCH_PATHS+=("$SCRIPT_DIR/main")
fi
SEARCH_PATHS+=(
    "$HOME/main"
    "$HOME/hotdog/main"
    "$HOME/storage/downloads/main"
    "/sdcard/Download/main"
    "/sdcard/Downloads/main"
    "/storage/emulated/0/Download/main"
)

find_main() {
    local p
    for p in "${SEARCH_PATHS[@]}"; do
        if [ -f "$p" ]; then
            echo "$p"
            return 0
        fi
    done
    return 1
}

SRC="$(find_main || true)"

# ถ้ายังไม่พบ ลองขอสิทธิ์ Storage แล้วค้นอีกรอบ
if [ -z "$SRC" ] && [ ! -d "$HOME/storage" ] && command -v termux-setup-storage >/dev/null 2>&1; then
    info "กำลังขอสิทธิ์เข้าถึง Storage... (กด Allow บนหน้าจอ)"
    termux-setup-storage || true
    sleep 2
    SRC="$(find_main || true)"
fi

# ---------- ดาวน์โหลดถ้าไม่มีไฟล์ในเครื่อง ----------
CLEANUP=""
if [ -z "$SRC" ]; then
    if [[ "$MAIN_URL" == *"YOUR_GITHUB_USER"* ]]; then
        err "ไม่พบไฟล์ main ในเครื่อง และยังไม่ได้ตั้งค่า MAIN_URL"
        echo "    วิธีแก้: วางไฟล์ main ไว้โฟลเดอร์เดียวกับ setup.sh"
        echo "    หรือวางที่ /sdcard/Download/main"
        echo "    หรือแก้ตัวแปร MAIN_URL ใน setup.sh ให้เป็นลิงก์จริง"
        exit 1
    fi
    if ! command -v curl >/dev/null 2>&1; then
        info "กำลังติดตั้ง curl..."
        pkg update -y && pkg install -y curl
    fi
    info "กำลังดาวน์โหลด main..."
    mkdir -p "$INSTALL_DIR"
    if [ -t 2 ]; then
        CURL_PROGRESS="--progress-bar"
    else
        CURL_PROGRESS="-sS"
    fi
    curl -fL --retry 3 --connect-timeout 20 $CURL_PROGRESS \
        -o "$INSTALL_DIR/main.part" "$MAIN_URL"
    SRC="$INSTALL_DIR/main.part"
    CLEANUP="1"
fi

# ---------- ตรวจสอบไฟล์ ----------
SIZE="$(wc -c < "$SRC" | tr -d ' ')"
MAGIC="$(head -c 4 "$SRC" | od -An -tx1 | tr -d ' \n')"
if [ "$MAGIC" != "7f454c46" ]; then
    if [ -n "$CLEANUP" ]; then rm -f "$SRC"; fi
    err "ไฟล์ main ไม่ถูกต้อง (ไม่ใช่ ELF binary) — ตรวจสอบลิงก์/ไฟล์อีกครั้ง"
    exit 1
fi
if [ "$SIZE" -lt 1000000 ]; then
    if [ -n "$CLEANUP" ]; then rm -f "$SRC"; fi
    err "ไฟล์ main เล็กผิดปกติ ($SIZE bytes) — อาจดาวน์โหลดไม่ครบ"
    exit 1
fi
ok "ตรวจสอบไฟล์ main ผ่าน ($SIZE bytes)"

# ---------- ติดตั้ง ----------
mkdir -p "$INSTALL_DIR"
if [ "$SRC" != "$BIN_PATH" ]; then
    info "กำลังติดตั้งไปที่ $INSTALL_DIR ..."
    cp -f "$SRC" "$BIN_PATH"
fi
chmod 755 "$BIN_PATH"
if [ -n "$CLEANUP" ]; then rm -f "$SRC"; fi
ok "ติดตั้งไฟล์หลักสำเร็จ"

# ---------- สร้างคำสั่งลัด hotdog ----------
mkdir -p "$PREFIX/bin"
cat > "$LAUNCHER" <<'LAUNCHER_EOF'
#!/usr/bin/env bash
cd "$HOME/hotdog" || exit 1
exec ./main "$@"
LAUNCHER_EOF
chmod 755 "$LAUNCHER"
ok "สร้างคำสั่งลัด: hotdog"

echo
ok "ติดตั้งเสร็จสมบูรณ์!"
echo -e "    เปิดโปรแกรมครั้งต่อไปด้วยคำสั่ง: ${C_INFO}hotdog${C_RESET}"
echo

# ---------- เปิดโปรแกรม ----------
if [ "$RUN_AFTER" -eq 1 ]; then
    cd "$INSTALL_DIR"
    exec ./main
fi
