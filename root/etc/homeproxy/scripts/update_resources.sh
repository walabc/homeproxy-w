#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
#
# Copyright (C) 2022-2025 ImmortalWrt.org

NAME="homeproxy"

RESOURCES_DIR="/etc/$NAME/resources"
mkdir -p "$RESOURCES_DIR"

RUN_DIR="/var/run/$NAME"
LOG_PATH="$RUN_DIR/$NAME.log"
mkdir -p "$RUN_DIR"

log() {
	echo -e "$(date "+%Y-%m-%d %H:%M:%S") $*" >> "$LOG_PATH"
}

to_upper() {
	echo -e "$1" | tr "[a-z]" "[A-Z]"
}

check_list_update() {
	local listtype="$1"
	local listrepo="$2"
	local listref="$3"
	local listname="$4"
	local lock="$RUN_DIR/update_resources-$listtype.lock"
	local github_token="$(uci -q get homeproxy.config.github_token)"
	local wget="wget --timeout=10 -q"

	exec 200>"$lock"
	if ! flock -n 200 &> "/dev/null"; then
		log "[$(to_upper "$listtype")] A task is already running."
		return 2
	fi

	[ -z "$github_token" ] || github_token="--header=Authorization: Bearer $github_token"

	local list_info list_sha list_ver
	for i in 1 2 3; do
		list_info="$($wget "${github_token:--q}" -O- "https://api.github.com/repos/$listrepo/commits?sha=$listref&path=$listname&per_page=1")"
		list_sha="$(echo -e "$list_info" | jsonfilter -qe "@[0].sha")"
		list_ver="$(echo -e "$list_info" | jsonfilter -qe "@[0].commit.message" | grep -Eo "[0-9-]+" | tr -d '-')"
		[ -n "$list_sha" ] && [ -n "$list_ver" ] && break
		sleep 5
	done

	local local_list_file="$RESOURCES_DIR/$listtype.${listname##*.}"
	local local_list_ver="$(cat "$RESOURCES_DIR/$listtype.ver" 2>"/dev/null" || echo "NOT FOUND")"

	# GitHub API unavailable (rate limit / transient): fall back to jsdelivr
	if [ -z "$list_sha" ] || [ -z "$list_ver" ]; then
		log "[$(to_upper "$listtype")] GitHub API unavailable, trying jsdelivr fallback."
		local tmp="$RUN_DIR/$listtype.${listname##*.}.tmp"
		local ok=0
		for i in 1 2 3; do
			if $wget "https://fastly.jsdelivr.net/gh/$listrepo@$listref/$listname" -O "$tmp" && [ -s "$tmp" ]; then
				ok=1
				break
			fi
			sleep 5
		done
		if [ "$ok" != 1 ]; then
			rm -f "$tmp"
			log "[$(to_upper "$listtype")] Update failed."
			return 1
		fi
		# the china_list file is post-processed after download; compare like-for-like
		if [ "$listtype" = "china_list" ]; then
			sed -i -e "s/full://g" -e "/:/d" "$tmp"
		fi
		if [ -f "$local_list_file" ] && cmp -s "$tmp" "$local_list_file"; then
			rm -f "$tmp"
			log "[$(to_upper "$listtype")] You're already at the latest version."
			return 3
		fi
		mv -f "$tmp" "$local_list_file"
		log "[$(to_upper "$listtype")] Successfully updated (jsdelivr fallback)."
		return 0
	fi

	if [ "$local_list_ver" = "$list_ver" ]; then
		log "[$(to_upper "$listtype")] Current version: $list_ver."
		log "[$(to_upper "$listtype")] You're already at the latest version."
		return 3
	else
		log "[$(to_upper "$listtype")] Local version: $local_list_ver, latest version: $list_ver."
	fi

	local ok=0
	for i in 1 2 3; do
		if $wget "https://fastly.jsdelivr.net/gh/$listrepo@$list_sha/$listname" -O "$RUN_DIR/$listname" && [ -s "$RUN_DIR/$listname" ]; then
			ok=1
			break
		fi
		sleep 5
	done
	if [ "$ok" != 1 ]; then
		rm -f "$RUN_DIR/$listname"
		log "[$(to_upper "$listtype")] Update failed."
		return 1
	fi

	mv -f "$RUN_DIR/$listname" "$local_list_file"
	echo -e "$list_ver" > "$RESOURCES_DIR/$listtype.ver"
	log "[$(to_upper "$listtype")] Successfully updated."

	return 0
}


check_ruleset_update() {
	local listtype="$1"
	local listrepo="$2"
	local listref="$3"
	local listname="$4"

	local ruleset_dir="${RESOURCES_DIR%/resources}/ruleset"
	mkdir -p "$ruleset_dir"
	local target="$ruleset_dir/$listtype.srs"
	local tmp="$RUN_DIR/$listtype.srs.new"
	local url="https://fastly.jsdelivr.net/gh/$listrepo@$listref/$listname"

	exec 200>"$RUN_DIR/update_ruleset-$listtype.lock"
	if ! flock -n 200 &> "/dev/null"; then
		log "[RULESET $(to_upper "$listtype")] A task is already running."
		return 2
	fi

	local ok=0
	for i in 1 2 3; do
		if wget --timeout=20 -q -O "$tmp" "$url" && [ -s "$tmp" ]; then
			ok=1
			break
		fi
		sleep 5
	done
	if [ "$ok" != 1 ]; then
		rm -f "$tmp"
		log "[RULESET $(to_upper "$listtype")] Update failed."
		return 1
	fi

	# sing-box rule-set binary magic
	if [ "$(head -c 3 "$tmp" 2>/dev/null)" != "SRS" ]; then
		rm -f "$tmp"
		log "[RULESET $(to_upper "$listtype")] Downloaded file is not a valid SRS file."
		return 1
	fi

	if [ -f "$target" ] && cmp -s "$tmp" "$target"; then
		rm -f "$tmp"
		log "[RULESET $(to_upper "$listtype")] You're already at the latest version."
		return 3
	fi

	mv -f "$tmp" "$target"
	log "[RULESET $(to_upper "$listtype")] Successfully updated."
	return 0
}

case "$1" in
"china_ip4")
	check_list_update "$1" "1715173329/IPCIDR-CHINA" "master" "ipv4.txt"
	;;
"china_ip6")
	check_list_update "$1" "1715173329/IPCIDR-CHINA" "master" "ipv6.txt"
	;;
"gfw_list")
	check_list_update "$1" "Loyalsoldier/v2ray-rules-dat" "release" "gfw.txt"
	;;
"china_list")
	check_list_update "$1" "Loyalsoldier/v2ray-rules-dat" "release" "direct-list.txt" && \
		sed -i -e "s/full://g" -e "/:/d" "$RESOURCES_DIR/china_list.txt"
	;;
"ruleset")
	rc=3
	check_ruleset_update "geoip-cn" "1715173329/IPCIDR-CHINA" "rule-set" "cn.srs"
	[ $? -eq 0 ] && rc=0
	check_ruleset_update "geosite-cn" "1715173329/sing-geosite" "rule-set-unstable" "geosite-geolocation-cn.srs"
	[ $? -eq 0 ] && rc=0
	check_ruleset_update "geosite-noncn" "1715173329/sing-geosite" "rule-set-unstable" "geosite-geolocation-!cn.srs"
	[ $? -eq 0 ] && rc=0
	exit $rc
	;;
*)
	echo -e "Usage: $0 <china_ip4 / china_ip6 / gfw_list / china_list / ruleset>"
	exit 1
	;;
esac
