#!/usr/bin/env bash
# ============================================================
#  Hotdog Rejoin Tool - Termux Installer
#  ใช้งาน:
#    bash setup.sh                 # ติดตั้ง + เปิดโปรแกรมทันที
#    bash setup.sh --no-run        # ติดตั้งอย่างเดียว
#    bash setup.sh --with-apk      # ติดตั้ง + ไอคอน Hotdog Rejoin (ต้องมี root)
#    curl -fsSL <URL>/setup.sh | bash
# ============================================================
set -euo pipefail

# >>> แก้ลิงก์นี้เป็น URL ตรงของไฟล์ main (Raw GitHub / CDN ของคุณ)
MAIN_URL="${MAIN_URL:-https://raw.githubusercontent.com/DevD-Z/hotdog./refs/heads/main/main}"
APK_URL="${APK_URL:-https://raw.githubusercontent.com/DevD-Z/hotdog./refs/heads/main/HotdogLauncher.apk}"

INSTALL_DIR="${INSTALL_DIR:-$HOME/hotdog}"
BIN_PATH="$INSTALL_DIR/main"
RUN_AFTER=1
INSTALL_APK=0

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
        --with-apk) INSTALL_APK=1 ;;
        --url=*)  MAIN_URL="${arg#*=}" ;;
        -h|--help)
            echo "วิธีใช้: bash setup.sh [--no-run] [--with-apk] [--url=URL]"
            echo "  --no-run     ติดตั้งอย่างเดียว ไม่เปิดโปรแกรม"
            echo "  --with-apk   ติดตั้งไอคอน Hotdog Rejoin (ต้องมี root)"
            echo "  --url=URL    ระบุ URL ของไฟล์ main แทนค่าที่ตั้งไว้ในไฟล์"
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

LOCAL_SEARCH_PATHS=()
if [ -n "${MAIN_SRC:-}" ]; then
    LOCAL_SEARCH_PATHS+=("$MAIN_SRC")
fi
if [ -n "$SCRIPT_DIR" ]; then
    LOCAL_SEARCH_PATHS+=("$SCRIPT_DIR/main")
fi

FALLBACK_SEARCH_PATHS=(
    "$HOME/main"
    "$HOME/storage/downloads/main"
    "/sdcard/Download/main"
    "/sdcard/Downloads/main"
    "/storage/emulated/0/Download/main"
    "$HOME/hotdog/main"
)

find_in_paths() {
    local p
    for p in "$@"; do
        if [ -f "$p" ]; then
            echo "$p"
            return 0
        fi
    done
    return 1
}

SRC="$(find_in_paths "${LOCAL_SEARCH_PATHS[@]}" || true)"

# ถ้าไม่ได้ระบุ MAIN_SRC / ไฟล์ข้าง setup.sh และตั้ง MAIN_URL จริงไว้ -> ดาวน์โหลดเวอร์ชันล่าสุดเสมอ
# เพื่อไม่ให้หยิบ $HOME/hotdog/main เวอร์ชันเก่าที่ค้างอยู่มาใช้ซ้ำ
CLEANUP=""
if [ -z "$SRC" ]; then
    if [[ "$MAIN_URL" != *"YOUR_GITHUB_USER"* ]]; then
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
        if curl -fL --retry 3 --connect-timeout 20 $CURL_PROGRESS \
            -o "$INSTALL_DIR/main.part" "$MAIN_URL"; then
            SRC="$INSTALL_DIR/main.part"
            CLEANUP="1"
        else
            rm -f "$INSTALL_DIR/main.part"
            warn "ดาวน์โหลดจาก MAIN_URL ไม่สำเร็จ กำลังค้นหาไฟล์ในเครื่อง..."
        fi
    fi
fi

if [ -z "$SRC" ]; then
    SRC="$(find_in_paths "${FALLBACK_SEARCH_PATHS[@]}" || true)"
    if [ -z "$SRC" ] && [ ! -d "$HOME/storage" ] && command -v termux-setup-storage >/dev/null 2>&1; then
        info "กำลังขอสิทธิ์เข้าถึง Storage... (กด Allow บนหน้าจอ)"
        termux-setup-storage || true
        sleep 2
        SRC="$(find_in_paths "${FALLBACK_SEARCH_PATHS[@]}" || true)"
    fi
fi

if [ -z "$SRC" ]; then
    err "ไม่พบไฟล์ main ในเครื่องและดาวน์โหลดไม่สำเร็จ"
    echo "    วิธีแก้: วางไฟล์ main ไว้โฟลเดอร์เดียวกับ setup.sh"
    echo "    หรือวางที่ /sdcard/Download/main"
    echo "    หรือแก้ตัวแปร MAIN_URL ใน setup.sh ให้เป็นลิงก์จริง"
    exit 1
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

# ---------- เตรียมสิทธิ์ Storage และโฟลเดอร์ Download ----------
grant_termux_storage_root() {
    if [ "$(id -u)" = "0" ]; then
        pm grant com.termux android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1 || true
        pm grant com.termux android.permission.WRITE_EXTERNAL_STORAGE >/dev/null 2>&1 || true
        appops set com.termux MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1 || true
    elif command -v su >/dev/null 2>&1; then
        su -c "pm grant com.termux android.permission.READ_EXTERNAL_STORAGE; pm grant com.termux android.permission.WRITE_EXTERNAL_STORAGE; appops set com.termux MANAGE_EXTERNAL_STORAGE allow" >/dev/null 2>&1 || true
    fi
}

grant_termux_storage_root
if [ ! -d "$HOME/storage/downloads" ] && command -v termux-setup-storage >/dev/null 2>&1; then
    info "กำลังตั้งค่าสิทธิ์ Storage (/storage/downloads)..."
    termux-setup-storage </dev/null >/dev/null 2>&1 || true
    sleep 1
fi

# ---------- สร้างคำสั่งลัด hotdog ----------
mkdir -p "$PREFIX/bin"
cat > "$LAUNCHER" <<LAUNCHER_EOF
#!$PREFIX/bin/bash
export PREFIX="\${PREFIX:-$PREFIX}"
export HOME="\${HOME:-$HOME}"
export PATH="\$PREFIX/bin:/system/bin:/system/xbin:/vendor/bin:\$PATH"
export LD_LIBRARY_PATH="\$PREFIX/lib:\${LD_LIBRARY_PATH:-}"
export TMPDIR="\$PREFIX/tmp"
export TERM="\${TERM:-xterm-256color}"

# ยกระดับสิทธิ์เป็น root (su) อัตโนมัติเพื่อให้เข้าถึง /data/data/<package> ได้
if [ "\$(id -u)" != "0" ] && [ "\${HOTDOG_NO_SU:-0}" != "1" ] && command -v su >/dev/null 2>&1; then
    if su -c true >/dev/null 2>&1; then
        QUOTED_ARGS=""
        if [ "\$#" -gt 0 ]; then
            printf -v QUOTED_ARGS ' %q' "\$@"
        fi
        exec su -c "export PREFIX='\$PREFIX' HOME='\$HOME' PATH='\$PREFIX/bin:/system/bin:/system/xbin:/vendor/bin' LD_LIBRARY_PATH='\$PREFIX/lib' TMPDIR='\$PREFIX/tmp' TERM='\$TERM'; exec '\$PREFIX/bin/bash' '$LAUNCHER'\$QUOTED_ARGS"
    else
        echo -e "\033[1;33m[!] ขอสิทธิ์ Root (su) ไม่สำเร็จ — เปิดแบบสิทธิ์ปกติ\033[0m" >&2
        export HOTDOG_NO_SU=1
    fi
fi

WORKDIR=""
for d in "/storage/emulated/0/Download" "\$HOME/storage/downloads" "/sdcard/Download"; do
    if [ -d "\$d" ] && [ -w "\$d" ]; then
        WORKDIR="\$d"
        break
    fi
done

if [ -z "\$WORKDIR" ]; then
    if command -v termux-setup-storage >/dev/null 2>&1; then
        termux-setup-storage </dev/null >/dev/null 2>&1 || true
        sleep 2
    fi
    for d in "\$HOME/storage/downloads" "/storage/emulated/0/Download" "/sdcard/Download"; do
        if [ -d "\$d" ] && [ -w "\$d" ]; then
            WORKDIR="\$d"
            break
        fi
    done
fi

if [ -z "\$WORKDIR" ]; then
    echo -e "\033[1;33m[!] ยังไม่มีสิทธิ์เขียนโฟลเดอร์ Download — กรุณากด Allow Storage แล้วเปิดใหม่\033[0m" >&2
    WORKDIR="$INSTALL_DIR"
else
    for f in .key_auth_key license_key.json Config.json Account.txt VipServer_Link.txt BlockedAccounts.json cookie.txt; do
        if [ -f "$INSTALL_DIR/\$f" ] && [ ! -e "\$WORKDIR/\$f" ]; then
            mv "$INSTALL_DIR/\$f" "\$WORKDIR/\$f" 2>/dev/null || cp -f "$INSTALL_DIR/\$f" "\$WORKDIR/\$f" 2>/dev/null || true
        fi
    done
    for f in "$INSTALL_DIR/"*.lua; do
        [ -e "\$f" ] || continue
        b="\$(basename "\$f")"
        if [ ! -e "\$WORKDIR/\$b" ]; then
            mv "\$f" "\$WORKDIR/\$b" 2>/dev/null || cp -f "\$f" "\$WORKDIR/\$b" 2>/dev/null || true
        fi
    done
fi

cd "\$WORKDIR" || exit 1
exec "$BIN_PATH" "\$@"
LAUNCHER_EOF
chmod 755 "$LAUNCHER"
ok "สร้างคำสั่งลัด: hotdog (ทำงานในโฟลเดอร์ Download)"

# ---------- อนุญาตให้ APK launcher สั่งรันคำสั่งใน Termux ----------
TERMUX_PROPS="$HOME/.termux/termux.properties"
mkdir -p "$HOME/.termux"
if ! grep -qE '^[[:space:]]*allow-external-apps[[:space:]]*=' "$TERMUX_PROPS" 2>/dev/null; then
    echo 'allow-external-apps = true' >> "$TERMUX_PROPS"
    ok "เปิด allow-external-apps สำหรับ APK launcher"
fi
if command -v termux-reload-settings >/dev/null 2>&1; then
    termux-reload-settings >/dev/null 2>&1 || true
fi

# ---------- ติดตั้ง APK launcher (ตัวเลือก --with-apk) ----------
if [ "$INSTALL_APK" -eq 1 ]; then
    APK_FILE="$TMPDIR/HotdogLauncher.apk"
    info "กำลังดาวน์โหลด HotdogLauncher.apk..."
    # Keep the public setup command stable while avoiding cached launcher releases.
    APK_SEPARATOR="?"
    if [[ "$APK_URL" == *"?"* ]]; then APK_SEPARATOR="&"; fi
    APK_DOWNLOAD_URL="${APK_URL}${APK_SEPARATOR}hotdog_update=$(date +%s)-${RANDOM}"
    if curl -fL --retry 2 -sS -H 'Cache-Control: no-cache' -o "$APK_FILE" "$APK_DOWNLOAD_URL"; then
        ok "ดาวน์โหลด APK สำเร็จ ($(wc -c < "$APK_FILE" | tr -d ' ') bytes)"
        if [ "$(id -u)" = "0" ]; then
            if pm install -r "$APK_FILE" >/dev/null 2>&1; then
                ok "ติดตั้ง hotdog. rejoin สำเร็จ"
                pm grant com.hotdog.rejoin com.termux.permission.RUN_COMMAND >/dev/null 2>&1 || true
                rm -f "$APK_FILE"
            else
                warn "ติดตั้ง APK ไม่สำเร็จ (อาจถูก Play Protect บล็อก) — ไฟล์อยู่ที่ $APK_FILE"
            fi
        elif command -v su >/dev/null 2>&1; then
            if su -c "pm install -r '$APK_FILE'" >/dev/null 2>&1; then
                ok "ติดตั้ง hotdog. rejoin สำเร็จ"
                su -c "pm grant com.hotdog.rejoin com.termux.permission.RUN_COMMAND" >/dev/null 2>&1 || true
                rm -f "$APK_FILE"
            else
                warn "ติดตั้ง APK ไม่สำเร็จ (root ถูกปฏิเสธ) — ไฟล์อยู่ที่ $APK_FILE"
            fi
        else
            SHARED="/sdcard/Download"
            if [ -d "$HOME/storage/downloads" ]; then
                SHARED="$HOME/storage/downloads"
            fi
            if cp "$APK_FILE" "$SHARED/HotdogLauncher.apk" 2>/dev/null; then
                warn "ไม่พบ root — เปิดตัวจัดการไฟล์แล้วติดตั้ง: $SHARED/HotdogLauncher.apk"
            else
                warn "ไม่พบ root — ไฟล์ APK อยู่ที่: $APK_FILE"
            fi
        fi
    else
        warn "ดาวน์โหลด APK ไม่สำเร็จ (ตรวจสอบ APK_URL)"
    fi
fi

echo
ok "ตั้งค่าโปรแกรมเสร็จแล้ว (ผลติดตั้ง APK ดูข้อความด้านบน)"
echo -e "    เปิดโปรแกรมครั้งต่อไปด้วยคำสั่ง: ${C_INFO}hotdog${C_RESET}"
echo

# ---------- เปิดโปรแกรม ----------
if [ "$RUN_AFTER" -eq 1 ]; then
    if [ ! -t 0 ] && [ -t 1 ] && [ -r /dev/tty ]; then
        exec "$LAUNCHER" </dev/tty
    else
        exec "$LAUNCHER"
    fi
fi
