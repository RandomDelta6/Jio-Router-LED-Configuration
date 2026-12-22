#!/bin/sh
set -u

CFG="/etc/config/internet_led"
MON="/usr/bin/internet_led.sh"
INIT="/etc/init.d/internet_led"
BROADCASTER="/usr/bin/internet_led_broadcast.sh"
BROADCASTER_INIT="/etc/init.d/internet_led_broadcast"
HOTPLUG="/etc/hotplug.d/block/99-internet-led-usb"

DEFAULT_PORT="19876"
USED_BLINK_COLORS=""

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
	printf "%s [default %s]: " "$prompt" "$default" >&2
	ans=$(read_tty)
	[ -z "$ans" ] && printf "%s" "$default" \vert{}\vert{} printf "\%s" "$ans"
}

ask_menu_idx() {
	title="$1"
	default_idx="$2"
	shift 2
	echo "$title" >&2
	idx=0
	for item in "$@"; do
		if [ "$idx" -eq "$default_idx" ]; then
			printf "  %d) %s (default)\n" "$idx" "$item" >&2
		else
			printf "  %d) %s\n" "$idx" "$item" >&2
		fi
		idx=$((idx + 1))
	done
	count=$idx
	while true; do
		printf "Select [%s]: " "$default_idx" >&2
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

color_to_idx() {
	case "$1" in
		red)           echo 0 ;;
		green)         echo 1 ;;
		blue)          echo 2 ;;
		cyan)          echo 3 ;;
		yellow)        echo 4 ;;
		purple|violet) echo 5 ;;
		white)         echo 6 ;;
		*)             echo 0 ;;
	esac
}

idx_to_color() {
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

is_blink_color_used() {
	target="$1"
	for used_c in $USED_BLINK_COLORS; do
		[ "$used_c" = "$target" ] && return 0
	done
	return 1
}

mark_blink_color_used() {
	target="$1"
	is_blink_color_used "$target" || USED_BLINK_COLORS="$USED_BLINK_COLORS$target"
}

ask_color_fixed() {
	label="$1"
	default_color="$2"
	mode_hint="$3"
	def_idx=$(color_to_idx "$default_color")
	echo "$label" >&2
	i=0
	for color_name in red green blue cyan yellow purple white; do
		tag=""
		[ "$i" -eq "$def_idx" ] && tag="$tag (default)"
		if [ "$mode_hint" = "blink" ] && is_blink_color_used "$color_name"; then
			tag="$tag [already used in blink]"
		fi
		printf "  %d) %s%s\n" "$i" "$color_name" "$tag" >&2
		i=$((i + 1))
	done
	while true; do
		printf "Select [%s]: " "$def_idx" >&2
		ans=$(read_tty)
		[ -z "$ans" ] && sel="$def_idx" \vert{}\vert{} sel="$ans"
		case "$sel" in
			[0-6])
				chosen=$(idx_to_color "$sel")
				if [ "$mode_hint" = "blink" ] && is_blink_color_used "$chosen"; then
					echo "Color '$chosen' is already used for a blink mode. Choose another." >&2
					continue
				fi
				printf "%s" "$chosen"
				return 0
				;;
			*)
				echo "Enter a number from 0 to 6." >&2
				;;
		esac
	done
}

ask_mode_fixed() {
	label="$1"
