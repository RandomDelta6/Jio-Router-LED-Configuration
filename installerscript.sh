```sh
#!/bin/sh
set -u

CFG="/etc/config/internet_led"
MON="/usr/bin/internet_led.sh"
INIT="/etc/init.d/internet_led"
BROADCASTER="/usr/bin/internet_led_broadcast.sh"
BROADCASTER_INIT="/etc/init.d/internet_led_broadcast"
HOTPLUG="/etc/hotplug.d/block/99-internet-led-usb"

DEFAULT_PORT="19876"

# Read interactive input from /dev/tty when available, strip CR and outer spaces.
read_tty() {
	if [ -r /dev/tty ]; then
		IFS= read -r ans </dev/tty || ans=""
	else
		ans=""
	fi
	printf "%s" "$ans" | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

ask_text() {
	prompt="$1"
	default="$2"
	hint="${3:-}"
	if [ -n "$hint" ]; then
		printf "%s (%s) [default: %s]: " "$prompt" "$hint" "$default" >&2
	else
		printf "%s [default: %s]: " "$prompt" "$default" >&2
	fi
	ans=$(read_tty)
	[ -z "$ans" ] && printf "%s" "$default" || printf "%s" "$ans"
}

# Numbered menu with a fixed item order; default_idx is selected on empty input.
ask_menu_fixed() {
	title="$1"
	default_idx="$2"
	shift 2
	echo "$title" >&2
	idx=0
	for item in "$@"; do
		if [ "$idx" -eq "$default_idx" ]; then
			printf "  %d) %s [default]\n" "$idx" "$item" >&2
		else
			printf "  %d) %s\n" "$idx" "$item" >&2
		fi
		idx=$((idx + 1))
	done
	count=$idx
	while true; do
		printf "Select [default %d]: " "$default_idx" >&2
		ans=$(read_tty)
		[ -z "$ans" ] && { printf "%d" "$default_idx"; return 0; }
		case "$ans" in
			*[!0-9]*)
				echo "Enter a number between 0 and $((count - 1))." >&2
				;;
			*)
				if [ "$ans" -ge 0 ] && [ "$ans" -lt "$count" ]; then
					printf "%d" "$ans"
					return 0
				fi
				echo "Enter a number between 0 and $((count - 1))." >&2
				;;
		esac
	done
}

# Fixed 7-color list: 0=red 1=green 2=blue 3=cyan 4=yellow 5=purple 6=white
color_idx_for() {
	case "$1" in
		red)    echo 0 ;;
		green)  echo 1 ;;
		blue)   echo 2 ;;
		cyan)   echo 3 ;;
		yellow) echo 4 ;;
		purple|violet) echo 5 ;;
		white)  echo 6 ;;
		*)      echo 0 ;;
	esac
}

color_name_for_idx() {
	case "$1" in
		0) echo "red" ;;
		1) echo "green" ;;
		2) echo "blue" ;;
		3) echo "cyan" ;;
		4) echo "yellow" ;;
		5) echo "purple" ;;
		6) echo "white" ;;
		*) echo "red" ;;
	esac
}

ask_color_menu() {
	label="$1"
	default_color="$2"
	def_idx=$(color_idx_for "$default_color")
	sel=$(ask_menu_fixed "$label" "$def_idx" "red" "green" "blue" "cyan" "yellow" "purple" "white")
	color_name_for_idx "$sel"
}

# Fixed mode list: 0=solid 1=blink
ask_mode_menu() {
	label="$1"
	default_mode="$2"
	if [ "$default_mode" = "blink" ]; then
		def_idx=1
	else
		def_idx=0
	fi
	sel=$(ask_menu_fixed "$label" "$def_idx" "solid" "blink")
	[ "$sel" -eq 1 ] && printf "blink" || printf "solid"
}

ask_hhmm() {
	label="$1"
	default="$2"
	while true; do
		val=$(ask_text "$label" "$default" "24-hour HH:MM, e.g. 23:30 or 05:30")
		case "$val" in
			[0-9][0-9]:[0-9][0-9])
				h=${val%:*}
				m=${val#*:}
				hn=$(printf "%s" "$h" | sed 's/^0//'); [ -z "$hn" ] && hn=0
				mn=$(printf "%s" "$m" | sed 's/^0//'); [ -z "$mn" ] && mn=0
				if [ "$hn" -ge 0 ] && [ "$hn" -le 23 ] && [ "$mn" -ge 0 ] && [ "$mn" -le 59 ]; then
					printf "%02d:%02d" "$hn" "$mn"
					return 0
				fi
				;;
		esac
		echo "Invalid time. Use HH:MM (e.g. 23:30 or 05:30)." >&2
	done
}

echo "Starting Unified LED Script Installation..."

# 1. Role selection (0 = main, 1 = ap)
role_sel=$(ask_menu_fixed "Configure device role:" 0 "main" "ap")
if [ "$role_sel" -eq 1 ]; then
	ROLE="ap"
else
	ROLE="main"
fi

MAIN_IP="192.168.1.1"
BROADCAST_PORT="$DEFAULT_PORT"
POLL_INTERVAL="5"
NIGHT_START="23:30"
NIGHT_END="05:30"
PING_TARGET="1.1.1.1"
CHECK_INTERVAL="5"

USB_COLOR="blue";     USB_MODE="solid"
WAN_COLOR="green";    WAN_MODE="solid"
BOTH_COLOR="cyan";    BOTH_MODE="solid"
USBMS_COLOR="purple"; USBMS_MODE="blink"
NOINT_COLOR="red";    NOINT_MODE="blink"
NONE_COLOR="red";     NONE_MODE="solid"

if [ "$ROLE" = "ap" ]; then
	MAIN_IP=$(ask_text "Main unit IP address to mirror LED status and night mode from" "192.168.1.1" "IPv4 address, e.g. 192.168.1.1")
	BROADCAST_PORT=$(ask_text "Main unit UDP broadcast port" "$DEFAULT_PORT" "UDP port 1-65535; must match main unit")
	[ -z "$BROADCAST_PORT" ] && BROADCAST_PORT="$DEFAULT_PORT"
	POLL_INTERVAL=$(ask_text "AP status timeout/poll fallback" "5" "seconds, positive integer")
	echo "Night mode is mirrored from the main unit automatically."
else
	BROADCAST_PORT=$(ask_text "UDP port to broadcast LED status to APs" "$DEFAULT_PORT" "UDP port 1-65535; APs listen on this port")
	[ -z "$BROADCAST_PORT" ] && BROADCAST_PORT="$DEFAULT_PORT"
	NIGHT_START=$(ask_hhmm "Night mode start time" "23:30")
	NIGHT_END=$(ask_hhmm "Night mode end time" "05:30")
	PING_TARGET=$(ask_text "Ping target IP" "1.1.1.1" "IPv4 address, e.g. 1.1.1.1 or 8.8.8.8")
	CHECK_INTERVAL=$(ask_text "Check interval" "5" "seconds, positive integer")

	echo "Configure colors and solid/blink (1s on / 1s off):"
	USB_COLOR=$(ask_color_menu "USB tethering online color" "blue")
	USB_MODE=$(ask_mode_menu "USB tethering online mode" "solid")

	WAN_COLOR=$(ask_color_menu "WAN online color" "green")
	WAN_MODE=$(ask_mode_menu "WAN online mode" "solid")

	BOTH_COLOR=$(ask_color_menu "Both WAN and USB online color" "cyan")
	BOTH_MODE=$(ask_mode_menu "Both WAN and USB online mode" "solid")

	USBMS_COLOR=$(ask_color_menu "USB mass storage connected color" "purple")
	USBMS_MODE=$(ask_mode_menu "USB mass storage connected mode" "blink")

	NOINT_COLOR=$(ask_color_menu "WAN/USB connected but no internet color" "red")
	NOINT_MODE=$(ask_mode_menu "WAN/USB connected but no internet mode" "blink")

	NONE_COLOR=$(ask_color_menu "No WAN / USB connected color" "red")
	NONE_MODE=$(ask_mode_menu "No WAN / USB connected mode" "solid")
fi

# 2. Install packages via apk (OpenWrt 25.12+)
if command -v apk >/dev/null 2>&1; then
	echo "Updating apk index and installing dependencies..."
	apk update || true
	if [ "$ROLE" = "main" ]; then
		for p in kmod-usb-net kmod-usb-net-rndis kmod-usb-net-cdc-ether kmod-usb-storage kmod-usb-storage-uas block-mount socat; do
			apk add "$p" >/dev/null 2>&1 || true
		done
	else
		for p in socat; do
			apk add "$p" >/dev/null 2>&1 || true
		done
	fi
fi

# 3. Persist configuration in UCI
mkdir -p /etc/config
cat << EOF > "$CFG"
config settings 'main'
	option role '$ROLE'
	option main_ip '$MAIN_IP'
	option broadcast_port '$BROADCAST_PORT'
	option poll_interval '$POLL_INTERVAL'
	option ping_target '$PING_TARGET'
	option check_interval '$CHECK_INTERVAL'
	option night_start '$NIGHT_START'
	option night_end '$NIGHT_END'

config state 'usb_online'
	option color '$USB_COLOR'
	option mode '$USB_MODE'

config state 'wan_online'
	option color '$WAN_COLOR'
	option mode '$WAN_MODE'

config state 'both_online'
	option color '$BOTH_COLOR'
	option mode '$BOTH_MODE'

config state 'usb_storage'
	option color '$USBMS_COLOR'
	option mode '$USBMS_MODE'

config state 'no_internet'
	option color '$NOINT_COLOR'
	option mode '$NOINT_MODE'

config state 'disconnected'
	option color '$NONE_COLOR'
	option mode '$NONE_MODE'
EOF

# 4. Hotplug rule for USB mass storage on main unit
if [ "$ROLE" = "main" ]; then
	mkdir -p /etc/hotplug.d/block
	cat << 'EOF' > "$HOTPLUG"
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
	chmod +x "$HOTPLUG"
fi

# 5. Write background monitoring / mirroring script
echo "Writing monitoring script to $MON..."
cat << 'EOF' > "$MON"
#!/bin/sh

RED_LED="/sys/class/leds/red:status"
GREEN_LED="/sys/class/leds/green:status"
BLUE_LED="/sys/class/leds/blue:status"
STATE_FILE="/tmp/internet_led_state"
DEFAULT_PORT="19876"

load_cfg() {
	ROLE=$(uci -q get internet_led.main.role || echo "main")
	MAIN_IP=$(uci -q get internet_led.main.main_ip || echo "192.168.1.1")
	BROADCAST_PORT=$(uci -q get internet_led.main.broadcast_port || echo "$DEFAULT_PORT")
	[ -z "$BROADCAST_PORT" ] && BROADCAST_PORT="$DEFAULT_PORT"
	POLL_INTERVAL=$(uci -q get internet_led.main.poll_interval || echo "5")
	PING_TARGET=$(uci -q get internet_led.main.ping_target || echo "1.1.1.1")
	CHECK_INTERVAL=$(uci -q get internet_led.main.check_interval || echo "5")
	NIGHT_START=$(uci -q get internet_led.main.night_start || echo "23:30")
	NIGHT_END=$(uci -q get internet_led.main.night_end || echo "05:30")

	USB_COLOR=$(uci -q get internet_led.usb_online.color || echo "blue")
	USB_MODE=$(uci -q get internet_led.usb_online.mode || echo "solid")
	WAN_COLOR=$(uci -q get internet_led.wan_online.color || echo "green")
	WAN_MODE=$(uci -q get internet_led.wan_online.mode || echo "solid")
	BOTH_COLOR=$(uci -q get internet_led.both_online.color || echo "cyan")
	BOTH_MODE=$(uci -q get internet_led.both_online.mode || echo "solid")
	USBMS_COLOR=$(uci -q get internet_led.usb_storage.color || echo "purple")
	USBMS_MODE=$(uci -q get internet_led.usb_storage.mode || echo "blink")
	NOINT_COLOR=$(uci -q get internet_led.no_internet.color || echo "red")
	NOINT_MODE=$(uci -q get internet_led.no_internet.mode || echo "blink")
	NONE_COLOR=$(uci -q get internet_led.disconnected.color || echo "red")
	NONE_MODE=$(uci -q get internet_led.disconnected.mode || echo "solid")
}

set_led_raw() {
	[ -d "$RED_LED" ] && echo "$1" > "$RED_LED/brightness" 2>/dev/null
	[ -d "$GREEN_LED" ] && echo "$2" > "$GREEN_LED/brightness" 2>/dev/null
	[ -d "$BLUE_LED" ] && echo "$3" > "$BLUE_LED/brightness" 2>/dev/null
}

set_color() {
	case "$1" in
		off)    set_led_raw 0 0 0 ;;
		red)    set_led_raw 1 0 0 ;;
		green)  set_led_raw 0 1 0 ;;
		blue)   set_led_raw 0 0 1 ;;
		cyan)   set_led_raw 0 1 1 ;;
		yellow) set_led_raw 1 1 0 ;;
		purple|violet) set_led_raw 1 0 1 ;;
		white)  set_led_raw 1 1 1 ;;
		*)      set_led_raw 0 0 0 ;;
	esac
}

apply_output() {
	color="$1"
	mode="$2"
	if [ "$mode" = "blink" ]; then
		set_color "$color"
		sleep 1
		set_color "off"
		sleep 1
	else
		set_color "$color"
		sleep "$CHECK_INTERVAL"
	fi
}

to_min() {
	h=${1%:*}
	m=${1#*:}
	hn=$(printf "%s" "$h" | sed 's/^0//'); [ -z "$hn" ] && hn=0
	mn=$(printf "%s" "$m" | sed 's/^0//'); [ -z "$mn" ] && mn=0
	echo $((hn * 60 + mn))
}

is_night() {
	now_m=$(to_min "$(date +%H:%M)")
	s_m=$(to_min "$NIGHT_START")
	e_m=$(to_min "$NIGHT_END")
	[ "$s_m" -eq "$e_m" ] && return 1
	if [ "$s_m" -gt "$e_m" ]; then
		[ "$now_m" -ge "$s_m" ] || [ "$now_m" -lt "$e_m" ] && return 0
	else
		[ "$now_m" -ge "$s_m" ] && [ "$now_m" -lt "$e_m" ] && return 0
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

publish_state() {
	# Format: <color> <mode> <night:0|1>
	printf "%s %s %s\n" "$1" "$2" "$3" > "$STATE_FILE"
}

[ -d "$RED_LED" ] && echo "none" > "$RED_LED/trigger" 2>/dev/null
[ -d "$GREEN_LED" ] && echo "none" > "$GREEN_LED/trigger" 2>/dev/null
[ -d "$BLUE_LED" ] && echo "none" > "$BLUE_LED/trigger" 2>/dev/null

while true; do
	load_cfg

	if [ "$ROLE" = "ap" ]; then
		pkt=""
		if command -v socat >/dev/null 2>&1; then
			pkt=$(socat -T 2 -u "UDP-RECV:${BROADCAST_PORT},reuseaddr" - 2>/dev/null | head -n1 || true)
		fi

		if [ -n "$pkt" ]; then
			r_color=$(printf "%s" "$pkt" | awk '{print $1}')
			r_mode=$(printf "%s" "$pkt" | awk '{print $2}')
			r_night=$(printf "%s" "$pkt" | awk '{print $3}')
			[ -z "$r_mode" ] && r_mode="solid"
			[ -z "$r_night" ] && r_night="0"

			if [ "$r_night" = "1" ]; then
				set_color "off"
				sleep "$POLL_INTERVAL"
			else
				apply_output "$r_color" "$r_mode"
			fi
		else
			set_color "$NONE_COLOR"
			sleep "$POLL_INTERVAL"
		fi
		continue
	fi

	if is_night; then
		set_color "off"
		publish_state "off" "solid" "1"
		sleep "$CHECK_INTERVAL"
		continue
	fi

	if has_usb_storage; then
		publish_state "$USBMS_COLOR" "$USBMS_MODE" "0"
		apply_output "$USBMS_COLOR" "$USBMS_MODE"
		continue
	fi

	WAN_DEV=$(uci -q get network.wan.device || uci -q get network.wan.ifname || true)
	WAN_LINK=0; WAN_ONLINE=0
	USB_LINK=0; USB_ONLINE=0

	if [ -n "$WAN_DEV" ] && [ -d "/sys/class/net/$WAN_DEV" ]; then
		if [ "$(cat "/sys/class/net/$WAN_DEV/carrier" 2>/dev/null)" = "1" ]; then
			WAN_LINK=1
			ping -c 1 -W 2 -I "$WAN_DEV" "$PING_TARGET" >/dev/null 2>&1 && WAN_ONLINE=1
		fi
	fi

	if [ -d "/sys/class/net/usb0" ]; then
		if [ "$(cat /sys/class/net/usb0/carrier 2>/dev/null)" = "1" ]; then
			USB_LINK=1
			ping -c 1 -W 2 -I "usb0" "$PING_TARGET" >/dev/null 2>&1 && USB_ONLINE=1
		fi
	fi

	if [ "$WAN_ONLINE" -eq 1 ] && [ "$USB_ONLINE" -eq 1 ]; then
		publish_state "$BOTH_COLOR" "$BOTH_MODE" "0"
		apply_output "$BOTH_COLOR" "$BOTH_MODE"
	elif [ "$WAN_ONLINE" -eq 1 ]; then
		publish_state "$WAN_COLOR" "$WAN_MODE" "0"
		apply_output "$WAN_COLOR" "$WAN_MODE"
	elif [ "$USB_ONLINE" -eq 1 ]; then
		publish_state "$USB_COLOR" "$USB_MODE" "0"
		apply_output "$USB_COLOR" "$USB_MODE"
	elif [ "$WAN_LINK" -eq 1 ] || [ "$USB_LINK" -eq 1 ]; then
		publish_state "$NOINT_COLOR" "$NOINT_MODE" "0"
		apply_output "$NOINT_COLOR" "$NOINT_MODE"
	else
		publish_state "$NONE_COLOR" "$NONE_MODE" "0"
		apply_output "$NONE_COLOR" "$NONE_MODE"
	fi
done
EOF
chmod +x "$MON"

# 6. UDP broadcast daemon for main device
if [ "$ROLE" = "main" ]; then
	cat << EOF > "$BROADCASTER"
#!/bin/sh
STATE_FILE="/tmp/internet_led_state"
DEFAULT_PORT="$DEFAULT_PORT"
PORT=\$(uci -q get internet_led.main.broadcast_port || echo "\$DEFAULT_PORT")
[ -z "\$PORT" ] && PORT="\$DEFAULT_PORT"
BCAST=\$(ip -4 addr show br-lan 2>/dev/null | awk '/inet / {print \$4}' | head -n1)
[ -z "\$BCAST" ] && BCAST="255.255.255.255"

while true; do
	if [ -f "\$STATE_FILE" ] && command -v socat >/dev/null 2>&1; then
		msg=\$(cat "\$STATE_FILE" 2>/dev/null)
		[ -n "\$msg" ] && printf "%s\n" "\$msg" | socat -u STDIN "UDP-DATAGRAM:\${BCAST}:\${PORT},broadcast" 2>/dev/null || true
	fi
	sleep 1
done
EOF
	chmod +x "$BROADCASTER"

	cat << 'EOF' > "$BROADCASTER_INIT"
#!/bin/sh /etc/rc.common

START=99
USE_PROCD=1

start_service() {
	procd_open_instance
	procd_set_param command /usr/bin/internet_led_broadcast.sh
	procd_set_param respawn
	procd_close_instance
}
EOF
	chmod +x "$BROADCASTER_INIT"
	"$BROADCASTER_INIT" enable
	"$BROADCASTER_INIT" restart
fi

# 7. Procd init script for LED monitor
echo "Writing procd init service to $INIT..."
cat << 'EOF' > "$INIT"
#!/bin/sh /etc/rc.common

START=99
USE_PROCD=1

start_service() {
	procd_open_instance
	procd_set_param command /usr/bin/internet_led.sh
	procd_set_param respawn
	procd_close_instance
}
EOF

chmod +x "$INIT"
"$INIT" enable
"$INIT" restart

echo "Installation complete! Role: $ROLE (port: $BROADCAST_PORT)"
```