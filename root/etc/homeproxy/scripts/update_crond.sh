#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
#
# Copyright (C) 2023 ImmortalWrt.org

SCRIPTS_DIR="/etc/homeproxy/scripts"

for i in "china_ip4" "china_ip6" "gfw_list" "china_list"; do
	"$SCRIPTS_DIR"/update_resources.sh "$i"
done

"$SCRIPTS_DIR"/update_resources.sh ruleset

"$SCRIPTS_DIR"/update_subscriptions.uc

# if a rule-set changed but the subscription update did not restart the
# service, reload homeproxy so the new .srs files take effect
if [ -n "$(find /etc/homeproxy/ruleset -name '*.srs' -newer /var/run/homeproxy/sing-box-c.json 2>/dev/null | head -1)" ]; then
	/etc/init.d/homeproxy restart >/dev/null 2>&1
fi
