#!/bin/sh

set -u

CONFIG_FILE="/etc/config/internet_led"
SCRIPT_PATH="/usr/bin/internet_led.sh"
INIT_PATH="/etc/init.d/internet_led"
HOTPLUG_DIR="/etc/hotplug.d/block"
HOTPLUG_PATH="$HOTPLUG_DIR/99-usb-storage-led"
CGI_PATH="/www/cgi-bin/led_status"

HAS_TTY=0
if [ -r /dev/tty ] && ( : >/dev/tty ) 2>/dev/null; then
    HAS_TTY=1
fi

echo "=== OpenWrt Unified LED Installer (apk) ==="

prompt_default() {
    prompt="$1"
    default="$2"
    printf "%s [%s]: " "$prompt" "$default" >&2
    if [ "$HAS_TTY" -eq 1 ]; then
        IFS= read -r ans < /dev/tty || ans=""
    else
        ans=""
    fi
    if [ -z "$ans" ]; then
        printf "%s" "$default"
    else
        printf "%s" "$ans"
    fi
}

validate_color() {
    case "$1" in
        red|green|blue|cyan|yellow|purple|white|off) return 0 ;;
        *) return 1 ;;
    esac
}

prompt_color() {
    label="$1"
    default="$2"
    tries=0
    while true; do
        val=$(prompt_default "$label (red/green/blue/cyan/yellow/purple/white/off)" "$default")
        val=$(printf "\%s" "$val" | tr '[:upper:]' '[:lower:]')
        if validate_color "$val"; then
            printf "%s" "$val"
            return 0
        fi
        tries=$((tries + 1))
        [ "$HAS_TTY" -eq 0 ] || [ "$tries" -ge 3 ] && { printf "\%s" "$default"; return 0; }
        echo "Invalid color. Choose from: red, green, blue, cyan, yellow, purple, white, off" >&2
    done
}

validate_hhmm() {
    case "$1" in
        [0-9][0-9]:[0-9][0-9])
            hh=${1%:*}
            mm=${1#*:}
            hh_n=$(printf "\%s" "$hh" | sed 's/^0//')
            mm_n=$(printf "\%s" "$mm" | sed 's/^0//')
            [ -z "$hh_n" ] && hh_n=0
            [ -z "$mm_n" ] && mm_n=0
            [ "$hh_n" -ge 0 ] && [ "$hh_n" -le 23 ] && [ "$mm_n" -ge 0 ] && [ "$mm_n" -le 59 ] && return 0
            ;;
    esac
    return 1
}

prompt_time() {
    label="$1"
    default="$2"
    tries=0
    while true; do
        val=$(prompt_default "$label (HH:MM, 24h)" "$default")
        if validate_hhmm "$val"; then
            printf "%s" "$val"
            return 0
        fi
        tries=$((tries + 1))
        [ "$HAS_TTY" -eq 0 ] || [ "$tries" -ge 3 ] && { printf "\%s" "$default"; return 0; }
        echo "Invalid time format. Use HH:MM (e.g. 23:30 or 05:30)." >&2
    done
}

ROLE="main"
tries=0
while true; do
    r=$(prompt_default "Configure as (main) device or (ap) wireless AP" "main")
    r=$(printf "\%s" "$r" | tr '[:upper:]' '[:lower:]')
    case "$r" in
        main|m) ROLE="main"; break ;;
        ap|wireless|w) ROLE="ap"; break ;;
        *)
            tries=$((tries + 1))
            if [ "$HAS_TTY" -eq 0 ] \vert{}\vert{} [ "$tries" -ge 3 ]; then
                ROLE="main"
                break
            fi
            echo "Enter 'main' or 'ap'." >&2
            ;;
    esac
done

MAIN_IP=""
MAIN_PORT="80"
POLL_INTERVAL="5"
NIGHT_START="23:30"
NIGHT_END="05:30"
PING_TARGET="1.1.1.1"
CHECK_INTERVAL="5"
USB_IFACE="usb0"
MASS_STORAGE_BLINK_SEC="1"

COL_USB_ONLINE="blue"
COL_WAN_ONLINE="green"
COL_BOTH_ONLINE="cyan"
COL_STORAGE_BLINK="purple"
COL_NO_INTERNET="red"
COL_DISCONNECTED="red"

if [ "$ROLE" = "ap" ]; then
    MAIN_IP=$(prompt_default "Main unit IP address to mirror LED status from" "192.168.1.1")
    MAIN_PORT=$(prompt_default "Main unit HTTP port for status endpoint" "80")
    POLL_INTERVAL=$(prompt_default "AP poll interval (seconds)" "5")
    NIGHT_START=$(prompt_time "AP local night mode start time" "23:30")
    NIGHT_END=$(prompt_time "AP local night mode end time" "05:30")
else
    echo ""
    echo "--- RGB Color Mapping (7 colors: red, green, blue, cyan, yellow, purple, white) ---"
    COL_USB_ONLINE=$(prompt_color "USB tethering online" "blue")
    COL_WAN_ONLINE=$(prompt_color "WAN online" "green")
    COL_BOTH_ONLINE=$(prompt_color "Both WAN and USB online" "cyan")
    COL_STORAGE_BLINK=$(prompt_color "USB mass storage connected (blink)" "purple")
    COL_NO_INTERNET=$(prompt_color "WAN/USB connected but NO internet (blink)" "red")
    COL_DISCONNECTED=$(prompt_color "No WAN / USB connected (solid
