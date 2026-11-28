// SPDX-FileCopyrightText: 2026 Dreyk
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

KCM.SimpleKCM {
    id: root

    property alias cfg_pollIntervalSec: pollIntervalSpinBox.value
    property alias cfg_hideWhenInactive: hideWhenInactiveCheck.checked
    property alias cfg_inhibitScreenSaver: inhibitScreenSaverCheck.checked
    property alias cfg_inhibitNotifications: inhibitNotificationsCheck.checked
    property alias cfg_preset1Minutes: preset1SpinBox.value
    property alias cfg_preset2Minutes: preset2SpinBox.value
    property alias cfg_preset3Minutes: preset3SpinBox.value
    property alias cfg_leftClickAction: leftClickComboBox.currentIndex

    function formatPresetDuration(minutes) {
        var hours = Math.floor(minutes / 60)
        var mins = minutes % 60
        if (hours > 0 && mins > 0) {
            return i18n("%1h %2m", hours, mins)
        }
        if (hours > 0) {
            return i18np("1 hour", "%1 hours", hours)
        }
        return i18n("%1 min", minutes)
    }

    function formatPresetChoice(slotLabel, minutes) {
        if (minutes <= 0) {
            return i18n("%1 (hidden — falls back to indefinite)", slotLabel)
        }
        return i18n("%1 (%2)", slotLabel, formatPresetDuration(minutes))
    }

    function leftClickOptionText(optionIndex) {
        if (optionIndex === 1) {
            return formatPresetChoice(i18n("Preset 1"), preset1SpinBox.value)
        }
        if (optionIndex === 2) {
            return formatPresetChoice(i18n("Preset 2"), preset2SpinBox.value)
        }
        if (optionIndex === 3) {
            return formatPresetChoice(i18n("Preset 3"), preset3SpinBox.value)
        }
        return i18n("Inhibit indefinitely")
    }

    Kirigami.FormLayout {
        QQC2.SpinBox {
            id: pollIntervalSpinBox
            Kirigami.FormData.label: i18n("Status check interval (seconds):")
            from: 3
            to: 60
            stepSize: 1
        }

        QQC2.CheckBox {
            id: hideWhenInactiveCheck
            Kirigami.FormData.label: i18n("System Tray:")
            text: i18n("Hide icon when sleep is allowed")
        }

        QQC2.CheckBox {
            id: inhibitScreenSaverCheck
            Kirigami.FormData.label: i18n("Additional inhibition:")
            text: i18n("Also inhibit screen blanking / screensaver")
        }

        QQC2.CheckBox {
            id: inhibitNotificationsCheck
            text: i18n("Also inhibit notifications / Do Not Disturb")
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            font: Kirigami.Theme.smallFont
            text: i18n("Additional inhibition flags take effect the next time sleep inhibition is activated.")
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: i18n("Timer presets (minutes)")
        }

        QQC2.SpinBox {
            id: preset1SpinBox
            Kirigami.FormData.label: i18n("Preset 1:")
            from: 0
            to: 1440
            stepSize: 15
            editable: true
        }

        QQC2.SpinBox {
            id: preset2SpinBox
            Kirigami.FormData.label: i18n("Preset 2:")
            from: 0
            to: 1440
            stepSize: 15
            editable: true
        }

        QQC2.SpinBox {
            id: preset3SpinBox
            Kirigami.FormData.label: i18n("Preset 3:")
            from: 0
            to: 1440
            stepSize: 15
            editable: true
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            font: Kirigami.Theme.smallFont
            text: i18n("Set a preset to 0 to hide it from the menu and popup.")
        }

        QQC2.ComboBox {
            id: leftClickComboBox
            Kirigami.FormData.label: i18n("Left-click action:")
            Layout.fillWidth: true
            model: [0, 1, 2, 3]
            displayText: root.leftClickOptionText(currentIndex)
            delegate: QQC2.ItemDelegate {
                required property int index
                required property var modelData
                width: leftClickComboBox.width
                text: root.leftClickOptionText(modelData)
                highlighted: leftClickComboBox.highlightedIndex === index
            }
        }
    }
}
