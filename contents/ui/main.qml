// SPDX-FileCopyrightText: 2026 Dreyk
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: root

    readonly property string unitName: "kde-nosleep-toggle.service"
    property bool isInhibited: false
    property bool isBusy: false
    property string lastError: ""
    property double untilTimestamp: 0
    property int totalDuration: 0
    property double nowTimestamp: Math.floor(Date.now() / 1000)
    property string pendingActionSource: ""

    readonly property string currentIcon: root.isInhibited
        ? "system-suspend-inhibited"
        : "system-suspend-uninhibited"

    readonly property bool isTimed: root.isInhibited && root.untilTimestamp > 0
    readonly property int remainingSeconds: root.isTimed
        ? Math.max(0, Math.round(root.untilTimestamp - root.nowTimestamp))
        : 0
    readonly property real remainingFraction: (root.isTimed && root.totalDuration > 0)
        ? Math.max(0.0, Math.min(1.0, root.remainingSeconds / root.totalDuration))
        : (root.isTimed ? 1.0 : 0.0)

    readonly property string shortRemainingText: {
        if (!root.isTimed) {
            return ""
        }
        if (root.remainingSeconds < 60) {
            return i18n("< 1 min")
        }
        var totalMin = Math.ceil(root.remainingSeconds / 60)
        var hours = Math.floor(totalMin / 60)
        var mins = totalMin % 60
        if (hours > 0 && mins > 0) {
            return i18n("%1h %2m", hours, mins)
        }
        if (hours > 0) {
            return i18n("%1h", hours)
        }
        return i18n("%1 min", mins)
    }

    readonly property string endTimeText: root.isTimed
        ? Qt.formatTime(new Date(root.untilTimestamp * 1000), "hh:mm")
        : ""

    readonly property bool hasAnyPreset: (Plasmoid.configuration.preset1Minutes > 0)
        || (Plasmoid.configuration.preset2Minutes > 0)
        || (Plasmoid.configuration.preset3Minutes > 0)

    readonly property int leftClickDurationMinutes: {
        var action = Plasmoid.configuration.leftClickAction
        var mins = 0
        if (action === 1) {
            mins = Plasmoid.configuration.preset1Minutes
        } else if (action === 2) {
            mins = Plasmoid.configuration.preset2Minutes
        } else if (action === 3) {
            mins = Plasmoid.configuration.preset3Minutes
        }
        return mins > 0 ? mins : 0
    }

    readonly property string activeInhibitFlags: {
        var flags = ["--power"]
        if (Plasmoid.configuration.inhibitScreenSaver) {
            flags.push("--screenSaver")
        }
        if (Plasmoid.configuration.inhibitNotifications) {
            flags.push("--notifications")
        }
        return flags.join(" ")
    }

    readonly property string checkCmd: "if [ \"$(systemctl --user show " + unitName
        + " -p ActiveState --value 2>/dev/null)\" = \"active\" ]; then "
        + "env_line=$(systemctl --user show " + unitName + " -p Environment --value 2>/dev/null || true); "
        + "until=0; duration=0; "
        + "for item in $env_line; do case \"$item\" in "
        + "NOSLEEP_UNTIL=*) val=${item#NOSLEEP_UNTIL=}; "
        + "case \"$val\" in ''|*[!0-9]*) until=0 ;; *) until=$val ;; esac ;; "
        + "NOSLEEP_DURATION=*) val=${item#NOSLEEP_DURATION=}; "
        + "case \"$val\" in ''|*[!0-9]*) duration=0 ;; *) duration=$val ;; esac ;; "
        + "esac; done; "
        + "printf 'ACTIVE|%s|%s\\n' \"$until\" \"$duration\"; "
        + "else printf 'INACTIVE|0|0\\n'; fi"

    readonly property string stopCmd: "if [ \"$(systemctl --user show " + unitName
        + " -p ActiveState --value 2>/dev/null)\" = \"active\" ]; then "
        + "if systemctl --user stop " + unitName + "; then "
        + "printf 'INACTIVE|0|0\\n'; else "
        + "printf 'ERROR:STOP_FAILED\\n'; exit 1; fi; "
        + "else printf 'INACTIVE|0|0\\n'; fi"

    readonly property string screenOffCmd: "if command -v busctl >/dev/null 2>&1"
        + " && busctl --user status org.kde.Solid.PowerManagement >/dev/null 2>&1"
        + " && busctl --user call org.kde.kglobalaccel /component/org_kde_powerdevil"
        + " org.kde.kglobalaccel.Component shortcutNames 2>/dev/null | grep -Fq '\"Turn Off Screen\"'"
        + " && busctl --user call org.kde.kglobalaccel /component/org_kde_powerdevil"
        + " org.kde.kglobalaccel.Component invokeShortcut s 'Turn Off Screen' >/dev/null 2>&1; then "
        + "printf 'SCREEN_OFF\\n'; "
        + "elif [ \"${XDG_SESSION_TYPE:-}\" = \"wayland\" ] || [ -n \"${WAYLAND_DISPLAY:-}\" ]; then "
        + "if command -v kscreen-doctor >/dev/null 2>&1 && kscreen-doctor --dpms off >/dev/null; then "
        + "printf 'SCREEN_OFF\\n'; else printf 'ERROR:SCREEN_OFF_FAILED\\n'; exit 1; fi; "
        + "elif [ -n \"${DISPLAY:-}\" ] && command -v xset >/dev/null 2>&1 && xset dpms force off >/dev/null; then "
        + "printf 'SCREEN_OFF\\n'; "
        + "else printf 'ERROR:SCREEN_OFF_FAILED\\n'; exit 1; fi"

    Plasmoid.status: Plasmoid.configuration.hideWhenInactive
        ? (root.isInhibited ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.PassiveStatus)
        : PlasmaCore.Types.ActiveStatus
    Plasmoid.icon: root.currentIcon

    onExpandedChanged: {
        if (expanded) {
            root.nowTimestamp = Math.floor(Date.now() / 1000)
            root.checkStatus()
        }
    }

    toolTipMainText: {
        if (root.lastError.length > 0) {
            return i18n("Sleep: Error")
        }
        if (root.isTimed) {
            return i18n("Sleep: LOCKED — %1 left", root.shortRemainingText)
        }
        return root.isInhibited ? i18n("Sleep: LOCKED") : i18n("Sleep: Allowed (Auto)")
    }

    toolTipSubText: {
        if (root.lastError.length > 0) {
            return root.lastError
        }
        if (root.isInhibited) {
            var lines = []
            if (root.isTimed) {
                lines.push(i18n("Temporary lock until %1 (%2 remaining).", root.endTimeText, root.shortRemainingText))
            } else {
                lines.push(i18n("kde-inhibit (%1) is active (PC won't sleep).", root.activeInhibitFlags))
            }
            if (!Plasmoid.configuration.inhibitScreenSaver) {
                lines.push(i18n("Screen turns off by standard timeout."))
            }
            lines.push(i18n("Left click — allow sleep."))
            return lines.join("\n")
        }
        if (root.leftClickDurationMinutes > 0) {
            return i18n("Standard power management mode.\nLeft click — block sleep for %1.\nRight click — timed presets.", root.formatPresetShort(root.leftClickDurationMinutes))
        }
        return i18n("Standard power management mode.\nLeft click — block sleep indefinitely.\nRight click — timed presets.")
    }

    switchWidth: Kirigami.Units.gridUnit * 100
    switchHeight: Kirigami.Units.gridUnit * 100
    preferredRepresentation: compactRepresentation

    Plasmoid.onActivated: root.toggleInhibit()

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: root.isTimed
                ? i18n("Allow Sleep (%1 left)", root.shortRemainingText)
                : i18n("Allow Sleep")
            icon.name: "system-suspend-uninhibited"
            visible: root.isInhibited
            enabled: !root.isBusy
            onTriggered: root.stopInhibit()
        },
        PlasmaCore.Action {
            text: i18n("Inhibit Indefinitely")
            icon.name: "system-suspend-inhibited"
            enabled: !root.isBusy
            onTriggered: root.startInhibit(0)
        },
        PlasmaCore.Action {
            text: root.formatPresetLong(Plasmoid.configuration.preset1Minutes)
            icon.name: "chronometer"
            visible: Plasmoid.configuration.preset1Minutes > 0
            enabled: !root.isBusy
            onTriggered: root.startInhibit(Plasmoid.configuration.preset1Minutes * 60)
        },
        PlasmaCore.Action {
            text: root.formatPresetLong(Plasmoid.configuration.preset2Minutes)
            icon.name: "chronometer"
            visible: Plasmoid.configuration.preset2Minutes > 0
            enabled: !root.isBusy
            onTriggered: root.startInhibit(Plasmoid.configuration.preset2Minutes * 60)
        },
        PlasmaCore.Action {
            text: root.formatPresetLong(Plasmoid.configuration.preset3Minutes)
            icon.name: "chronometer"
            visible: Plasmoid.configuration.preset3Minutes > 0
            enabled: !root.isBusy
            onTriggered: root.startInhibit(Plasmoid.configuration.preset3Minutes * 60)
        },
        PlasmaCore.Action {
            isSeparator: true
        },
        PlasmaCore.Action {
            text: i18n("Turn Off Display")
            icon.name: "preferences-desktop-screensaver"
            onTriggered: root.turnOffDisplay()
        }
    ]

    Plasma5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
            root.nowTimestamp = Math.floor(Date.now() / 1000)

            var out = (data["stdout"] || "").trim()
            var err = (data["stderr"] || "").trim()
            var exitCode = (data["exit code"] !== undefined) ? data["exit code"] : 0

            if (sourceName === root.screenOffCmd) {
                var screenOffErr = i18n("Failed to turn off display")
                if (out === "SCREEN_OFF") {
                    if (root.lastError === screenOffErr) {
                        root.lastError = ""
                    }
                } else if (out.indexOf("ERROR:") === 0 || exitCode !== 0) {
                    root.lastError = screenOffErr
                }
                return
            }

            var isAction = (sourceName === root.pendingActionSource)

            if (!isAction && root.isBusy) {
                return
            }

            if (out.indexOf("ERROR:") === 0) {
                var errKey = out.slice(6).trim()
                if (errKey === "NO_KDE_INHIBIT") {
                    root.lastError = i18n("kde-inhibit not found (install kde-cli-tools)")
                } else if (errKey === "START_FAILED") {
                    root.lastError = i18n("Failed to start %1", root.unitName)
                } else if (errKey === "STOP_FAILED") {
                    root.lastError = i18n("Failed to stop %1", root.unitName)
                } else {
                    root.lastError = errKey
                }
            } else if (exitCode !== 0 && isAction) {
                root.lastError = err.length > 0
                    ? err
                    : i18n("Command failed with exit code %1", exitCode)
            } else if (out.indexOf("ACTIVE|") === 0) {
                var parts = out.split("|")
                var parsedUntil = parseInt(parts[1], 10)
                var parsedDuration = parts.length > 2 ? parseInt(parts[2], 10) : 0
                root.isInhibited = true
                root.untilTimestamp = isNaN(parsedUntil) ? 0 : parsedUntil
                root.totalDuration = isNaN(parsedDuration) ? 0 : parsedDuration
                root.lastError = ""
            } else if (out.indexOf("INACTIVE|") === 0) {
                root.isInhibited = false
                root.untilTimestamp = 0
                root.totalDuration = 0
                root.lastError = ""
            }

            if (isAction) {
                root.pendingActionSource = ""
                root.isBusy = false
                statusTimer.restart()
            }
        }
    }

    Timer {
        id: debounceTimer
        interval: 300
        repeat: false
    }

    Timer {
        id: statusTimer
        interval: Math.max(3, Plasmoid.configuration.pollIntervalSec || 10) * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.checkStatus()
    }

    Timer {
        id: countdownTimer
        interval: 15000
        running: root.isTimed
        repeat: true
        onTriggered: root.nowTimestamp = Math.floor(Date.now() / 1000)
    }

    Timer {
        id: screenOffTimer
        interval: 600
        repeat: false
        onTriggered: executable.connectSource(root.screenOffCmd)
    }

    function formatPresetLong(minutes) {
        if (minutes <= 0) {
            return ""
        }
        var hours = Math.floor(minutes / 60)
        var mins = minutes % 60
        if (hours > 0 && mins > 0) {
            return i18n("Inhibit for %1h %2m", hours, mins)
        }
        if (hours > 0) {
            return i18np("Inhibit for 1 hour", "Inhibit for %1 hours", hours)
        }
        return i18np("Inhibit for 1 minute", "Inhibit for %1 minutes", minutes)
    }

    function formatPresetShort(minutes) {
        if (minutes <= 0) {
            return ""
        }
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

    function buildStartCmd(durationSeconds) {
        var untilTs = durationSeconds > 0
            ? (Math.floor(Date.now() / 1000) + durationSeconds)
            : 0
        var sleepArg = durationSeconds > 0 ? String(durationSeconds) : "infinity"

        return "if ! command -v kde-inhibit >/dev/null 2>&1; then "
            + "printf 'ERROR:NO_KDE_INHIBIT\\n'; exit 1; fi; "
            + "systemctl --user stop " + root.unitName + " 2>/dev/null || true; "
            + "systemctl --user reset-failed " + root.unitName + " 2>/dev/null || true; "
            + "if systemd-run --user --unit=" + root.unitName
            + " --collect --description='No-Sleep Toggle (kde-inhibit)'"
            + " --property=Environment=NOSLEEP_UNTIL=" + untilTs
            + " --property=Environment=NOSLEEP_DURATION=" + durationSeconds
            + " kde-inhibit " + root.activeInhibitFlags + " sleep " + sleepArg + " >/dev/null; then "
            + "printf 'ACTIVE|" + untilTs + "|" + durationSeconds + "\\n'; else "
            + "printf 'ERROR:START_FAILED\\n'; exit 1; fi"
    }

    function runActionCmd(cmd) {
        if (root.isBusy || debounceTimer.running) {
            return
        }
        root.isBusy = true
        root.pendingActionSource = cmd
        statusTimer.stop()
        debounceTimer.start()
        executable.connectSource(cmd)
    }

    function startInhibit(durationSeconds) {
        runActionCmd(buildStartCmd(durationSeconds))
    }

    function stopInhibit() {
        runActionCmd(root.stopCmd)
    }

    function toggleInhibit() {
        if (root.isInhibited) {
            root.stopInhibit()
        } else {
            root.startInhibit(root.leftClickDurationMinutes * 60)
        }
    }

    function checkStatus() {
        root.nowTimestamp = Math.floor(Date.now() / 1000)
        if (root.isBusy) {
            return
        }
        executable.connectSource(root.checkCmd)
    }

    function turnOffDisplay() {
        screenOffTimer.restart()
    }

    compactRepresentation: Item {
        id: compactRoot

        Layout.minimumWidth: Kirigami.Units.iconSizes.small
        Layout.minimumHeight: Kirigami.Units.iconSizes.small
        implicitWidth: Kirigami.Units.iconSizes.smallMedium
        implicitHeight: Kirigami.Units.iconSizes.smallMedium

        Accessible.name: root.toolTipMainText
        Accessible.description: root.toolTipSubText
        Accessible.role: Accessible.Button
        Accessible.checked: root.isInhibited

        Kirigami.Icon {
            id: trayIcon
            anchors.fill: parent
            anchors.bottomMargin: root.isTimed ? progressTrack.height + 1 : 0

            source: root.currentIcon
            fallback: "preferences-system-power-management"
            active: mouseArea.containsMouse
            opacity: root.isInhibited ? 1.0 : (mouseArea.containsMouse ? 0.7 : 0.4)

            Behavior on opacity {
                NumberAnimation {
                    duration: Kirigami.Units.shortDuration
                }
            }
        }

        Rectangle {
            id: progressTrack
            visible: root.isTimed
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Math.max(2, Math.round(parent.height * 0.13))
            radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.35)

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                radius: parent.radius
                color: Kirigami.Theme.highlightColor
                width: Math.max(height, Math.round(parent.width * root.remainingFraction))

                Behavior on width {
                    NumberAnimation {
                        duration: Kirigami.Units.shortDuration
                    }
                }
            }
        }

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            onClicked: root.toggleInhibit()
            onContainsMouseChanged: {
                if (containsMouse) {
                    root.nowTimestamp = Math.floor(Date.now() / 1000)
                }
            }
        }
    }

    fullRepresentation: PlasmaExtras.Representation {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 16
        Layout.minimumHeight: Kirigami.Units.gridUnit * 12
        Layout.preferredWidth: Kirigami.Units.gridUnit * 18
        Layout.preferredHeight: contentColumn.implicitHeight + Kirigami.Units.largeSpacing * 2

        ColumnLayout {
            id: contentColumn
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.mediumSpacing

                Kirigami.Icon {
                    Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                    Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                    source: root.currentIcon
                    fallback: "preferences-system-power-management"
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Kirigami.Heading {
                        Layout.fillWidth: true
                        level: 3
                        text: root.isTimed
                            ? i18n("Sleep: LOCKED (%1 left)", root.shortRemainingText)
                            : (root.isInhibited ? i18n("Sleep: LOCKED") : i18n("Sleep: Allowed"))
                        elide: Text.ElideRight
                    }

                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        opacity: 0.75
                        font: Kirigami.Theme.smallFont
                        text: root.isTimed
                            ? i18n("Temporary lock until %1", root.endTimeText)
                            : (root.isInhibited
                                ? i18n("Indefinite sleep inhibition")
                                : i18n("Standard power management mode"))
                    }
                }
            }

            PlasmaComponents3.ProgressBar {
                Layout.fillWidth: true
                visible: root.isTimed
                from: 0
                to: 1
                value: root.remainingFraction
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                type: Kirigami.MessageType.Error
                visible: root.lastError.length > 0
                text: root.lastError
            }

            PlasmaComponents3.Button {
                Layout.fillWidth: true
                enabled: !root.isBusy
                icon.name: root.isInhibited ? "system-suspend-uninhibited" : "system-suspend-inhibited"
                text: root.isInhibited ? i18n("Allow Sleep") : i18n("Block Sleep (Indefinitely)")
                onClicked: root.isInhibited ? root.stopInhibit() : root.startInhibit(0)
            }

            PlasmaComponents3.Label {
                Layout.topMargin: Kirigami.Units.smallSpacing
                font: Kirigami.Theme.smallFont
                opacity: 0.75
                visible: root.hasAnyPreset
                text: i18n("Block sleep for:")
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                visible: root.hasAnyPreset

                PlasmaComponents3.Button {
                    Layout.fillWidth: true
                    visible: Plasmoid.configuration.preset1Minutes > 0
                    enabled: !root.isBusy
                    icon.name: "chronometer"
                    text: root.formatPresetShort(Plasmoid.configuration.preset1Minutes)
                    onClicked: root.startInhibit(Plasmoid.configuration.preset1Minutes * 60)
                }

                PlasmaComponents3.Button {
                    Layout.fillWidth: true
                    visible: Plasmoid.configuration.preset2Minutes > 0
                    enabled: !root.isBusy
                    icon.name: "chronometer"
                    text: root.formatPresetShort(Plasmoid.configuration.preset2Minutes)
                    onClicked: root.startInhibit(Plasmoid.configuration.preset2Minutes * 60)
                }

                PlasmaComponents3.Button {
                    Layout.fillWidth: true
                    visible: Plasmoid.configuration.preset3Minutes > 0
                    enabled: !root.isBusy
                    icon.name: "chronometer"
                    text: root.formatPresetShort(Plasmoid.configuration.preset3Minutes)
                    onClicked: root.startInhibit(Plasmoid.configuration.preset3Minutes * 60)
                }
            }

            Kirigami.Separator {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
            }

            PlasmaComponents3.Button {
                Layout.fillWidth: true
                icon.name: "preferences-desktop-screensaver"
                text: i18n("Turn Off Display")
                onClicked: {
                    root.expanded = false
                    root.turnOffDisplay()
                }
            }
        }
    }
}
