// Menu kontekstowe aplikacji (prawy przycisk myszy na karcie)
import QtQuick

Item {
    id: cm
    anchors.fill: parent
    readonly property var it: Store.menuItem
    readonly property var inst: it ? Store.installedVariant(it) : null
    visible: box.opacity > 0
    z: 400

    MouseArea { anchors.fill: parent; enabled: cm.it !== null; acceptedButtons: Qt.AllButtons; onPressed: Store.closeMenu() }

    readonly property var actions: !it ? [] : [
        inst ? ["open_in_new", "Otwórz", () => Store.launch(inst)] : ["download", "Zainstaluj", () => Store.enqueue("install", it)],
        ["info", "Szczegóły", () => Store.openDetails(it)],
        ["favorite", Store.isFavorite(it) ? "Usuń z ulubionych" : "Dodaj do ulubionych", () => Store.toggleFavorite(it)],
        inst ? ["delete", "Odinstaluj", () => Store.enqueue("remove", inst), true] : null,
        (it.variants?.length ?? 1) > 1 ? ["hub", "Wybierz źródło…", () => Store.openDetails(it)] : null,
        ["terminal", "Kopiuj komendę instalacji", () => Store.copyText(Store.installCommand(it))],
        ["content_copy", "Kopiuj nazwę pakietu", () => Store.copyText(it.id)],
        it.homepage ? ["language", "Strona projektu", () => Store.openUrl(it.homepage)] : null
    ].filter(x => x !== null)

    Rectangle {
        id: box
        x: Math.max(8, Math.min(cm.width - width - 8, Store.menuX))
        y: Math.max(8, Math.min(cm.height - height - 8, Store.menuY))
        width: 240
        height: col.implicitHeight + 16
        radius: Store.r(18)
        color: Store.colLayer3
        border.width: 1
        border.color: Store.colOutlineVariant
        opacity: cm.it ? 1 : 0
        scale: cm.it ? 1 : 0.9
        transformOrigin: Item.TopLeft
        Behavior on opacity { NumberAnimation { duration: Store.dur(140) } }
        Behavior on scale { NumberAnimation { duration: Store.dur(260); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
            Repeater {
                model: cm.actions
                Rectangle {
                    id: row
                    required property var modelData
                    width: col.width
                    height: 40
                    radius: Store.r(12)
                    readonly property color fg: modelData[3] ? Store.colError : Store.colOnSurface
                    color: ma.containsMouse ? Qt.alpha(fg, 0.1) : "transparent"
                    MIcon { id: ic; text: row.modelData[0]; size: 19; color: row.fg; anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter } }
                    SText { text: row.modelData[1]; color: row.fg; font.pixelSize: 14; anchors { left: ic.right; leftMargin: 12; verticalCenter: parent.verticalCenter } }
                    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { const f = row.modelData[2]; Store.closeMenu(); f(); } }
                }
            }
        }
    }
}
