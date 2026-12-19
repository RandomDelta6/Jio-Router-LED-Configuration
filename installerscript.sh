#!/bin/sh

set -u

CONFIG_FILE="/etc/config/internet_led"
SCRIPT_PATH="/usr/bin/internet_led.sh"
INIT_PATH="/etc/init.d/internet_led"
HOTPLUG_DIR="/etc/hotplug.d/block"
HOTPLUG_PATH="$HOTPLUG_DIR/99-usb-storage-led"
CGI_PATH="/www/cgi-bin/led_status"

echo "=== OpenWrt Unified LED Installer ==="

prompt_default() {
    prompt="$1"
    default="$2"
    printf "%s [%s]: " "$prompt" "$default" >&2
    read -r ans || true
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
    while true; do
        val=$(prompt_default "$label (red/green/blue/cyan/yellow/purple/white/off)" "$default")
        val=$(printf "%s" "$val" | tr '[:upper:]' '[:lower:]')
        if validate_color "$val"; then
            printf "%s" "$val"
            return 0
        fi
        echo "Invalid color. Choose from: red, green, blue, cyan, yellow, purple, white, off" >&2
    done
}

validate_hhmm() {
    case "$1" in
        [0-9][0-9]:[0-9][0-9])
            hh=${1%:*}
            mm=${1#*:}
            hh_n=$(printf "%s" "$hh" | sed 's/^0//')
            mm_n=$(printf "%s" "$mm" | sed 's/^0//')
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
    while true; do
        val=$(prompt_default "$label (HH:MM, 24h)" "$default")
        if validate_hhmm "$val"; then
            printf "%s" "$val"
            return 0
        fi
        echo "Invalid time format. Use HH:MM (e.g. 23:30 or 05:30)." >&2
    done
}

# 1. Role selection: main device or wireless AP
ROLE=""
while true; do
    r=$(prompt_default "Configure as (main) device or (ap) wireless AP" "main")
    r=$(printf "%s" "$r" | tr '[:upper:]' '[:lower:]')
    case "$r" in
        main|m) ROLE="main"; break ;;
        ap|wireless|w) ROLE="ap"; break ;;
        *) echo "Enter 'main' or 'ap'." ;;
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
    COL_DISCONNECTED=$(prompt_color "No WAN / USB connected (solid)" "red")

    echo ""
    echo "--- Night Mode & Network Settings ---"
    NIGHT_START=$(prompt_time "Night mode start time" "23:30")
    NIGHT_END=$(prompt_time "Night mode end time" "05:30")
    PING_TARGET=$(prompt_default "Connectivity check target IP" "1.1.1.1")
    USB_IFACE=$(prompt_default "USB tethering interface" "usb0")
    CHECK_INTERVAL=$(prompt_default "Check interval (seconds)" "5")
    MASS_STORAGE_BLINK_SEC=$(prompt_default "USB mass storage blink interval (seconds)" "1")
fi

# 2. Install dependencies
echo ""
echo "Updating opkg lists and installing dependencies..."
opkg update >/dev/null 2>&1 || echo "Warning: opkg update returned non-zero (check offline/repo state)."

install_pkg() {
    pkg="$1"
    if opkg list-installed | grep -q "^${pkg} "; then
        return 0
    fi
    opkg install "$pkg" >/dev/null 2>&1 || echo "Warning: could not install $pkg"
}

if [ "$ROLE" = "main" ]; then
    install_pkg "kmod-usb-net"
    install_pkg "kmod-usb-net-rndis"
    install_pkg "kmod-usb-net-cdc-ether"
    install_pkg "kmod-usb-storage"
    install_pkg "kmod-usb-storage-uas"
    install_pkg "block-mount"
    install_pkg "uhttpd"
    install_pkg "uhttpd-mod-ubus"
    install_pkg "curl"
else
    install_pkg "uclient-fetch"
    install_pkg "curl"
fi

# 3. Write /etc/config/internet_led (UCI)
echo "Writing configuration to $CONFIG_FILE..."
cat << EOF > "$CONFIG_FILE"
config settings 'main'
	option role '$ROLE'
	option main_ip '$MAIN_IP'
	option main_port '$MAIN_PORT'
	option poll_interval '$POLL_INTERVAL'
	option ping_target '$PING_TARGET'
	option check_interval '$CHECK_INTERVAL'
	option usb_iface '$USB_IFACE'
	option night_start '$NIGHT_START'
	option night_end '$NIGHT_END'
	option storage_blink_interval '$MASS_STORAGE_BLINK_SEC'

config colors 'colors'
	option usb_online '$COL_USB_ONLINE'
	option wan_online '$COL_WAN_ONLINE'
	option both_online '$COL_BOTH_ONLINE'
	option storage_blink '$COL_STORAGE_BLINK'
	option no_internet '$COL_NO_INTERNET'
	option disconnected '$COL_DISCONNECTED'
EOF

# 4. Main unit HTTP status endpoint for AP mirroring
if [ "$ROLE" = "main" ]; then
    mkdir -p /www/cgi-bin
    cat << 'EOF' > "$CGI_PATH"
#!/bin/sh
printf "Content-Type: application/json\r\n\r\n"
if [ -f /tmp/internet_led_state.json ]; then
    cat /tmp/internet_led_state.json
else
    echo '{"state":"disconnected","color":"red","blink":false,"night":false}'
fi
EOF
    chmod +x "$CGI_PATH"

    # Hotplug hook for USB mass storage detection
    mkdir -p "$HOTPLUG_DIR"
    cat << 'EOF' > "$HOTPLUG_PATH"
#!/bin/sh
[ "$DEVTYPE" = "disk" ] || exit 0
case "$ACTION" in
    add)
        echo "$DEVNAME" > /tmp/usb_storage_active
        touch /tmp/usb_storage_blink
        ;;
    remove)
        rm -f /tmp/usb_storage_active /tmp/usb_storage_blink
        ;;
esac
EOF
    chmod +x "$HOTPLUG_PATH"
fi

# 5. Write /usr/bin/internet_led.sh
echo "Writing monitoring script to $SCRIPT_PATH..."
cat << 'EOF' > "$SCRIPT_PATH"
#!/bin/sh

RED_LED="/sys/class/leds/red:status"
GREEN_LED="/sys/class/leds/green:status"
BLUE_LED="/sys/class/leds/blue:status"
STATE_FILE="/tmp/internet_led_state.json"

load_cfg() {
    ROLE=$(uci -q get internet_led.main.role || echo "main")
    MAIN_IP=$(uci -q get internet_led.main.main_ip || echo "192.168.1.1")
    MAIN_PORT=$(uci -q get internet_led.main.main_port || echo "80")
    POLL_INTERVAL=$(uci -q get internet_led.main.poll_interval || echo "5")
    PING_TARGET=$(uci -q get internet_led.main.ping_target || echo "1.1.1.1")
    CHECK_INTERVAL=$(uci -q get internet_led.main.check_interval || echo "5")
    USB_IFACE=$(uci -q get internet_led.main.usb_iface || echo "usb0")
    NIGHT_START=$(uci -q get internet_led.main.night_start || echo "23:30")
    NIGHT_END=$(uci -q get internet_led.main.night_end || echo "05:30")
    STORAGE_BLINK_INT=$(uci -q get internet_led.main.storage_blink_interval || echo "1")

    COL_USB_ONLINE=$(uci -q get internet_led.colors.usb_online || echo "blue")
    COL_WAN_ONLINE=$(uci -q get internet_led.colors.wan_online || echo "green")
    COL_BOTH_ONLINE=$(uci -q get internet_led.colors.both_online || echo "cyan")
    COL_STORAGE_BLINK=$(uci -q get internet_led.colors.storage_blink || echo "purple")
    COL_NO_INTERNET=$(uci -q get internet_led.colors.no_internet || echo "red")
    COL_DISCONNECTED=$(uci -q get internet_led.colors.disconnected || echo "red")
}

set_led_raw() {
    [ -d "$RED_LED" ] && echo "$1" > "$RED_LED/brightness" 2>/dev/null
    [ -d "$GREEN_LED" ] && echo "$2" > "$GREEN_LED/brightness" 2>/dev/null
    [ -d "$BLUE_LED" ] && echo "$3" > "$BLUE_LED/brightness" 2>/dev/null
}

set_color() {
    case "$1" in
        "off")    set_led_raw 0 0 0 ;;
        "red")    set_led_raw 1 0 0 ;;
        "green")  set_led_raw 0 1 0 ;;
        "blue")   set_led_raw 0 0 1 ;;
        "cyan")   set_led_raw 0 1 1 ;;
        "yellow") set_led_raw 1 1 0 ;;
        "purple") set_led_raw 1 0 1 ;;
        "white")  set_led_raw 1 1 1 ;;
        *)        set_led_raw 0 0 0 ;;
    esac
}

to_minutes() {
    hh=${1%:*}
    mm=${1#*:}
    hh_n=$(printf "%s" "$hh" | sed 's/^0//')
    mm_n=$(printf "%s" "$mm" | sed 's/^0//')
    [ -z "$hh_n" ] && hh_n=0
    [ -z "$mm_n" ] && mm_n=0
    echo $((hh_n * 60 + mm_n))
}

is_night_mode() {
    now_hm=$(date +%H:%M)
    now_m=$(to_minutes "$now_hm")
    start_m=$(to_minutes "$NIGHT_START")
    end_m=$(to_minutes "$NIGHT_END")

    if [ "$start_m" -eq "$end_m" ]; then
        return 1
    elif [ "$start_m" -gt "$end_m" ]; then
        # Overnight window (e.g. 23:30 -> 05:30)
        if [ "$now_m" -ge "$start_m" ] || [ "$now_m" -lt "$end_m" ]; then
            return 0
        fi
    else
        if [ "$now_m" -ge "$start_m" ] && [ "$now_m" -lt "$end_m" ]; then
            return 0
        fi
    fi
    return 1
}

has_usb_storage() {
    [ -f /tmp/usb_storage_active ] && return 0
    for dev in /sys/block/sd*; do
        [ -e "$dev" ] || continue
        case "$(readlink -f "$dev" 2>/dev/null)" in
            *usb*) return 0 ;;
        esac
    done
    return 1
}

write_state() {
    cat << EOF > "$STATE_FILE"
{"state":"$1","color":"$2","blink":$3,"night":$4}
EOF
}

fetch_remote_json() {
    url="http://${MAIN_IP}:${MAIN_PORT}/cgi-bin/led_status"
    if command -v curl >/dev/null 2>&1; then
        curl -fsS --max-time 3 "$url" 2>/dev/null
    else
        wget -q -O - -T 3 "$url" 2>/dev/null
    fi
}

extract_json_val() {
    key="$1"
    json="$2"
    printf "%s" "$json" | sed -n "s/.*\"${key}\"[[:space:]]*:[[:space:]]*\"\?\([^,\"}\]*\)\"\?.*/\1/p" | head -n1
}

# Unmap sysfs triggers once at startup
for d in "$RED_LED" "$GREEN_LED" "$BLUE_LED"; do
    [ -d "$d" ] && echo "none" > "$d/trigger" 2>/dev/null
done

while true; do
    load_cfg

    if [ "$ROLE" = "ap" ]; then
        if is_night_mode; then
            set_color "off"
            sleep "$POLL_INTERVAL"
            continue
        fi

        payload=$(fetch_remote_json || true)
        if [ -n "$payload" ]; then
            r_color=$(extract_json_val "color" "$payload")
            r_blink=$(extract_json_val "blink" "$payload")
            [ -z "$r_color" ] && r_color="red"

            if [ "$r_blink" = "true" ]; then
                set_color "$r_color"
                sleep "$STORAGE_BLINK_INT"
                set_color "off"
                sleep "$STORAGE_BLINK_INT"
            else
                set_color "$r_color"
                sleep "$POLL_INTERVAL"
            fi
        else
            # Fallback if main unit is unreachable
            set_color "$COL_DISCONNECTED"
            sleep "$POLL_INTERVAL"
        fi
        continue
    fi

    # MAIN DEVICE MODE
    if is_night_mode; then
        set_color "off"
        write_state "night" "off" "false" "true"
        sleep "$CHECK_INTERVAL"
        continue
    fi

    # Check USB mass storage (purple blink at 1s interval by default)
    if has_usb_storage; then
        write_state "usb_storage" "$COL_STORAGE_BLINK" "true" "false"
        set_color "$COL_STORAGE_BLINK"
        sleep "$STORAGE_BLINK_INT"
        set_color "off"
        sleep "$STORAGE_BLINK_INT"
        continue
    fi

    WAN_DEV=$(uci -q get network.wan.device || uci -q get network.wan.ifname || true)
    WAN_LINK=0
    WAN_ONLINE=0
    USB_LINK=0
    USB_ONLINE=0

    if [ -n "$WAN_DEV" ] && [ -d "/sys/class/net/$WAN_DEV" ]; then
        if [ "$(cat "/sys/class/net/$WAN_DEV/carrier" 2>/dev/null)" = "1" ]; then
            WAN_LINK=1
            if ping -c 1 -W 2 -I "$WAN_DEV" "$PING_TARGET" >/dev/null 2>&1; then
                WAN_ONLINE=1
            fi
        fi
    fi

    if [ -n "$USB_IFACE" ] && [ -d "/sys/class/net/$USB_IFACE" ]; then
        if [ "$(cat "/sys/class/net/$USB_IFACE/carrier" 2>/dev/null)" = "1" ]; then
            USB_LINK=1
            if ping -c 1 -W 2 -I "$USB_IFACE" "$PING_TARGET" >/dev/null 2>&1; then
                USB_ONLINE=1
            fi
        fi
    fi

    if [ "$WAN_ONLINE" -eq 1 ] && [ "$USB_ONLINE" -eq 1 ]; then
        set_color "$COL_BOTH_ONLINE"
        write_state "both_online" "$COL_BOTH_ONLINE" "false" "false"
        sleep "$CHECK_INTERVAL"
    elif [ "$WAN_ONLINE" -eq 1 ]; then
        set_color "$COL_WAN_ONLINE"
        write_state "wan_online" "$COL_WAN_ONLINE" "false" "false"
        sleep "$CHECK_INTERVAL"
    elif [ "$USB_ONLINE" -eq 1 ]; then
        set_color "$COL_USB_ONLINE"
        write_state "usb_online" "$COL_USB_ONLINE" "false" "false"
        sleep "$CHECK_INTERVAL"
    elif [ "$WAN_LINK" -eq 1 ] || [ "$USB_LINK" -eq 1 ]; then
        # Connected at link/carrier level, but no internet
        write_state "no_internet" "$COL_NO_INTERNET" "true" "false"
        set_color "$COL_NO_INTERNET"
        sleep 1
        set_color "off"
        sleep 1
    else
        # No WAN / USB tethering connected
        set_color "$COL_DISCONNECTED"
        write_state "disconnected" "$COL_DISCONNECTED" "false" "false"
        sleep "$CHECK_INTERVAL"
    fi
done
EOF

chmod +x "$SCRIPT_PATH"

# 6. Write procd init script
echo "Writing procd init service to $INIT_PATH..."
cat << 'EOF' > "$INIT_PATH"
#!/bin/sh /etc/rc.common

START=99
USE_PROCD=1

start_service() {
    procd_open_instance
    procd_set_param command /usr/bin/internet_led.sh
    procd_set_param respawn
    procd_close_instance
}

reload_service() {
    stop
    start
}
EOF

chmod +x "$INIT_PATH"
"$INIT_PATH" enable
"$INIT_PATH" restart

echo ""
echo "Installation complete!"
echo "Role: $ROLE"
echo "Config stored in: $CONFIG_FILE (edit via UCI or re-run installer)"
if [ "$ROLE" = "main" ]; then
    echo "Status endpoint: http://<main-ip>:${MAIN_PORT}/cgi-bin/led_status"
else
    echo "Mirroring main unit: http://${MAIN_IP}:${MAIN_PORT}/cgi-bin/led_status"
fi
