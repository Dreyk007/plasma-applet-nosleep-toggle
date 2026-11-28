#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Dreyk
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

APPLET_ID="org.kde.plasma.nosleeptoggle"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLASMOID_DIR="${HOME}/.local/share/plasma/plasmoids/${APPLET_ID}"

STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGE_DIR}"' EXIT

cp "${SCRIPT_DIR}/metadata.json" "${STAGE_DIR}/"
cp -r "${SCRIPT_DIR}/contents" "${STAGE_DIR}/"
for extra_file in LICENSE README.md; do
    if [[ -f "${SCRIPT_DIR}/${extra_file}" ]]; then
        cp "${SCRIPT_DIR}/${extra_file}" "${STAGE_DIR}/"
    fi
done

if command -v msgfmt >/dev/null 2>&1 && [[ -d "${SCRIPT_DIR}/translate" ]]; then
    DOMAIN="plasma_applet_${APPLET_ID}"
    shopt -s nullglob
    for po_file in "${SCRIPT_DIR}/translate/"*.po; do
        lang="$(basename "${po_file}" .po)"
        mo_dir="${STAGE_DIR}/contents/locale/${lang}/LC_MESSAGES"
        mkdir -p "${mo_dir}"
        msgfmt --check -o "${mo_dir}/${DOMAIN}.mo" "${po_file}"
    done
    shopt -u nullglob
fi

echo "Clearing Plasma QML cache..."
rm -rf "${HOME}/.cache/plasmashell/qmlcache/"* 2>/dev/null || true

if [[ -d "${PLASMOID_DIR}" ]]; then
    echo "Upgrading ${APPLET_ID}..."
    kpackagetool6 --type Plasma/Applet --upgrade "${STAGE_DIR}"
else
    echo "Installing ${APPLET_ID}..."
    kpackagetool6 --type Plasma/Applet --install "${STAGE_DIR}"
fi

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

echo "Done! ${APPLET_ID} has been installed successfully."
