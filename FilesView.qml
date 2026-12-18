// Instalacja z pliku i z GitHuba: przeciągnij plik, wybierz z dysku albo wklej repozytorium.
// Obsługuje: .exe/.msi (Wine), AppImage, .deb, .rpm, .pkg.tar.*, .flatpak, archiwa (Linux i Windows).
import QtQuick
import QtQuick.Controls

Flickable {
    id: fv
    contentHeight: col.implicitHeight + 100
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}
    function fmtSize(b) { return b > 1073741824 ? (b / 1073741824).toFixed(1) + " GB" : (b / 1048576).toFixed(b > 104857600 ? 0 : 1) + " MB"; }
    readonly property var kinds: [["exe", "window", "Programy Windows (Wine)"], ["winzip", "folder_zip", "Archiwa z programem Windows"],
        ["archive", "folder_zip", "Archiwa z programem Linux"], ["appimage", "rocket_launch", "AppImage"], ["deb", "deployed_code_update", "Pakiety .deb"],
        ["rpm", "deployed_code_update", "Pakiety .rpm"], ["pacman", "inventory_2", "Pakiety Arch"], ["flatpak", "package_2", "Pliki Flatpak"]]

    Column {
        id: col
        x: 24
        width: fv.width - 48
        spacing: 22

        // ---------- dwie duże karty: plik / GitHub
        Row {
            width: parent.width
            spacing: 16
            Rectangle { // przeciągnij lub wybierz plik
                id: dropCard
                width: (parent.width - 16) / 2
                height: 230
                radius: Store.r(30)
                color: Store.colPrimaryContainer
                border.width: 2
                border.color: Qt.alpha(Store.colOnPrimaryContainer, 0.25)
                Column {
                    anchors.centerIn: parent
                    spacing: 12
                    MIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "upload_file"; fill: 1; size: 56; color: Store.colOnPrimaryContainer
                        SequentialAnimation on y {
                            running: fv.visible; loops: Animation.Infinite
                            NumberAnimation { to: -6; duration: 900; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 0; duration: 900; easing.type: Easing.InOutSine }
                        }
                    }
                    SText { anchors.horizontalCenter: parent.horizontalCenter; text: "Przeciągnij plik na okno"; font.pixelSize: 20; font.weight: Font.Bold; color: Store.colOnPrimaryContainer }
                    SText { anchors.horizontalCenter: parent.horizontalCenter; text: ".exe  .msi  .AppImage  .deb  .rpm  .pkg.tar.zst  .flatpak  .zip  .tar.gz"; font.pixelSize: 12; color: Store.colOnPrimaryContainer; opacity: 0.8 }
                    Btn { anchors.horizontalCenter: parent.horizontalCenter; icon: "folder_open"; text: "Wybierz plik…"; implicitHeight: 42; onClicked: Store.pickFile() }
                }
            }
            Rectangle { // GitHub
                width: (parent.width - 16) / 2
                height: 230
                radius: Store.r(30)
                color: Store.c("inverse_surface", "#e3e2e9")
                readonly property color fg: Store.c("inverse_on_surface", "#2f3036")
                Column {
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 28 }
                    spacing: 12
                    Row {
                        spacing: 10
                        MIcon { text: "code_blocks"; fill: 1; size: 34; color: parent.parent.parent.fg; anchors.verticalCenter: parent.verticalCenter }
                        SText { text: "Zainstaluj z GitHuba"; font.pixelSize: 20; font.weight: Font.Bold; color: parent.parent.parent.fg; anchors.verticalCenter: parent.verticalCenter }
                    }
                    SText {
                        width: parent.width
                        text: "Wklej link albo właściciel/repozytorium – AppStore wybierze najlepszy plik z najnowszego wydania (pakiet Arch → AppImage → Flatpak → .deb → .rpm → archiwum → .exe)."
                        wrapMode: Text.WordWrap; font.pixelSize: 12; color: parent.parent.fg; opacity: 0.8
                    }
                    Rectangle {
                        width: parent.width; height: 46; radius: 23
                        color: Store.colLayer1
                        TextField {
                            id: ghField
                            anchors { left: parent.left; right: ghBtn.left; leftMargin: 18; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            background: null
                            placeholderText: "np. obsidianmd/obsidian-releases albo https://github.com/…"
                            placeholderTextColor: Store.colSubtext
                            color: Store.colOnSurface
                            font.family: Store.fontMain; font.pixelSize: 14
                            onAccepted: Store.ghLookup(text)
                        }
                        Btn { id: ghBtn; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } icon: "search"; text: "Sprawdź"; busy: Store.ghLoading; onClicked: Store.ghLookup(ghField.text) }
                    }
                }
            }
        }

        // ---------- wynik z GitHuba: pliki w wydaniu
        Rectangle {
            visible: Store.ghInfo !== null || Store.ghError !== ""
            width: parent.width
            height: ghCol.implicitHeight + 36
            radius: Store.r(26)
            color: Store.colLayer2
            Column {
                id: ghCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                spacing: 10
                SText { visible: Store.ghError !== ""; text: "⚠ " + Store.ghError; color: Store.colError; width: parent.width; wrapMode: Text.WordWrap }
                Row {
                    visible: Store.ghInfo !== null
                    spacing: 14
                    AppIcon { item: Store.ghInfo ? Store.ghItem(Store.ghInfo) : null; size: 56 }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        SText { text: (Store.ghInfo?.name ?? "") + "  ·  " + (Store.ghInfo?.tag ?? "") + (Store.ghInfo?.prerelease ? "  (wersja testowa)" : ""); font.pixelSize: 18; font.weight: Font.Bold }
                        SText { text: Store.ghInfo?.description ?? ""; color: Store.colSubtext; font.pixelSize: 13; width: Math.min(implicitWidth, ghCol.width - 220); elide: Text.ElideRight }
                        SText { text: "★ " + (Store.ghInfo?.stars ?? 0) + "   ·   " + (Store.ghInfo?.repo ?? ""); color: Store.colSubtext; font.pixelSize: 12 }
                    }
                }
                Repeater {
                    model: Store.ghInfo?.assets ?? []
                    Rectangle {
                        id: arow
                        required property var modelData
                        required property int index
                        width: ghCol.width
                        height: 56
                        radius: Store.r(16)
                        color: index === 0 ? Qt.alpha(Store.colPrimary, 0.12) : Store.colLayer1
                        border.width: index === 0 ? 1 : 0
                        border.color: Store.colPrimary
                        MIcon { id: aic; anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                            text: ({ pacman: "inventory_2", appimage: "rocket_launch", flatpak: "package_2", deb: "deployed_code_update", rpm: "deployed_code_update", archive: "folder_zip", winzip: "folder_zip", exe: "window" })[arow.modelData.kind] ?? "draft"
                            color: Store.colPrimary; fill: 1 }
                        Column {
                            anchors { left: aic.right; leftMargin: 12; right: abtn.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            SText { width: parent.width; text: arow.modelData.name; font.pixelSize: 14; font.weight: Font.DemiBold; elide: Text.ElideMiddle }
                            SText { text: arow.modelData.label + " · " + fv.fmtSize(arow.modelData.size) + (arow.index === 0 ? " · polecany" : ""); font.pixelSize: 12; color: arow.index === 0 ? Store.colPrimary : Store.colSubtext }
                        }
                        Btn {
                            id: abtn
                            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            kind: arow.index === 0 ? "filled" : "tonal"
                            icon: "download"; text: "Zainstaluj"
                            busy: Store.taskFor(Store.ghItem(Store.ghInfo)) !== null
                            onClicked: Store.installAsset(Store.ghInfo, arow.modelData)
                        }
                    }
                }
            }
        }

        // ---------- pliki w Pobranych
        Item {
            width: parent.width; height: 36
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                Rectangle { width: 32; height: 32; radius: Store.r(11); color: Store.colSecondaryContainer
                    MIcon { anchors.centerIn: parent; text: "download_for_offline"; fill: 1; size: 19; color: Store.colOnSecondaryContainer } }
                SText { text: "Pliki w Pobranych"; font.pixelSize: 20; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                SText { text: Store.localFiles.length; color: Store.colSubtext; anchors.verticalCenter: parent.verticalCenter }
            }
            Btn { anchors { right: parent.right; verticalCenter: parent.verticalCenter } kind: "tonal"; icon: "refresh"; text: "Odśwież"; busy: Store.installedLoading; onClicked: Store.loadInstalled() }
        }
        SText { visible: Store.localFiles.length === 0 && !Store.installedLoading; text: "Brak plików do zainstalowania w ~/Pobrane"; color: Store.colSubtext }
        // lista plików: pełna nazwa, ścieżka, rodzaj i rozmiar w jednym wierszu
        Repeater {
            model: Store.localFiles
            Rectangle {
                id: frow
                required property var modelData
                required property int index
                readonly property var task: Store.taskFor(modelData)
                width: col.width
                height: 68
                radius: Store.r(20)
                color: fma.containsMouse ? Store.colLayer3 : Store.colLayer2
                Behavior on color { ColorAnimation { duration: Store.dur(150) } }
                opacity: 0
                Component.onCompleted: fin.start()
                SequentialAnimation { id: fin; PauseAnimation { duration: Store.dur(Math.min(frow.index * 30, 300)) }
                    NumberAnimation { target: frow; property: "opacity"; to: 1; duration: Store.dur(220) } }
                MouseArea { id: fma; anchors.fill: parent; hoverEnabled: true }
                Rectangle {
                    id: fic
                    anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    width: 44; height: 44; radius: Store.r(14)
                    readonly property bool win: frow.modelData.kind === "exe" || frow.modelData.kind === "winzip"
                    color: win ? Store.colTertiaryContainer : Store.colSecondaryContainer
                    MIcon {
                        anchors.centerIn: parent; fill: 1
                        color: fic.win ? Store.colOnTertiaryContainer : Store.colOnSecondaryContainer
                        text: (fv.kinds.find(k => k[0] === frow.modelData.kind) ?? ["", "draft"])[1]
                    }
                }
                Column {
                    anchors { left: fic.right; leftMargin: 14; right: fmeta.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    SText { width: parent.width; text: frow.modelData.id.split("/").pop(); font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideMiddle }
                    SText {
                        width: parent.width
                        text: frow.task && frow.task.status === "running" ? (frow.task.line || "Instaluję…") : frow.modelData.summary
                        color: frow.task ? Store.colPrimary : Store.colSubtext
                        font.pixelSize: 12; elide: Text.ElideMiddle
                    }
                }
                Row {
                    id: fmeta
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 12
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: kl.implicitWidth + 18; height: 26; radius: 13
                        color: Store.colLayer1
                        SText { id: kl; anchors.centerIn: parent; text: frow.modelData.kindLabel; font.pixelSize: 11; font.weight: Font.DemiBold; color: Store.colOnSurfaceVariant }
                    }
                    SText { anchors.verticalCenter: parent.verticalCenter; text: fv.fmtSize(frow.modelData.size); font.pixelSize: 12; color: Store.colSubtext; width: 62; horizontalAlignment: Text.AlignRight }
                    ActionButton { anchors.verticalCenter: parent.verticalCenter; item: frow.modelData }
                }
            }
        }
    }
}
