#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Dreyk
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

APPLET_ID="org.kde.plasma.nosleeptoggle"
UNIT_NAME="kde-nosleep-toggle.service"

echo "Stopping active sleep inhibition service (if running)..."
systemctl --user stop "${UNIT_NAME}" 2>/dev/null || true

echo "Removing ${APPLET_ID}..."
kpackagetool6 --type Plasma/Applet --remove "${APPLET_ID}" 2>/dev/null || \
    rm -rf "${HOME}/.local/share/plasma/plasmoids/${APPLET_ID}"

echo "Clearing Plasma QML cache..."
rm -rf "${HOME}/.cache/plasmashell/qmlcache/"* 2>/dev/null || true

echo "Restarting plasmashell..."
if systemctl --user list-unit-files plasma-plasmashell.service >/dev/null 2>&1 && \
   systemctl --user is-active --quiet plasma-plasmashell.service; then
    systemctl --user restart plasma-plasmashell.service
elif command -v kquitapp6 >/dev/null 2>&1 && command -v kstart >/dev/null 2>&1; then
    kquitapp6 plasmashell 2>/dev/null || true
    kstart plasmashell >/dev/null 2>&1 &
else
    echo "Please restart plasmashell manually to apply changes."
fi

echo "Done! ${APPLET_ID} has been uninstalled."
