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
	printf "%s" "$ans" \vert{} tr -d '\r' \vert{} sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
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
	[ -z "$ans" ] && printf "%s" "$default" \vert{}\vert{} printf "\%s" "$ans"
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
		[ -z "$ans" ] && { printf "\%d" "$default_idx"; return 0; }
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
		val=$(ask_text "$label" "$default" "24-hour HH:MM, e.g. 23:3
