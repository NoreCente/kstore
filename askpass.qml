// Natywne okno hasła administratora KStore (SUDO_ASKPASS) – styl Glass / Material 3 Expressive.
// Lekkie, samodzielne (nie importuje Store.qml, więc startuje natychmiast).
// Hasło trafia wyłącznie do pliku 0600 w prywatnym katalogu tmpfs ($KSTORE_ASKPASS_OUT) i znika po odczycie przez sudo.
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string user: Quickshell.env("USER") || ""
    readonly property string cfgHome: Quickshell.env("XDG_CONFIG_HOME") || (home + "/.config")
    readonly property string outPath: Quickshell.env("KSTORE_ASKPASS_OUT") || ""
    readonly property string promptText: Quickshell.env("KSTORE_ASKPASS_PROMPT") || ""
    readonly property bool isRetry: /try again|incorrect|sorry|ponownie|nieprawid|błędn/i.test(promptText)

    // Ustawienia i paleta wczytane z KStore / powłoki
    property string mode: "dark"
    property string themeSource: "wallpaper"
    property string accentHex: "#7c6cf0"
    property string bgStyle: "glass"
    property real roundingScale: 1.0
    property var shellColors: ({})

    function lum(c) {
        const x = Qt.color(c);
        return 0.2126 * x.r + 0.7152 * x.g + 0.0722 * x.b;
    }
    function mix(a, b, p) {
        const x = Qt.color(a), y = Qt.color(b);
        return Qt.rgba(x.r * p + y.r * (1 - p), x.g * p + y.g * (1 - p), x.b * p + y.b * (1 - p), x.a * p + y.a * (1 - p));
    }
    function r(v) { return Math.round(v * roundingScale); }

    readonly property bool dark: mode === "auto" ? lum(shellColors.background ?? "#111318") < 0.5 : mode === "dark"
    readonly property bool useShell: themeSource === "wallpaper" && Object.keys(shellColors).length > 0
    function pal(k, fb) { return useShell && shellColors[k] !== undefined ? shellColors[k] : fb; }

    readonly property color colBg: dark ? pal("surface_container_low", "#13141a") : pal("surface_container_low", "#f4f3fa")
    readonly property color colSurface: dark ? pal("surface_container", "#1b1d26") : pal("surface_container", "#ffffff")
    readonly property color colField: dark ? pal("surface_container_high", "#232632") : pal("surface_container_high", "#ecebf4")
    readonly property color colFieldFocus: dark ? pal("surface_container_highest", "#2b2f3e") : pal("surface_container_highest", "#e4e2ee")
    readonly property color colPrimary: themeSource === "accent" ? accentHex : pal("primary", "#b1c5ff")
    readonly property color colOnPrimary: lum(colPrimary) > 0.55 ? "#141622" : "#ffffff"
    readonly property color colPrimarySoft: Qt.alpha(colPrimary, dark ? 0.18 : 0.14)
    readonly property color colText: dark ? pal("on_surface", "#eef0f7") : pal("on_surface", "#1a1b24")
    readonly property color colMuted: dark ? pal("outline", "#969ab0") : pal("outline", "#64677a")
    readonly property color colBorder: Qt.alpha(dark ? "#ffffff" : "#000000", dark ? 0.1 : 0.08)
    readonly property color colError: pal("error", "#ff6b7a")

    readonly property string fontMain: "Google Sans Flex"
    readonly property string fontIcons: "Material Symbols Rounded"

    property bool showPw: false
    property bool submitting: false
    property bool closing: false
    property bool fieldError: false
    property real shakeX: 0

    function cancel() {
        if (closing) return;
        closing = true;
        pwField.text = "";
        exitAnim.start();
    }

    function submit() {
        if (submitting || closing) return;
        if (pwField.text.length === 0) {
            fieldError = true;
            shakeAnim.restart();
            pwField.forceActiveFocus();
            return;
        }
        if (!outPath) {
            cancel();
            return;
        }
        submitting = true;
        fieldError = false;
        outFile.setText(pwField.text + "\n");
        fallbackQuit.start();
    }

    FileView {
        path: root.cfgHome + "/kstore/settings.json"
        printErrors: false
        blockLoading: true
        onLoaded: {
            try {
                const j = JSON.parse(text());
                if (j.mode) root.mode = j.mode;
                if (j.themeSource) root.themeSource = j.themeSource;
                if (j.accent) root.accentHex = j.accent;
                if (j.bgStyle) root.bgStyle = j.bgStyle;
                if (j.roundingScale !== undefined) root.roundingScale = j.roundingScale;
            } catch (e) {}
        }
    }
    FileView {
        path: root.home + "/.local/state/quickshell/user/generated/colors.json"
        printErrors: false
        blockLoading: true
        onLoaded: {
            try { root.shellColors = JSON.parse(text()); } catch (e) {}
        }
    }
    FileView {
        id: outFile
        path: root.outPath
        printErrors: false
        onSaved: {
            pwField.text = "";
            Qt.quit();
        }
        onSaveFailed: {
            pwField.text = "";
            Qt.quit();
        }
    }
    Timer {
        id: fallbackQuit
        interval: 250
        onTriggered: {
            pwField.text = "";
            Qt.quit();
        }
    }

    Connections {
        target: Quickshell
        function onLastWindowClosed() { Qt.quit(); }
    }

    FloatingWindow {
        id: win
        title: "KStore – Uwierzytelnianie"
        implicitWidth: 468
        implicitHeight: 332
        minimumSize: Qt.size(468, 332)
        maximumSize: Qt.size(468, 332)
        color: "transparent"
        visible: true

        Rectangle {
            id: card
            anchors.fill: parent
            radius: root.r(26)
            color: root.bgStyle === "glass" ? Qt.alpha(root.colSurface, root.dark ? 0.94 : 0.97) : root.colSurface
            border.width: 1
            border.color: Qt.alpha(root.colPrimary, root.isRetry ? 0.55 : 0.28)
            clip: true

            property bool shown: false
            opacity: root.closing ? 0 : (shown ? 1 : 0)
            scale: root.closing ? 0.94 : (shown ? 1 : 0.92)
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.38, 1.21, 0.22, 1.0, 1, 1] } }
            Component.onCompleted: {
                shown = true;
                pwField.forceActiveFocus();
            }

            SequentialAnimation {
                id: exitAnim
                PauseAnimation { duration: 150 }
                ScriptAction { script: Qt.quit() }
            }

            // Ambientowa poświata w rogach karty
            Rectangle {
                anchors { left: parent.left; top: parent.top; leftMargin: -90; topMargin: -100 }
                width: 260; height: 260; radius: 130
                color: Qt.alpha(root.isRetry ? root.colError : root.colPrimary, root.dark ? 0.16 : 0.1)
            }
            Rectangle {
                anchors { right: parent.right; bottom: parent.bottom; rightMargin: -80; bottomMargin: -90 }
                width: 220; height: 220; radius: 110
                color: Qt.alpha(root.colPrimary, root.dark ? 0.1 : 0.06)
            }

            // Górny pasek do przeciągania + przycisk zamknięcia
            MouseArea {
                anchors { left: parent.left; right: closeBtn.left; top: parent.top }
                height: 64
                onPressed: if (typeof win.startSystemMove === "function") win.startSystemMove()
            }
            Rectangle {
                id: closeBtn
                anchors { right: parent.right; top: parent.top; margins: 16 }
                width: 32; height: 32; radius: 16
                color: closeMa.containsMouse ? Qt.alpha(root.colText, 0.1) : "transparent"
                Behavior on color { ColorAnimation { duration: 140 } }
                Text {
                    anchors.centerIn: parent
                    font.family: root.fontIcons
                    font.pixelSize: 18
                    text: "close"
                    color: root.colMuted
                }
                MouseArea {
                    id: closeMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.cancel()
                }
            }

            Column {
                anchors { fill: parent; margins: 26; topMargin: 24; bottomMargin: 22 }
                spacing: 18

                // Nagłówek z ikoną tarczy/kłódki
                Row {
                    width: parent.width - 36
                    spacing: 14

                    Rectangle {
                        width: 54; height: 54; radius: root.r(18)
                        anchors.verticalCenter: parent.verticalCenter
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: root.isRetry ? root.colError : root.colPrimary }
                            GradientStop { position: 1.0; color: root.mix(root.isRetry ? root.colError : root.colPrimary, root.colBg, 0.62) }
                        }
                        border.width: 1
                        border.color: Qt.alpha("#ffffff", 0.18)
                        Text {
                            anchors.centerIn: parent
                            font.family: root.fontIcons
                            font.pixelSize: 28
                            font.variableAxes: ({ "FILL": 1, "opsz": 28 })
                            renderType: Text.QtRendering
                            text: root.isRetry ? "error" : "lock"
                            color: root.isRetry ? "#ffffff" : root.colOnPrimary
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 68
                        spacing: 3
                        Row {
                            spacing: 8
                            Text {
                                text: "KStore"
                                font.family: root.fontMain
                                font.pixelSize: 21
                                font.weight: Font.Bold
                                color: root.colText
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: badgeTxt.implicitWidth + 12; height: 19; radius: 9.5
                                color: root.isRetry ? Qt.alpha(root.colError, 0.2) : root.colPrimarySoft
                                Text {
                                    id: badgeTxt
                                    anchors.centerIn: parent
                                    text: root.isRetry ? "PONÓW" : "ADMIN"
                                    font.family: root.fontMain
                                    font.pixelSize: 9
                                    font.weight: Font.Bold
                                    font.letterSpacing: 0.8
                                    color: root.isRetry ? root.colError : root.colPrimary
                                }
                            }
                        }
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: root.isRetry
                                ? "Nieprawidłowe hasło – spróbuj ponownie"
                                : "Wprowadź hasło administratora, aby kontynuować"
                            font.family: root.fontMain
                            font.pixelSize: 13
                            color: root.isRetry ? root.colError : root.colMuted
                        }
                    }
                }

                // Pigułka kontekstu użytkownika
                Rectangle {
                    width: ctxRow.implicitWidth + 22
                    height: 28
                    radius: 14
                    color: Qt.alpha(root.colText, root.dark ? 0.06 : 0.05)
                    border.width: 1
                    border.color: root.colBorder
                    Row {
                        id: ctxRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            font.family: root.fontIcons
                            font.pixelSize: 15
                            text: "account_circle"
                            color: root.colPrimary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: (root.user ? root.user + " · " : "") + "uprawnienia sudo"
                            font.family: root.fontMain
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: root.colText
                            opacity: 0.85
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                // Nowoczesne pole hasła
                Rectangle {
                    id: fieldBox
                    width: parent.width
                    height: 52
                    radius: root.r(16)
                    color: pwField.activeFocus ? root.colFieldFocus : root.colField
                    border.width: pwField.activeFocus || root.fieldError || root.isRetry ? 2 : 1
                    border.color: (root.fieldError || root.isRetry) ? root.colError
                        : pwField.activeFocus ? root.colPrimary : root.colBorder
                    transform: Translate { x: root.shakeX }
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Behavior on border.color { ColorAnimation { duration: 150 } }

                    SequentialAnimation {
                        id: shakeAnim
                        NumberAnimation { target: root; property: "shakeX"; to: -8; duration: 45 }
                        NumberAnimation { target: root; property: "shakeX"; to: 8; duration: 55 }
                        NumberAnimation { target: root; property: "shakeX"; to: -5; duration: 50 }
                        NumberAnimation { target: root; property: "shakeX"; to: 5; duration: 50 }
                        NumberAnimation { target: root; property: "shakeX"; to: 0; duration: 45 }
                    }

                    Text {
                        id: keyIcon
                        anchors { left: parent.left; leftMargin: 15; verticalCenter: parent.verticalCenter }
                        font.family: root.fontIcons
                        font.pixelSize: 20
                        font.variableAxes: ({ "FILL": pwField.activeFocus ? 1 : 0, "opsz": 20 })
                        renderType: Text.QtRendering
                        text: "key"
                        color: (root.fieldError || root.isRetry) ? root.colError
                            : pwField.activeFocus ? root.colPrimary : root.colMuted
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }

                    TextField {
                        id: pwField
                        anchors { left: keyIcon.right; right: eyeBtn.left; leftMargin: 10; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        background: null
                        echoMode: root.showPw ? TextInput.Normal : TextInput.Password
                        passwordCharacter: "•"
                        passwordMaskDelay: 0
                        placeholderText: "Wpisz hasło…"
                        placeholderTextColor: Qt.alpha(root.colMuted, 0.75)
                        color: root.colText
                        selectionColor: root.colPrimarySoft
                        selectedTextColor: root.colText
                        font.family: root.fontMain
                        font.pixelSize: 15
                        font.letterSpacing: root.showPw || text.length === 0 ? 0 : 2.5
                        enabled: !root.submitting && !root.closing
                        onTextChanged: if (text.length > 0 && root.fieldError) root.fieldError = false
                        Keys.onReturnPressed: root.submit()
                        Keys.onEnterPressed: root.submit()
                        Keys.onEscapePressed: root.cancel()
                    }

                    Rectangle {
                        id: eyeBtn
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        width: 36; height: 36; radius: root.r(12)
                        color: eyeMa.containsMouse ? Qt.alpha(root.colText, 0.08) : "transparent"
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Text {
                            anchors.centerIn: parent
                            font.family: root.fontIcons
                            font.pixelSize: 20
                            text: root.showPw ? "visibility_off" : "visibility"
                            color: root.showPw ? root.colPrimary : root.colMuted
                        }
                        MouseArea {
                            id: eyeMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.showPw = !root.showPw;
                                pwField.forceActiveFocus();
                            }
                        }
                    }
                }

                // Informacja o bezpieczeństwie
                Row {
                    spacing: 6
                    Text {
                        font.family: root.fontIcons
                        font.pixelSize: 14
                        text: "verified_user"
                        color: root.colMuted
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "Hasło trafia wyłącznie do sudo i nie jest zapisywane"
                        font.family: root.fontMain
                        font.pixelSize: 11
                        color: root.colMuted
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                // Przyciski akcji
                Row {
                    width: parent.width
                    spacing: 10

                    Rectangle {
                        width: (parent.width - 10) / 2
                        height: 46
                        radius: root.r(15)
                        color: cancelMa.containsMouse ? root.colFieldFocus : root.colField
                        border.width: 1
                        border.color: root.colBorder
                        scale: cancelMa.pressed ? 0.97 : 1
                        Behavior on color { ColorAnimation { duration: 150 } }
                        Behavior on scale { NumberAnimation { duration: 120 } }
                        Text {
                            anchors.centerIn: parent
                            text: "Anuluj"
                            font.family: root.fontMain
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: root.colText
                        }
                        MouseArea {
                            id: cancelMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: !root.submitting && !root.closing
                            onClicked: root.cancel()
                        }
                    }

                    Rectangle {
                        width: (parent.width - 10) / 2
                        height: 46
                        radius: root.r(15)
                        opacity: root.submitting ? 0.75 : 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: root.colPrimary }
                            GradientStop { position: 1.0; color: root.mix(root.colPrimary, root.colBg, 0.78) }
                        }
                        scale: okMa.pressed ? 0.97 : 1
                        Behavior on scale { NumberAnimation { duration: 120 } }
                        Row {
                            anchors.centerIn: parent
                            spacing: 6
                            Text {
                                text: root.submitting ? "Sprawdzam…" : "Odblokuj"
                                font.family: root.fontMain
                                font.pixelSize: 14
                                font.weight: Font.Bold
                                color: root.colOnPrimary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                visible: !root.submitting
                                font.family: root.fontIcons
                                font.pixelSize: 18
                                text: "arrow_forward"
                                color: root.colOnPrimary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        MouseArea {
                            id: okMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: !root.submitting && !root.closing
                            onClicked: root.submit()
                        }
                    }
                }
            }
        }
    }
}
