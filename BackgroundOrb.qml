// Pływająca ikona działania w tle KStore 7.3 – idealnie koncentryczna, stały kwadratowy rozmiar
// (zero zniekształceń owalu i zero przycinania orbity), tooltip i menu w osobnych PopupWindow.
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
    readonly property int winSize: baseSize + 28
    readonly property bool isBusy: Store.activeTasks.length > 0 || Store.globalRefreshing
    readonly property bool hasAlert: Store.updateCount > 0 || (Store.selfUpdate?.hasUpdate ?? false) || Store.selfUpdatedNeedsRestart
    readonly property string glyphName: Store.activeTasks.length > 0 ? "downloading" : Store.globalRefreshing ? "sync" : "storefront"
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
        left: 14
        right: 14
        top: 14
        bottom: 14
    }

    // Stały kwadratowy rozmiar – compositor nigdy nie rozciąga ani nie przycina orbity
    implicitWidth: winSize
    implicitHeight: winSize

    // Popup z opisem stanu po najechaniu (osobne okno – nie deformuje ikony)
    PopupWindow {
        id: tipPop
        anchor.window: orbWin
        anchor.rect.x: orbWin.isRight ? -implicitWidth - 4 : orbWin.winSize + 4
        anchor.rect.y: Math.round((orbWin.winSize - implicitHeight) / 2)
        implicitWidth: 224
        implicitHeight: tipCol.implicitHeight + 18
        color: "transparent"
        visible: orbWin.shouldShow && hoverArea.containsMouse && !Store.orbMenuOpen

        Rectangle {
            anchors.fill: parent
            radius: Store.r(14)
            color: Qt.alpha(Store.colLayer1, 0.96)
            border.width: 1
            border.color: Store.colOutlineVariant
            Column {
                id: tipCol
                anchors { left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14; verticalCenter: parent.verticalCenter }
                spacing: 1
                SText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: "KStore " + Store.version
                    font.pixelSize: 12; font.weight: Font.Bold; color: Store.colOnSurface
                }
                SText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: orbWin.statusLine
                    font.pixelSize: 11
                    color: orbWin.isBusy ? Store.colPrimary : orbWin.hasAlert ? Store.colError : Store.colSubtext
                }
            }
        }
    }

    // Szybkie menu po prawym kliknięciu (osobne PopupWindow)
    PopupWindow {
        id: menuPop
        anchor.window: orbWin
        anchor.rect.x: orbWin.isRight ? orbWin.winSize - implicitWidth : 0
        anchor.rect.y: orbWin.isBottom ? -implicitHeight - 6 : orbWin.winSize + 6
        implicitWidth: 224
        implicitHeight: menuCol.implicitHeight + 16
        color: "transparent"
        visible: orbWin.shouldShow && Store.orbMenuOpen

        Rectangle {
            anchors.fill: parent
            radius: Store.r(16)
            color: Qt.alpha(Store.colLayer1, 0.97)
            border.width: 1
            border.color: Store.colOutlineVariant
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
                                text: mItem.modelData[0]; size: 17
                                color: mItem.index === 5 ? Store.colError : Store.colPrimary
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            SText {
                                text: mItem.modelData[1]; font.pixelSize: 12; font.weight: Font.Medium
                                color: mItem.index === 5 ? Store.colError : Store.colOnSurface
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        MouseArea {
                            id: miMa
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { Store.orbMenuOpen = false; mItem.modelData[2](); }
                        }
                    }
                }
            }
        }
    }

    // Idealnie wyśrodkowana, koncentryczna ikona
    Item {
        id: stage
        anchors.centerIn: parent
        width: orbWin.winSize
        height: orbWin.winSize

        // Fala pulse (mieści się w pełni wewnątrz 84×84)
        Rectangle {
            id: pulseRing
            visible: Store.bgOrbAnim === "pulse" && Store.animations && orbWin.shouldShow
            anchors.centerIn: parent
            width: orbWin.baseSize
            height: orbWin.baseSize
            radius: width / 2
            color: "transparent"
            border.width: 2
            border.color: orbWin.hasAlert && !orbWin.isBusy ? Store.colError : Store.colPrimary
            opacity: 0
            scale: 1
            ParallelAnimation {
                running: pulseRing.visible
                loops: Animation.Infinite
                NumberAnimation { target: pulseRing; property: "scale"; from: 0.92; to: 1.38; duration: orbWin.isBusy ? 1150 : 2100; easing.type: Easing.OutCubic }
                NumberAnimation { target: pulseRing; property: "opacity"; from: 0.65; to: 0.0; duration: orbWin.isBusy ? 1150 : 2100; easing.type: Easing.OutCubic }
            }
        }

        // Tor i łuk orbity – koncentryczne z kołem głównym, 8 px marginesu od krawędzi okna
        Canvas {
            id: orbitCanvas
            visible: Store.bgOrbAnim === "orbit" && Store.animations
            anchors.fill: parent
            antialiasing: true
            property real angle: 0
            NumberAnimation on angle {
                from: 0; to: 360
                duration: orbWin.isBusy ? 1400 : 3800
                loops: Animation.Infinite
                running: orbitCanvas.visible && orbWin.shouldShow
            }
            onAngleChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const cx = width / 2;
                const cy = height / 2;
                const rad = orbWin.baseSize / 2 + 5;
                // Subtelny pełny tor
                ctx.lineWidth = 1.6;
                ctx.strokeStyle = Qt.alpha(Store.colPrimary, 0.22);
                ctx.beginPath();
                ctx.arc(cx, cy, rad, 0, Math.PI * 2);
                ctx.stroke();
                // Główny świetlisty łuk
                const a0 = angle * Math.PI / 180;
                const span = Math.PI * (orbWin.isBusy ? 0.9 : 0.55);
                ctx.lineWidth = 2.6;
                ctx.lineCap = "round";
                ctx.strokeStyle = Store.colPrimary;
                ctx.beginPath();
                ctx.arc(cx, cy, rad, a0, a0 + span);
                ctx.stroke();
                // Krążący punkt
                const px = cx + Math.cos(a0 + span) * rad;
                const py = cy + Math.sin(a0 + span) * rad;
                ctx.fillStyle = Store.colOnPrimaryContainer;
                ctx.beginPath();
                ctx.arc(px, py, 3, 0, Math.PI * 2);
                ctx.fill();
            }
        }

        // Ciemna otoczka koła (idealne koło)
        Rectangle {
            id: orbShell
            anchors.centerIn: parent
            width: orbWin.baseSize
            height: orbWin.baseSize
            radius: width / 2
            color: Qt.alpha(Store.colLayer1, 0.95)
            border.width: 1
            border.color: hoverArea.containsMouse ? Qt.alpha(Store.colPrimary, 0.7) : Qt.alpha(Store.colOutlineVariant, 0.85)
            scale: hoverArea.pressed ? 0.92 : (hoverArea.containsMouse ? 1.06 : 1.0)
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 160 } }

            SequentialAnimation on scale {
                running: Store.bgOrbAnim === "breathe" && Store.animations && orbWin.shouldShow && !hoverArea.containsMouse && !hoverArea.pressed
                loops: Animation.Infinite
                NumberAnimation { from: 0.95; to: 1.05; duration: orbWin.isBusy ? 900 : 1900; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.05; to: 0.95; duration: orbWin.isBusy ? 900 : 1900; easing.type: Easing.InOutSine }
            }

            // Pasek postępu pobierania
            CircularProgress {
                anchors.fill: parent
                anchors.margins: 1
                visible: Store.activeTasks.length > 0
                value: Store.progress
                color: Store.colPrimary
                track: Qt.alpha(Store.colPrimary, 0.2)
            }

            // Wewnętrzne kolorowe koło
            Rectangle {
                anchors.centerIn: parent
                width: parent.width - 8
                height: width
                radius: width / 2
                color: orbWin.isBusy ? Store.colPrimary : Store.colPrimaryContainer

                MIcon {
                    id: orbGlyph
                    anchors.centerIn: parent
                    text: orbWin.glyphName
                    fill: 1
                    size: Math.round(orbWin.baseSize * 0.42)
                    color: orbWin.isBusy ? Store.colOnPrimary : Store.colOnPrimaryContainer
                    smooth: true
                    antialiasing: true
                    // Zawsze resetuje kąt do 0, gdy ikona wraca do storefront/downloading
                    onTextChanged: if (text !== "sync") rotation = 0
                    RotationAnimation on rotation {
                        id: spinAnim
                        from: 0; to: 360; duration: 1300; loops: Animation.Infinite
                        running: orbGlyph.text === "sync" && Store.animations && orbWin.shouldShow
                        onRunningChanged: if (!running) orbGlyph.rotation = 0
                    }
                }
            }

            // Plakietka z liczbą zadań / aktualizacji
            Rectangle {
                visible: Store.activeTasks.length > 0 || Store.updateCount > 0 || (Store.selfUpdate?.hasUpdate ?? false)
                anchors { right: parent.right; top: parent.top; margins: -3 }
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
            anchors.fill: orbShell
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
