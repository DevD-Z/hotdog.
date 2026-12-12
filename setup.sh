#!/bin/bash
set -e

# ==========================================
#  hotdog. - Termux 1-Command Setup
# ==========================================
REPO_RAW="${HOTDOG_RAW:-https://raw.githubusercontent.com/DevD-Z/hotdog./main}"
MAIN_URL="${MAIN_URL:-$REPO_RAW/main}"
APK_URL="${APK_URL:-$REPO_RAW/HotdogControl.apk}"

INSTALL_DIR="$HOME/hotdog"
BIN_PATH="$INSTALL_DIR/main"
SHORTCUT_PATH="$PREFIX/bin/hotdog"
APK_DST="/sdcard/Download/HotdogControl.apk"
NO_RUN=0

for arg in "$@"; do
    case "$arg" in
        --no-run) NO_RUN=1 ;;
    esac
done

SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || true)"
fi

echo -e "\033[1;36m==========================================\033[0m"
echo -e "\033[1;33m   hotdog. - Auto Setup & Run\033[0m"
echo -e "\033[1;36m==========================================\033[0m"

# 1. ตรวจสอบสถาปัตยกรรม CPU
ARCH=$(dpkg --print-architecture 2>/dev/null || uname -m)
case "$ARCH" in
    aarch64|arm64)
        echo -e "\033[1;32m[+] CPU Architecture: $ARCH (Supported)\033[0m"
        ;;
    *)
        echo -e "\033[1;31m[-] ไม่รองรับสถาปัตยกรรมนี้: $ARCH (รองรับเฉพาะ aarch64 / arm64)\033[0m"
        exit 1
        ;;
esac

# 2. ขอสิทธิ์ Storage (ถ้ายังไม่ได้ตั้งค่า)
if [ ! -d "$HOME/storage" ]; then
    echo -e "\033[1;34m[+] กำลังขอสิทธิ์เข้าถึง Storage... (กด Allow บนหน้าจอ)\033[0m"
    termux-setup-storage || true
    sleep 2
fi

# 3. ตรวจสอบ curl
if ! command -v curl >/dev/null 2>&1; then
    echo -e "\033[1;34m[+] กำลังติดตั้ง curl...\033[0m"
    pkg update -y && pkg install -y curl
fi

# 4. เปิดสิทธิ์ allow-external-apps สำหรับ HotdogControl APK (Direct CLI)
mkdir -p "$HOME/.termux"
TERMUX_PROPS="$HOME/.termux/termux.properties"
if ! grep -Eq '^\s*allow-external-apps\s*=\s*true' "$TERMUX_PROPS" 2>/dev/null; then
    echo "allow-external-apps = true" >> "$TERMUX_PROPS"
    command -v termux-reload-settings >/dev/null 2>&1 && termux-reload-settings || true
    echo -e "\033[1;32m[+] เปิด allow-external-apps = true สำหรับแอป HotdogControl แล้ว\033[0m"
fi

# 5. เตรียมโฟลเดอร์ติดตั้ง
mkdir -p "$INSTALL_DIR"
cd "$INSTALL_DIR"

# Stage and verify both files in private storage before updating the installation.
STAGE=$(mktemp -d "$INSTALL_DIR/.install.XXXXXXXX")
cleanup_install() {
    rm -f "$STAGE/main" "$STAGE/HotdogControl.apk" "$STAGE/version.json"
    rmdir "$STAGE" 2>/dev/null || true
}
trap cleanup_install EXIT
if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/main" ] && [ -f "$SCRIPT_DIR/HotdogControl.apk" ] && [ -f "$SCRIPT_DIR/version.json" ]; then
    cp "$SCRIPT_DIR/main" "$SCRIPT_DIR/HotdogControl.apk" "$SCRIPT_DIR/version.json" "$STAGE/"
else
    curl -fsSL --retry 3 "$REPO_RAW/version.json" -o "$STAGE/version.json"
    curl -fsSL --retry 3 "$MAIN_URL" -o "$STAGE/main"
    curl -fsSL --retry 3 "$APK_URL" -o "$STAGE/HotdogControl.apk"
fi
verify_release() {
    local expected actual
    expected=$(sed -nE 's/^[[:space:]]*"'"$1"'_sha256"[[:space:]]*:[[:space:]]*"([0-9a-f]{64})".*/\1/p' "$STAGE/version.json")
    actual=$(sha256sum "$STAGE/$2" | cut -d ' ' -f1)
    if [[ ! "$expected" =~ ^[0-9a-f]{64}$ ]] || [ "$expected" != "$actual" ]; then
        echo "[-] SHA-256 mismatch: $2" >&2
        exit 1
    fi
    echo "[+] SHA-256 OK $2"
}
verify_release main main
verify_release apk HotdogControl.apk
MAGIC=$(head -c 4 "$STAGE/main" | od -An -tx1 | tr -d ' \n')
if [ "$MAGIC" != "7f454c46" ]; then
    echo "[-] Invalid main ELF" >&2
    exit 1
fi
chmod 755 "$STAGE/main"
if command -v su >/dev/null 2>&1 && su -c "id -u" 2>/dev/null | grep -qx 0; then
    apk_size=$(wc -c < "$STAGE/HotdogControl.apk" | tr -d ' ')
    # Some ROMs parse a trailing "-" as an unknown option. With -S, omit it.
    install_apk() {
        local result rc=0
        result=$(su -c "$1" < "$STAGE/HotdogControl.apk" 2>&1) || rc=$?
        printf '%s\n' "$result"
        if [ "$rc" -eq 0 ] && printf '%s\n' "$result" | grep -Eq '^Success[[:space:]]*$'; then
            return 0
        fi
        # Retry only when the package manager rejected the input format.
        case "$result" in
            *"Unknown option"*|*"No package specified"*|*"No APK file"*|*"not supported for stdin"*|*"Missing APK"*) return 2 ;;
            *) return 1 ;;
        esac
    }
    install_rc=0
    install_apk "pm install -r -S $apk_size" || install_rc=$?
    if [ "$install_rc" -eq 2 ]; then
        echo "[i] เครื่องนี้ไม่รับ APK ผ่านสตรีม กำลังลองติดตั้งจากไฟล์"
        install_rc=0
        install_apk '
            set -e
            dir=$(mktemp -d /data/local/tmp/hotdog.XXXXXXXX)
            apk="$dir/HotdogControl.apk"
            cleanup() { rm -f "$apk"; rmdir "$dir"; }
            trap cleanup EXIT
            cat > "$apk"
            chmod 644 "$apk"
            chmod 711 "$dir"
            pm install -r "$apk"
        ' || install_rc=$?
    fi
    if [ "$install_rc" -ne 0 ]; then
        echo "[-] Android ไม่ยืนยันว่าติดตั้ง HotdogControl.apk สำเร็จ ดูข้อความด้านบน ยังไม่ได้เปลี่ยน main" >&2
        exit 1
    fi
    if ! su -c "pm grant com.hotdog.control com.termux.permission.RUN_COMMAND" >/dev/null 2>&1; then
        echo "[!] ระบบไม่อนุญาตให้ใช้ Termux สำรอง" >&2
    fi
else
    cp "$STAGE/HotdogControl.apk" "$APK_DST"
    echo "[i] ติดตั้ง APK ด้วยตัวเองจาก $APK_DST"
fi
if [ -f "$BIN_PATH" ]; then cp -p "$BIN_PATH" "$INSTALL_DIR/main.previous"; fi
mv -f "$STAGE/main" "$BIN_PATH"

# 8. ให้สิทธิ์รัน + ล้าง cache runtime เก่า + สร้างคำสั่งลัด $PREFIX/bin/hotdog (รองรับทั้ง Terminal, Root Android 10+ และ Direct CLI)
chmod 755 "$BIN_PATH"
rm -rf "${TMPDIR:-$PREFIX/tmp}/hotdog_rt_v2" "$PREFIX/tmp/hotdog_rt_v2" 2>/dev/null || true
if command -v su >/dev/null 2>&1 && su -c "id" >/dev/null 2>&1; then
    su -c "rm -rf /data/local/tmp/hotdog_tmp/hotdog_rt_v2 /data/data/com.termux/files/usr/tmp/hotdog_rt_v2" >/dev/null 2>&1 || true
fi

cat > "$SHORTCUT_PATH" << 'EOF'
#!/data/data/com.termux/files/usr/bin/bash
export PREFIX="/data/data/com.termux/files/usr"
export HOME="/data/data/com.termux/files/home"
export PATH="$PREFIX/bin:$PATH"
export LD_LIBRARY_PATH="$PREFIX/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export TMPDIR="${TMPDIR:-$PREFIX/tmp}"
if [ -f "$PREFIX/etc/tls/cert.pem" ]; then
  export SSL_CERT_FILE="$PREFIX/etc/tls/cert.pem"
  export REQUESTS_CA_BUNDLE="$PREFIX/etc/tls/cert.pem"
fi
mkdir -p "$TMPDIR" 2>/dev/null || true
if [ "$(id -u)" != "0" ] && command -v su >/dev/null 2>&1 && su -c "id" >/dev/null 2>&1; then
  Q_ARGS=""
  _sq="'"
  for _a in "$@"; do
    _esc="${_a//"$_sq"/"$_sq\\$_sq$_sq"}"
    Q_ARGS="$Q_ARGS '$_esc'"
  done
  exec su -c "mkdir -p /data/local/tmp/hotdog_tmp 2>/dev/null; export PREFIX='$PREFIX' HOME='$HOME' PATH='$PREFIX/bin:/system/bin:/system/xbin' TMPDIR='/data/local/tmp/hotdog_tmp' TERM='${TERM:-xterm-256color}'; if [ -f '$PREFIX/etc/tls/cert.pem' ]; then export SSL_CERT_FILE='$PREFIX/etc/tls/cert.pem' REQUESTS_CA_BUNDLE='$PREFIX/etc/tls/cert.pem'; fi; cd '$HOME/hotdog' && exec '$HOME/hotdog/main'$Q_ARGS"
fi
cd "$HOME/hotdog" && exec "$HOME/hotdog/main" "$@"
EOF
chmod 755 "$SHORTCUT_PATH"

cleanup_install
trap - EXIT
echo "[+] ติดตั้ง main แล้ว เปิด hotdog. rejoin → Sessions เพื่อทดสอบจอ"

if [ "$NO_RUN" = "1" ]; then
    exit 0
fi

sleep 1
exec "$SHORTCUT_PATH"
