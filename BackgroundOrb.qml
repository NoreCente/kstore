// Pływająca ikona działania w tle KStore 7.3 z animacją (orbit / pulse / breathe / static),
// postępem pobierania i szybkim menu pod prawym przyciskiem myszy.
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: orbWin

    readonly property bool shouldShow: Store.runInBackground && Store.bgOrbMode !== "off"
        && (Store.bgOrbMode === "always" || !Store.windowVisible)
    readonly property bool isRight: Store.bgOrbCorner.includes("right")
    readonly property bool isBottom: Store.bgOrbCorner.includes("bottom")
    readonly property int baseSize: Store.bgOrbSize === "compact" ? 48 : 56
    readonly property bool isBusy: Store.activeTasks.length > 0 || Store.globalRefreshing
    readonly property bool hasAlert: Store.updateCount > 0 || (Store.selfUpdate?.hasUpdate ?? false) || Store.selfUpdatedNeedsRestart
    readonly property string statusLine: Store.current
        ? ((Store.progress >= 0 ? Math.round(Store.progress * 100) + "% · " : "") + (Store.current.label ?? "Pobieranie…"))
        : Store.selfUpdatedNeedsRestart ? "Restart wymagany"
        : (Store.selfUpdate?.hasUpdate ? "KStore " + Store.selfUpdate.latest : "")
        || (Store.updateCount > 0 ? "Aktualizacje: " + Store.updateCount : "Działa w tle")

    visible: shouldShow
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "kstore-background-orb"

    anchors {
        left: !isRight
        right: isRight
        top: !isBottom
        bottom: isBottom
    }
    margins {
        left: 18
        right: 18
        top: 18
        bottom: 18
    }

    implicitWidth: Store.orbMenuOpen ? 236 : (hoverArea.containsMouse ? 228 : baseSize + 24)
    implicitHeight: Store.orbMenuOpen ? 256 : baseSize + 24

    // Szybkie menu po prawym kliknięciu
    Rectangle {
        id: menuCard
        visible: Store.orbMenuOpen
        width: 224
        height: menuCol.implicitHeight + 16
        radius: Store.r(18)
        color: Qt.alpha(Store.colLayer1, 0.96)
        border.width: 1
        border.color: Store.colOutlineVariant
        anchors {
            left: !orbWin.isRight ? parent.left : undefined
            right: orbWin.isRight ? parent.right : undefined
            bottom: orbWin.isBottom ? orbButton.top : undefined
            top: !orbWin.isBottom ? orbButton.bottom : undefined
            bottomMargin: 8
            topMargin: 8
        }

        Column {
            id: menuCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
            spacing: 2

            Repeater {
                model: [
                    ["open_in_new", Store.windowVisible ? "Ukryj do tła" : "Otwórz KStore", () => Store.toggleWindow()],
                    ["sync", "Sprawdź aktualizacje", () => { Store.showWindow(); Store.go("updates"); Store.checkUpdates(undefined, true); }],
                    ["download", "Pobieranie (" + Store.activeTasks.length + ")", () => { Store.showWindow(); Store.downloadsOpen = true; }],
                    ["mop", "Porządki", () => { Store.showWindow(); Store.go("cleanup"); }],
                    ["settings", "Ustawienia tła", () => { Store.showWindow(); Store.go("settings"); }],
                    ["power_settings_new", "Zakończ KStore", () => Store.quitApp()]
                ]
                Rectangle {
                    id: mItem
                    required property var modelData
                    required property int index
                    width: menuCol.width
                    height: 34
                    radius: Store.r(10)
                    color: miMa.containsMouse ? (index === 5 ? Qt.alpha(Store.colError, 0.16) : Store.colLayer3) : "transparent"
                    Row {
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        spacing: 10
                        MIcon {
                            text: mItem.modelData[0]
                            size: 17
                            color: mItem.index === 5 ? Store.colError : Store.colPrimary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        SText {
                            text: mItem.modelData[1]
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: mItem.index === 5 ? Store.colError : Store.colOnSurface
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    MouseArea {
                        id: miMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { Store.orbMenuOpen = false; mItem.modelData[2](); }
                    }
                }
            }
        }
    }

    // Pływająca kapsuła z animowaną ikoną
    Item {
        id: orbButton
        readonly property bool expanded: hoverArea.containsMouse && !Store.orbMenuOpen
        width: expanded ? 216 : orbWin.baseSize + 12
        height: orbWin.baseSize + 12
        anchors {
            left: !orbWin.isRight ? parent.left : undefined
            right: orbWin.isRight ? parent.right : undefined
            bottom: orbWin.isBottom ? parent.bottom : undefined
            top: !orbWin.isBottom ? parent.top : undefined
        }
        Behavior on width { NumberAnimation { duration: Store.dur(260); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }

        // Fala pulse (tryb pulse)
        Rectangle {
            id: pulseRing
            visible: Store.bgOrbAnim === "pulse" && Store.animations && orbWin.shouldShow
            anchors.centerIn: orbCircle
            width: orbWin.baseSize
            height: orbWin.baseSize
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: orbWin.isBusy ? Store.colPrimary : orbWin.hasAlert ? Store.colError : Store.colPrimary
            opacity: 0
            scale: 1
            ParallelAnimation {
                running: pulseRing.visible
                loops: Animation.Infinite
                NumberAnimation { target: pulseRing; property: "scale"; from: 0.95; to: 1.48; duration: orbWin.isBusy ? 1150 : 2100; easing.type: Easing.OutCubic }
                NumberAnimation { target: pulseRing; property: "opacity"; from: 0.65; to: 0.0; duration: orbWin.isBusy ? 1150 : 2100; easing.type: Easing.OutCubic }
            }
        }

        // Rozszerzona pigułka przy najechaniu
        Rectangle {
            anchors.fill: parent
            anchors.margins: 4
            radius: height / 2
            color: Qt.alpha(Store.colLayer1, 0.94)
            border.width: 1
            border.color: hoverArea.containsMouse ? Qt.alpha(Store.colPrimary, 0.55) : Store.colOutlineVariant
            Behavior on border.color { ColorAnimation { duration: 180 } }

            Row {
                visible: orbButton.expanded
                opacity: orbButton.expanded ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
                anchors {
                    left: !orbWin.isRight ? parent.left : parent.left
                    leftMargin: orbWin.isRight ? 16 : orbWin.baseSize + 10
                    right: parent.right
                    rightMargin: orbWin.isRight ? orbWin.baseSize + 10 : 14
                    verticalCenter: parent.verticalCenter
                }
                Column {
                    width: parent.width
                    spacing: 1
                    SText {
                        width: parent.width
                        text: "KStore " + Store.version.split(".").slice(0, 2).join(".")
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Store.colOnSurface
                        elide: Text.ElideRight
                    }
                    SText {
                        width: parent.width
                        text: orbWin.statusLine
                        font.pixelSize: 11
                        color: orbWin.isBusy ? Store.colPrimary : orbWin.hasAlert ? Store.colError : Store.colSubtext
                        elide: Text.ElideRight
                    }
                }
            }
        }

        // Główny okrąg ikony
        Item {
            id: orbCircle
            width: orbWin.baseSize
            height: orbWin.baseSize
            anchors {
                verticalCenter: parent.verticalCenter
                right: orbWin.isRight ? parent.right : undefined
                left: !orbWin.isRight ? parent.left : undefined
                rightMargin: 6
                leftMargin: 6
            }
            scale: hoverArea.pressed ? 0.92 : (hoverArea.containsMouse ? 1.05 : 1.0)
            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            // Oddychanie (tryb breathe)
            SequentialAnimation on scale {
                running: Store.bgOrbAnim === "breathe" && Store.animations && orbWin.shouldShow && !hoverArea.containsMouse
                loops: Animation.Infinite
                NumberAnimation { from: 0.96; to: 1.05; duration: orbWin.isBusy ? 900 : 1900; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.05; to: 0.96; duration: orbWin.isBusy ? 900 : 1900; easing.type: Easing.InOutSine }
            }

            // Orbita (tryb orbit)
            Canvas {
                id: orbitCanvas
                visible: Store.bgOrbAnim === "orbit" && Store.animations
                anchors.fill: parent
                anchors.margins: -3
                property real angle: 0
                NumberAnimation on angle {
                    from: 0; to: 360
                    duration: orbWin.isBusy ? 1400 : 4200
                    loops: Animation.Infinite
                    running: orbitCanvas.visible && orbWin.shouldShow
                }
                onAngleChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const cx = width / 2, cy = height / 2, rad = Math.min(cx, cy) - 2;
                    const radStart = angle * Math.PI / 180;
                    ctx.lineWidth = 2.4;
                    ctx.lineCap = "round";
                    ctx.strokeStyle = Store.colPrimary;
                    ctx.beginPath();
                    ctx.arc(cx, cy, rad, radStart, radStart + Math.PI * (orbWin.isBusy ? 0.95 : 0.52));
                    ctx.stroke();
                    // Mała planeta na końcu łuku
                    const px = cx + Math.cos(radStart + Math.PI * (orbWin.isBusy ? 0.95 : 0.52)) * rad;
                    const py = cy + Math.sin(radStart + Math.PI * (orbWin.isBusy ? 0.95 : 0.52)) * rad;
                    ctx.fillStyle = Store.colOnPrimaryContainer;
                    ctx.beginPath();
                    ctx.arc(px, py, 2.5, 0, Math.PI * 2);
                    ctx.fill();
                }
            }

            // Pasek postępu pobierania
            CircularProgress {
                anchors.fill: parent
                anchors.margins: -1
                visible: Store.activeTasks.length > 0
                value: Store.progress
                color: Store.colPrimary
                track: Qt.alpha(Store.colPrimary, 0.2)
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 3
                radius: width / 2
                color: orbWin.isBusy ? Store.colPrimary : Store.colPrimaryContainer
                border.width: 1
                border.color: Qt.alpha(Store.colPrimary, 0.55)
                MIcon {
                    anchors.centerIn: parent
                    text: Store.activeTasks.length > 0 ? "downloading" : Store.globalRefreshing ? "sync" : "storefront"
                    fill: 1
                    size: orbWin.baseSize * 0.44
                    color: orbWin.isBusy ? Store.colOnPrimary : Store.colOnPrimaryContainer
                    RotationAnimation on rotation {
                        running: Store.globalRefreshing && Store.activeTasks.length === 0 && Store.animations && orbWin.shouldShow
                        from: 0; to: 360; duration: 1500; loops: Animation.Infinite
                    }
                }
            }

            // Licznik aktualizacji / zadań
            Rectangle {
                visible: Store.activeTasks.length > 0 || Store.updateCount > 0 || (Store.selfUpdate?.hasUpdate ?? false)
                anchors { right: parent.right; top: parent.top; margins: -1 }
                width: Math.max(18, bc.implicitWidth + 8)
                height: 18
                radius: 9
                color: Store.activeTasks.length > 0 ? Store.colPrimary : Store.colError
                border.width: 1.5
                border.color: Store.colLayer1
                SText {
                    id: bc
                    anchors.centerIn: parent
                    text: Store.activeTasks.length > 0 ? Store.activeTasks.length : (Store.updateCount > 0 ? Store.updateCount : "!")
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    color: Store.activeTasks.length > 0 ? Store.colOnPrimary : Store.c("on_error", "#ffffff")
                }
            }
        }

        MouseArea {
            id: hoverArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: m => {
                if (m.button === Qt.RightButton)
                    Store.orbMenuOpen = !Store.orbMenuOpen;
                else
                    Store.showWindow();
            }
        }
    }
}
