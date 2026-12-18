// Szczegóły aplikacji: duża ikona, przyciski, zrzuty ekranu, opis, informacje
import QtQuick
import QtQuick.Controls
import QtQuick.Effects

Flickable {
    id: d
    readonly property var it: Store.details
    readonly property var info: Store.detailsData
    readonly property bool inst: it ? Store.isInstalled(it) : false
    readonly property var task: it ? Store.taskFor(it) : null
    contentHeight: col.implicitHeight + 40
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}

    Column {
        id: col
        width: Math.min(d.width - 48, 980)
        anchors.horizontalCenter: parent.horizontalCenter
        y: 4
        spacing: 18

        Btn {
            kind: "text"
            icon: "arrow_back"
            text: "Wróć"
            pad: 10
            onClicked: Store.details = null
        }

        // nagłówek: karta w kolorze akcentu z dużą ikoną
        Rectangle {
            id: heroBox
            width: parent.width
            height: 196
            radius: Store.r(30)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Store.mix(Store.colPrimaryContainer, Store.colLayer2, 0.55) }
                GradientStop { position: 1; color: Store.colLayer2 }
            }
            // dekoracja: duża, przygaszona ikona źródła w tle
            MIcon {
                anchors { right: parent.right; rightMargin: 210; verticalCenter: parent.verticalCenter }
                text: Store.sourceInfo[d.it?.source ?? "arch"]?.icon ?? "apps"
                fill: 1; size: 150
                color: Qt.alpha(Store.colOnSurface, 0.05)
                rotation: -12
            }
            AppIcon {
                id: big
                item: d.it && !d.it.icon && d.info?.icon ? Object.assign({}, d.it, { icon: d.info.icon }) : d.it
                size: 112
                anchors { left: parent.left; leftMargin: 28; verticalCenter: parent.verticalCenter }
                scale: d.it ? 1 : 0.6
                Behavior on scale { NumberAnimation { duration: Store.dur(500); easing.type: Easing.BezierSpline; easing.bezierCurve: Store.curveSpatial } }
            }
            Column {
                anchors { left: big.right; leftMargin: 24; right: actions.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                spacing: 8
                SText {
                    width: parent.width
                    text: d.info?.name || (d.it?.name ?? "")
                    font.pixelSize: 32
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                }
                SText {
                    width: parent.width
                    text: d.it?.summary || d.info?.summary || (d.info?.description ?? "").split("\n")[0]
                    color: Store.colOnSurfaceVariant
                    font.pixelSize: 15
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Row {
                    spacing: 8
                    SourceBadge { source: d.it?.source ?? "arch" }
                    SText {
                        visible: (d.it?.developer ?? "") !== ""
                        text: d.it?.developer ?? ""
                        color: Store.colSubtext
                        font.pixelSize: 13
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    SText {
                        visible: (d.it?.votes ?? 0) > 0
                        text: "·  " + (d.it?.votes ?? 0) + " głosów AUR"
                        color: Store.colSubtext
                        font.pixelSize: 13
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
            Column {
                id: actions
                anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter }
                spacing: 8
                ActionButton {
                    anchors.right: parent.right
                    item: d.it
                    implicitHeight: 44
                    pad: 22
                    visible: !(d.it?.source === "appimage" && !d.it?.auto && !d.inst)
                }
                Row {
                    anchors.right: parent.right
                    spacing: 6

                    Btn {
                        visible: d.it !== null
                        kind: Store.isFavorite(d.it) ? "tonal" : "outlined"
                        icon: "favorite"
                        pad: 10
                        onClicked: Store.toggleFavorite(d.it)
                    }
                    Btn {
                        visible: d.it !== null && Store.installCommand(d.it) !== ""
                        kind: "outlined"; icon: "terminal"; text: "Kopiuj"
                        onClicked: Store.copyText(Store.installCommand(d.it))
                    }
                    Btn {
                        visible: (d.info?.homepage ?? "") !== ""
                        kind: "outlined"; icon: "language"; text: "Strona"
                        onClicked: Store.openUrl(d.info.homepage)
                    }
                    Btn {
                        visible: d.inst && !d.task
                        kind: "danger"; icon: "delete"; text: "Usuń"
                        onClicked: Store.enqueue("remove", d.it)
                    }
                }
            }
        }

        // wybór źródła, gdy aplikacja jest dostępna w kilku miejscach
        Column {
            visible: (d.it?.variants?.length ?? 0) > 1
            width: parent.width
            spacing: 8
            SText { text: "Zainstaluj z:"; font.pixelSize: 14; font.weight: Font.DemiBold; color: Store.colOnSurfaceVariant }
            Flow {
                width: parent.width
                spacing: 8
                Repeater {
                    model: d.it?.variants ?? []
                    Rectangle {
                        id: vchip
                        required property var modelData
                        readonly property bool sel: modelData.source === d.it?.source && modelData.id === d.it?.id
                        readonly property bool vinst: Store.isInstalled(modelData)
                        width: vrow.implicitWidth + 24
                        height: 52
                        radius: Store.r(16)
                        color: sel ? Store.sourceColor(modelData.source) : vma.containsMouse ? Store.colLayer3 : Store.colLayer2
                        border.width: sel ? 2 : 0
                        border.color: Store.sourceOnColor(modelData.source)
                        Behavior on color { ColorAnimation { duration: Store.dur(150) } }
                        Row {
                            id: vrow
                            anchors.centerIn: parent
                            spacing: 10
                            MIcon { text: Store.sourceInfo[vchip.modelData.source]?.icon ?? "apps"; fill: 1; color: vchip.sel ? Store.sourceOnColor(vchip.modelData.source) : Store.colOnSurfaceVariant; anchors.verticalCenter: parent.verticalCenter }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                SText { text: Store.sourceInfo[vchip.modelData.source]?.label ?? vchip.modelData.source; font.pixelSize: 13; font.weight: Font.DemiBold; color: vchip.sel ? Store.sourceOnColor(vchip.modelData.source) : Store.colOnSurface }
                                SText {
                                    text: (vchip.vinst ? "zainstalowana · " : "") + (vchip.modelData.version || (vchip.modelData.source === "flatpak" ? "Flathub" : vchip.modelData.id))
                                    font.pixelSize: 11
                                    color: vchip.sel ? Store.sourceOnColor(vchip.modelData.source) : Store.colSubtext
                                    width: Math.min(implicitWidth, 200); elide: Text.ElideRight
                                }
                            }
                        }
                        MouseArea {
                            id: vma
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Store.openDetails(Object.assign({}, vchip.modelData, { variants: d.it.variants }))
                        }
                    }
                }
            }
        }

        // pliki w najnowszym wydaniu GitHub – można wybrać dowolny
        Connections {
            target: Store
            function onDetailsChanged() { if (Store.details?.source === "github") Store.ghLookup(Store.details.id); }
        }
        Card {
            visible: d.it?.source === "github" && (Store.ghLoading || (Store.ghInfo?.repo ?? "").toLowerCase() === (d.it?.id ?? "").toLowerCase())
            title: "Pliki w wydaniu " + (Store.ghInfo?.tag ?? "")
            Spinner { visible: Store.ghLoading }
            Repeater {
                model: Store.ghInfo && d.it && Store.ghInfo.repo.toLowerCase() === d.it.id.toLowerCase() ? Store.ghInfo.assets : []
                Item {
                    id: ga
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: 46
                    MIcon { id: gic; anchors.verticalCenter: parent.verticalCenter; color: Store.colPrimary; fill: 1
                        text: ({ pacman: "inventory_2", appimage: "rocket_launch", flatpak: "package_2", deb: "deployed_code_update", rpm: "deployed_code_update", archive: "folder_zip", winzip: "folder_zip", exe: "window" })[ga.modelData.kind] ?? "draft" }
                    Column {
                        anchors { left: gic.right; leftMargin: 12; right: gb.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        SText { width: parent.width; text: ga.modelData.name; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideMiddle }
                        SText { text: ga.modelData.label + " · " + (ga.modelData.size / 1048576).toFixed(1) + " MB" + (ga.index === 0 ? " · polecany" : ""); font.pixelSize: 11; color: ga.index === 0 ? Store.colPrimary : Store.colSubtext }
                    }
                    Btn { id: gb; anchors { right: parent.right; verticalCenter: parent.verticalCenter } kind: ga.index === 0 ? "filled" : "tonal"; icon: "download"; text: "Zainstaluj"
                        busy: d.task !== null; onClicked: Store.installAsset(Store.ghInfo, ga.modelData) }
                }
            }
        }

        // log bieżącej operacji
        Rectangle {
            visible: d.task !== null
            width: parent.width
            height: 44
            radius: Store.r(14)
            color: Store.colLayer1
            Row {
                anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                spacing: 10
                Spinner { anchors.verticalCenter: parent.verticalCenter }
                SText {
                    width: parent.width - 40
                    anchors.verticalCenter: parent.verticalCenter
                    text: d.task?.status === "queued" ? "Czeka w kolejce…" : (Store.lastLine || "Uruchamiam…")
                    color: Store.colOnSurfaceVariant
                    font.pixelSize: 13
                    elide: Text.ElideMiddle
                }
            }
        }

        Spinner {
            visible: Store.detailsLoading
            anchors.horizontalCenter: parent.horizontalCenter
        }

        ListView {
            id: shots
            visible: (d.info?.screenshots ?? []).length > 0
            width: parent.width
            height: 300
            orientation: ListView.Horizontal
            spacing: 12
            clip: true
            model: d.info?.screenshots ?? []
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.horizontal: ScrollBar {}
            delegate: Rectangle {
                required property string modelData
                height: 290
                width: Math.max(200, shotImg.status === Image.Ready ? shotImg.paintedWidth : 480)
                radius: Store.r(17)
                color: Store.colLayer1
                clip: true
                Image {
                    id: shotImg
                    anchors.fill: parent
                    source: parent.modelData
                    asynchronous: true
                    fillMode: Image.PreserveAspectFit
                    sourceSize.height: 580
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Store.dur(300) } }
                }
                Spinner { anchors.centerIn: parent; visible: shotImg.status === Image.Loading }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Store.lightbox = { list: d.info.screenshots, index: d.info.screenshots.indexOf(parent.modelData) } }
            }
        }

        Card {
            visible: (d.info?.description ?? "") !== ""
            title: "Opis"
            SText {
                width: parent.width
                text: d.info?.description ?? ""
                wrapMode: Text.WordWrap
                font.pixelSize: 14
                lineHeight: 1.25
                color: Store.colOnSurfaceVariant
                textFormat: Text.PlainText
            }
        }

        Card {
            visible: (d.info?.fields ?? []).length > 0
            title: "Informacje"
            Repeater {
                model: d.info?.fields ?? []
                Item {
                    required property var modelData
                    width: parent.width
                    height: Math.max(28, val.implicitHeight + 8)
                    SText {
                        id: lbl
                        width: 190
                        text: parent.modelData[0]
                        color: Store.colSubtext
                        font.pixelSize: 13
                        anchors.top: parent.top
                        anchors.topMargin: 4
                    }
                    SText {
                        id: val
                        readonly property bool link: parent.modelData[1].startsWith("http")
                        anchors { left: lbl.right; right: parent.right; top: parent.top; topMargin: 4 }
                        text: parent.modelData[1]
                        wrapMode: Text.WrapAnywhere
                        font.pixelSize: 13
                        color: link ? Store.colPrimary : Store.colOnSurface
                        font.underline: link && lma.containsMouse
                        MouseArea {
                            id: lma
                            anchors.fill: parent
                            enabled: val.link
                            hoverEnabled: true
                            cursorShape: val.link ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: Store.openUrl(val.text)
                        }
                    }
                }
            }
        }

        Shelf {
            width: parent.width
            title: "Podobne aplikacje"
            icon: "auto_awesome"
            category: d.it?.cats?.[0] ?? ""
            items: {
                const c = d.it?.cats?.[0];
                if (!c || !d.it) return [];
                const me = Store.norm(d.it.name);
                return Store.shelf(c, 14, "").filter(g => Store.norm(g.name) !== me).slice(0, 12);
            }
        }

        SText {
            visible: d.it?.source === "aur"
            width: parent.width
            text: "Pakiety z AUR tworzy społeczność i są budowane na Twoim komputerze (yay/paru w tle, postęp w panelu pobierania). Przed instalacją możesz przejrzeć PKGBUILD na stronie AUR (link wyżej)."
            color: Store.colSubtext
            font.pixelSize: 13
            wrapMode: Text.WordWrap
        }
    }
}
