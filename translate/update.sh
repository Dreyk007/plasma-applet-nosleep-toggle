#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Dreyk
# SPDX-License-Identifier: GPL-3.0-or-later

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

APPLET_ID=$(jq -r '.KPlugin.Id' "${ROOT_DIR}/metadata.json")
VERSION=$(jq -r '.KPlugin.Version' "${ROOT_DIR}/metadata.json")
DOMAIN="plasma_applet_${APPLET_ID}"
POT_FILE="${SCRIPT_DIR}/template.pot"

EXTRACT=false
if [[ "${1:-}" == "--extract" || "${1:-}" == "-e" ]]; then
    EXTRACT=true
fi

if [[ "${EXTRACT}" == true ]]; then
    echo "Extracting translatable strings into ${POT_FILE}..."
    (
        cd "${ROOT_DIR}"
        mapfile -t SOURCE_FILES < <(
            find "contents" -type f -name '*.qml' | sort
        )
        if [[ ${#SOURCE_FILES[@]} -eq 0 ]]; then
            echo "No QML files found under ${ROOT_DIR}/contents" >&2
            exit 1
        fi

        xgettext \
            --from-code=UTF-8 \
            --language=JavaScript \
            -ci18n \
            -ki18n:1 -ki18nc:1c,2 -ki18np:1,2 -ki18ncp:1c,2,3 \
            -ki18nd:2 -ki18ndc:2c,3 -ki18ndp:2,3 -ki18ndcp:2c,3,4 \
            --package-name="${APPLET_ID}" \
            --package-version="${VERSION}" \
            --output="${POT_FILE}" \
            "${SOURCE_FILES[@]}"
    )

    sed -i 's/charset=CHARSET/charset=UTF-8/' "${POT_FILE}"

    shopt -s nullglob
    for po_file in "${SCRIPT_DIR}/"*.po; do
        echo "Updating ${po_file}..."
        msgmerge --update --backup=none "${po_file}" "${POT_FILE}"
    done
    shopt -u nullglob
fi

echo "Compiling translations for domain ${DOMAIN}..."
shopt -s nullglob
for po_file in "${SCRIPT_DIR}/"*.po; do
    lang="$(basename "${po_file}" .po)"
    mo_dir="${ROOT_DIR}/contents/locale/${lang}/LC_MESSAGES"
    mkdir -p "${mo_dir}"
    echo "  ${lang}: ${po_file} -> ${mo_dir}/${DOMAIN}.mo"
    msgfmt --check --statistics -o "${mo_dir}/${DOMAIN}.mo" "${po_file}"
done
shopt -u nullglob

echo "Done!"
