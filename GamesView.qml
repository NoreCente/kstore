// Strona „Gry”: darmowe gry z Epic, promocje i bestsellery Steam, launchery gier
import QtQuick
import QtQuick.Controls

Flickable {
    id: gv
    contentHeight: col.implicitHeight + 120
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}
    readonly property var g: Store.games
    function fmtDate(iso) {
        if (!iso) return "";
        const d = new Date(iso);
        return d.toLocaleDateString(Qt.locale("pl_PL"), "d MMMM");
    }
    function money(v, cur) { return v.toLocaleString(Qt.locale("pl_PL"), "f", 2) + " " + (cur === "PLN" ? "zł" : cur); }

    Column {
        id: col
        x: 24
        width: gv.width - 48
        spacing: 28

        // nagłówek
        Rectangle {
            width: parent.width
            height: 150
            radius: Store.r(30)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Store.colTertiaryContainer }
                GradientStop { position: 1; color: Store.colPrimaryContainer }
            }
            MIcon {
                anchors { right: parent.right; rightMargin: 30; verticalCenter: parent.verticalCenter }
                text: "sports_esports"; fill: 1; size: 120
                color: Qt.alpha(Store.colOnPrimaryContainer, 0.18)
                rotation: -12
                SequentialAnimation on rotation {
                    running: gv.visible; loops: Animation.Infinite
                    NumberAnimation { to: 8; duration: 2600; easing.type: Easing.InOutSine }
                    NumberAnimation { to: -12; duration: 2600; easing.type: Easing.InOutSine }
                }
            }
            Column {
                anchors { left: parent.left; leftMargin: 32; verticalCenter: parent.verticalCenter }
                spacing: 6
                SText { text: "Gry"; font.pixelSize: 34; font.weight: Font.Bold; color: Store.colOnTertiaryContainer }
                SText {
                    text: "Darmowe gry z Epic, promocje Steam i launchery – Epic i GOG działają przez Heroic"
                    color: Store.colOnTertiaryContainer; opacity: 0.85; font.pixelSize: 14
                }
            }
        }

        Spinner { visible: Store.gamesLoading; anchors.horizontalCenter: parent.horizontalCenter; size: 32 }
        SText {
            visible: Object.keys(gv.g.errors ?? {}).length > 0
            text: "⚠ " + Object.keys(gv.g.errors ?? {}).map(k => k + ": " + gv.g.errors[k]).join(" · ")
            color: Store.colError
            font.pixelSize: 13
        }

        HRow {
            title: "Za darmo w Epic Games"
            icon: "redeem"
            subtitle: "odbierasz w sklepie Epic, grasz przez Heroic"
            model: gv.g.epic ?? []
            itemWidth: 300
            delegate: GameTile {
                required property var modelData
                game: modelData
                highlight: modelData.now
                badge: modelData.now ? "ZA DARMO" : "WKRÓTCE"
                sub: modelData.now ? "do " + gv.fmtDate(modelData.end) + (modelData.price ? " · <s>" + modelData.price + "</s>" : "")
                    : "od " + gv.fmtDate(modelData.start)
            }
        }

        // launchery
        Column {
            width: parent.width
            spacing: 10
            Row {
                spacing: 10
                Rectangle { width: 32; height: 32; radius: Store.r(11); color: Store.colSecondaryContainer
                    MIcon { anchors.centerIn: parent; text: "joystick"; fill: 1; size: 19; color: Store.colOnSecondaryContainer } }
                SText { text: "Launchery i sklepy z grami"; font.pixelSize: 19; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
            }
            Grid {
                id: lg
                width: parent.width
                columns: Math.max(1, Math.floor((width + Store.gap) / (Store.minCardWidth + Store.gap)))
                spacing: Store.gap
                Repeater {
                    model: Store.launchers.map(l => Store.catalogItem("flatpak", l[0]) ?? { source: "flatpak", id: l[0], name: l[1], summary: l[2], icon: "", installed: false })
                    AppCard {
                        required property var modelData
                        required property int index
                        width: (lg.width - Store.gap * (lg.columns - 1)) / lg.columns
                        item: Object.assign({}, modelData, { summary: Store.launchers[index][2] })
                    }
                }
            }
        }

        HRow {
            title: "Promocje na Steam"
            icon: "percent"
            model: gv.g.steamSpecials ?? []
            delegate: GameTile {
                required property var modelData
                game: modelData
                badge: modelData.discount > 0 ? "-" + modelData.discount + "%" : ""
                highlight: true
                sub: (modelData.oldPrice > modelData.price ? "<s>" + gv.money(modelData.oldPrice, modelData.currency) + "</s>  " : "") + gv.money(modelData.price, modelData.currency)
            }
        }
        HRow {
            title: "Bestsellery Steam"
            icon: "trending_up"
            model: gv.g.steamTop ?? []
            delegate: GameTile {
                required property var modelData
                game: modelData
                badge: modelData.discount > 0 ? "-" + modelData.discount + "%" : ""
                sub: modelData.price > 0 ? gv.money(modelData.price, modelData.currency) : "Darmowa"
            }
        }

        Btn {
            anchors.horizontalCenter: parent.horizontalCenter
            kind: "tonal"; icon: "grid_view"; text: "Wszystkie gry w katalogu (" + (Store.catalog.filter(x => x.cats.includes("games")).length) + ")"
            implicitHeight: 44
            onClicked: { Store.go("catalog", ""); Store.setCategory("games"); }
        }
    }
}
