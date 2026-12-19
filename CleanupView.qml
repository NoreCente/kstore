// Porządki KStore 7.4: podgląd zajętości dysku, czyszczenie pamięci podręcznej dla wielu dystrybucji
// (pacman -Sc/-Scc, apt, dnf, zypper, xbps, apk, eopkg oraz komendy dla Nix/Portage).
import QtQuick
import QtQuick.Controls

Flickable {
    id: cv
    contentHeight: col.implicitHeight + 100
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}

    readonly property var c: Store.cleanup
    readonly property real total: c ? (c.total ?? (c.orphansSize + c.pacmanCache + c.yayCache + c.trash + c.storeCache)) : 0
    property string pendingKey: ""
    property string pendingLabel: ""
    property bool orphansExpanded: false

    function requestClean(key, label, destructive) {
        if (destructive && Store.confirmDestructive) {
            pendingKey = key;
            pendingLabel = label;
            return;
        }
        Store.runCleanup(key, label);
    }

    readonly property string pm: c?.nativePM ?? Store.distro.nativePM ?? "arch"
    readonly property string nativeCleanCmd: pm === "nix" ? "nix-collect-garbage -d"
        : pm === "portage" ? "sudo eclean-dist --deep" : ""

    readonly property var rows: !c ? [] : []
        .concat(pm === "arch" || pm === "apt" ? [
            { key: "orphans", icon: "link_off", title: "Osierocone pakiety",
              desc: c.orphans.length ? (orphansExpanded ? c.orphans.join(", ") : c.orphans.slice(0, 8).join(", ") + (c.orphans.length > 8 ? " … (kliknij, aby rozwinąć)" : "")) : "Brak niepotrzebnych zależności",
              bytes: c.orphansSize, meta: c.orphans.length + " pakietów", root: true, active: c.orphans.length > 0, destructive: true, expandable: c.orphans.length > 8 }
        ] : [])
        .concat(pm === "arch" ? [
            { key: Store.cleanupKeepCache ? "pacman-cache-keep" : "pacman-cache", icon: "inventory_2", title: "Pamięć podręczna pacmana",
              desc: (c.pacmanCacheFiles ?? 0) + " plików · " + (Store.cleanupKeepCache ? "Domyślnie: usuwa tylko nieużywane wersje (pacman -Sc)" : "Domyślnie: usuwa wszystkie pliki (pacman -Scc)"),
              bytes: c.pacmanCache, meta: "", root: true, active: c.pacmanCache > 10e6, destructive: !Store.cleanupKeepCache, dualPacman: true }
        ] : pm === "nix" ? [
            { key: "native-cache", icon: "inventory_2", title: "Nix Store (odśmiecanie generacji)",
              desc: "W NixOS pakiety czyści się przez garbage collector. Skopiuj polecenie, aby usunąć stare generacje.",
              bytes: -1, meta: "tylko odczyt", root: false, active: false, readOnly: true, copyCmd: "nix-collect-garbage -d" }
        ] : pm === "portage" ? [
            { key: "native-cache", icon: "inventory_2", title: "Dystrybucje Portage (/var/cache/distfiles)",
              desc: "Pobrane archiwa źródeł Gentoo. Użyj eclean-dist --deep, aby bezpiecznie usunąć nieużywane.",
              bytes: c.pacmanCache, meta: "tylko odczyt", root: false, active: c.pacmanCache > 10e6, readOnly: true, copyCmd: "sudo eclean-dist --deep" }
        ] : pm !== "none" ? [
            { key: "native-cache", icon: "inventory_2", title: "Pamięć podręczna " + Store.nativeShort,
              desc: (c.nativeCachePath || "") + ((c.pacmanCacheFiles ?? 0) > 0 ? " · " + c.pacmanCacheFiles + " plików" : ""),
              bytes: c.pacmanCache, meta: "", root: true, active: c.pacmanCache > 1e6, destructive: false }
        ] : [])
        .concat(Store.supportsAUR ? [
            { key: "yay-cache", icon: "construction", title: "Pamięć podręczna yay / paru (AUR)",
              desc: "Źródła i zbudowane paczki AUR. Następna instalacja zbuduje je od nowa.",
              bytes: c.yayCache, meta: "", root: false, active: c.yayCache > 10e6, destructive: false }
        ] : [])
        .concat([
            { key: "flatpak-unused", icon: "package_2", title: "Nieużywane runtime'y Flatpak",
              desc: c.flatpakUnused.length ? c.flatpakUnused.join(", ") : "Brak nieużywanych runtime'ów",
              bytes: -1, meta: c.flatpakUnused.length + " elementów", root: false, active: c.flatpakUnused.length > 0, destructive: false },
            { key: "trash", icon: "delete", title: "Kosz",
              desc: "Trwale usuwa zawartość kosza (~/.local/share/Trash)",
              bytes: c.trash, meta: (c.trashCount ?? 0) + " elementów", root: false, active: c.trash > 4096, destructive: true },
            { key: "downloads-cache", icon: "downloading", title: "Pobrane instalatory KStore",
              desc: "Tymczasowe pliki .deb/.rpm/.exe/.zip w ~/.cache/kstore/downloads",
              bytes: c.downloadsCache ?? 0, meta: "", root: false, active: (c.downloadsCache ?? 0) > 1e5, destructive: false },
            { key: "store-cache", icon: "storefront", title: "Cała pamięć podręczna KStore",
              desc: "Katalog aplikacji, gry, ikony i pobrane instalatory (odtworzy się przy kolejnym odświeżeniu)",
              bytes: c.storeCache, meta: "", root: false, active: c.storeCache > 1e6, destructive: false },
            { key: "journal", icon: "article", title: "Dziennik systemd (journald)",
              desc: "Tylko podgląd. Aby ograniczyć do 200 MB, skopiuj polecenie i uruchom w terminalu.",
              bytes: c.journal ?? 0, meta: "tylko odczyt", root: false, active: (c.journal ?? 0) > 250e6, readOnly: true, copyCmd: "sudo journalctl --vacuum-size=200M" }
        ])

    Column {
        id: col
        x: 24
        width: cv.width - 48
        spacing: 14

        // Nagłówek + pasek podziału zajętego miejsca
        Rectangle {
            width: parent.width
            height: 158
            radius: Store.r(20)
            color: Store.colPrimaryContainer
            border.width: 1
            border.color: Qt.alpha(Store.colPrimary, 0.3)

            Row {
                anchors { left: parent.left; leftMargin: 24; top: parent.top; topMargin: 22 }
                spacing: 14
                Rectangle {
                    width: 50; height: 50; radius: Store.r(14)
                    color: Store.colPrimary
                    MIcon { anchors.centerIn: parent; text: "mop"; fill: 1; size: 26; color: Store.colOnPrimary }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    SText { text: "Porządki systemowe"; font.pixelSize: Store.sp(24); font.weight: Font.Bold; color: Store.colOnPrimaryContainer }
                    SText {
                        text: Store.cleanupLoading && !cv.c ? "Skanuję katalogi w Go…"
                            : cv.c ? "Do odzyskania: " + Store.fmtBytes(cv.total) + "  ·  odświeżono " + Store.fmtTime(Store.lastUpdated.cleanup)
                            : "Gotowe do przeskanowania"
                        font.pixelSize: Store.sp(13); color: Store.colOnPrimaryContainer; opacity: 0.88
                    }
                }
            }

            Row {
                anchors { right: parent.right; rightMargin: 20; top: parent.top; topMargin: 26 }
                spacing: 8
                Btn {
                    kind: "tonal"; icon: "refresh"; text: "Przelicz"
                    busy: Store.cleanupLoading
                    onClicked: Store.loadCleanup()
                }
            }

            // Proporcjonalny pasek zużycia
            Column {
                visible: cv.c !== null && cv.total > 0
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 22; bottomMargin: 18 }
                spacing: 8
                Rectangle {
                    id: barTrack
                    width: parent.width
                    height: 10
                    radius: 5
                    color: Qt.alpha(Store.colOnPrimaryContainer, 0.14)
                    clip: true
                    Row {
                        anchors.fill: parent
                        spacing: 2
                        Repeater {
                            model: !cv.c ? [] : [
                                [cv.c.pacmanCache, Store.colPrimary],
                                [cv.c.trash, Store.colError],
                                [cv.c.yayCache, Store.mix(Store.colPrimary, "#ffffff", 0.55)],
                                [cv.c.orphansSize, Store.c("tertiary", "#c8a2f0")],
                                [cv.c.storeCache, Qt.alpha(Store.colOnPrimaryContainer, 0.55)]
                            ]
                            Rectangle {
                                required property var modelData
                                height: barTrack.height
                                width: Math.max(modelData[0] > 0 ? 4 : 0, (barTrack.width - 8) * (modelData[0] / Math.max(1, cv.total)))
                                color: modelData[1]
                            }
                        }
                    }
                }
                Row {
                    spacing: 16
                    Repeater {
                        model: !cv.c ? [] : [
                            [Store.nativeShort, cv.c.pacmanCache, Store.colPrimary],
                            ["Kosz", cv.c.trash, Store.colError],
                            ["AUR", Store.supportsAUR ? cv.c.yayCache : 0, Store.mix(Store.colPrimary, "#ffffff", 0.55)],
                            ["Osierocone", cv.c.orphansSize, Store.c("tertiary", "#c8a2f0")],
                            ["KStore", cv.c.storeCache, Qt.alpha(Store.colOnPrimaryContainer, 0.55)]
                        ]
                        Row {
                            required property var modelData
                            visible: modelData[1] > 0
                            spacing: 5
                            Rectangle { width: 8; height: 8; radius: 4; color: parent.modelData[2]; anchors.verticalCenter: parent.verticalCenter }
                            SText { text: parent.modelData[0] + " " + Store.fmtBytes(parent.modelData[1]); font.pixelSize: Store.sp(11); color: Store.colOnPrimaryContainer; opacity: 0.9 }
                        }
                    }
                }
            }
        }

        // Stan błędu
        Rectangle {
            visible: Store.cleanupError !== ""
            width: parent.width
            height: 64
            radius: Store.r(14)
            color: Qt.alpha(Store.colErrorContainer, 0.72)
            Row {
                anchors { left: parent.left; leftMargin: 16; right: retryBtn.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 10
                MIcon { text: "error"; size: 22; color: Store.colOnErrorContainer; anchors.verticalCenter: parent.verticalCenter }
                SText { text: Store.cleanupError; color: Store.colOnErrorContainer; font.pixelSize: Store.sp(13); elide: Text.ElideRight; width: parent.width - 40 }
            }
            Btn { id: retryBtn; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } kind: "tonal"; icon: "refresh"; text: "Ponów"; onClicked: Store.loadCleanup() }
        }

        // Pasek potwierdzenia operacji usuwającej dane
        Rectangle {
            visible: cv.pendingKey !== ""
            width: parent.width
            height: 62
            radius: Store.r(14)
            color: Store.colErrorContainer
            Row {
                anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                spacing: 10
                MIcon { text: "warning"; size: 20; color: Store.colOnErrorContainer; anchors.verticalCenter: parent.verticalCenter }
                SText { text: "Na pewno wykonać: " + cv.pendingLabel + "?"; color: Store.colOnErrorContainer; font.pixelSize: Store.sp(13); font.weight: Font.DemiBold }
            }
            Row {
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                spacing: 8
                Btn { kind: "text"; text: "Anuluj"; onClicked: { cv.pendingKey = ""; cv.pendingLabel = ""; } }
                Btn {
                    kind: "filled"; icon: "delete_forever"; text: "Tak, wyczyść"
                    onClicked: {
                        const k = cv.pendingKey, l = cv.pendingLabel;
                        cv.pendingKey = ""; cv.pendingLabel = "";
                        Store.runCleanup(k, l);
                    }
                }
            }
        }

        // Stan pusty (pierwsze ładowanie)
        Column {
            visible: Store.cleanupLoading && !cv.c
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 30
            spacing: 10
            Spinner { anchors.horizontalCenter: parent.horizontalCenter; size: 32 }
            SText { text: "Obliczam rozmiary pamięci podręcznych i kosza…"; color: Store.colSubtext; font.pixelSize: Store.sp(13) }
        }

        Repeater {
            model: cv.rows
            Rectangle {
                id: row
                required property var modelData
                width: col.width
                height: Math.max(76, txt.implicitHeight + 28)
                radius: Store.r(14)
                color: Store.colCardBg
                border.width: Store.glassBorders ? 1 : 0
                border.color: Store.colCardBorder

                Rectangle {
                    id: ic
                    anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                    width: 44; height: 44; radius: Store.r(12)
                    color: row.modelData.active ? Store.colSecondaryContainer : Store.colLayer3
                    MIcon {
                        anchors.centerIn: parent; text: row.modelData.icon; size: 22
                        fill: row.modelData.active ? 1 : 0
                        color: row.modelData.active ? Store.colOnSecondaryContainer : Store.colSubtext
                    }
                }

                Column {
                    id: txt
                    anchors { left: ic.right; leftMargin: 14; right: side.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    Row {
                        spacing: 6
                        SText { text: row.modelData.title; font.pixelSize: Store.sp(15); font.weight: Font.DemiBold }
                        MIcon { visible: !!row.modelData.root; text: "admin_panel_settings"; size: 16; color: Store.colPrimary; anchors.verticalCenter: parent.verticalCenter }
                    }
                    SText {
                        width: parent.width; text: row.modelData.desc
                        color: Store.colSubtext; font.pixelSize: Store.sp(12)
                        wrapMode: Text.WordWrap; maximumLineCount: cv.orphansExpanded && row.modelData.expandable ? 10 : 2
                        elide: Text.ElideRight
                        MouseArea {
                            anchors.fill: parent
                            enabled: !!row.modelData.expandable
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: cv.orphansExpanded = !cv.orphansExpanded
                        }
                    }
                }

                Row {
                    id: side
                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    spacing: 10
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        SText {
                            anchors.right: parent.right; visible: row.modelData.bytes >= 0
                            text: Store.fmtBytes(row.modelData.bytes)
                            font.pixelSize: Store.sp(16); font.weight: Font.Bold
                            color: row.modelData.active ? Store.colPrimary : Store.colSubtext
                        }
                        SText {
                            anchors.right: parent.right; visible: (row.modelData.meta ?? "") !== ""
                            text: row.modelData.meta; font.pixelSize: Store.sp(11); color: Store.colSubtext
                        }
                    }
                    Btn {
                        visible: !!row.modelData.readOnly
                        kind: "outlined"; icon: "content_copy"; text: "Kopiuj komendę"
                        onClicked: Store.copyText(row.modelData.copyCmd || "sudo journalctl --vacuum-size=200M")
                    }
                    Btn {
                        visible: !!row.modelData.dualPacman
                        kind: "outlined"; icon: "cleaning_services"; text: "Stare (-Sc)"
                        enabledState: row.modelData.active
                        busy: Store.taskFor({ source: "system", id: "pacman-cache-keep" }) !== null
                        onClicked: cv.requestClean("pacman-cache-keep", "Pamięć podręczna pacmana (-Sc)", false)
                    }
                    Btn {
                        visible: !row.modelData.readOnly
                        kind: row.modelData.active ? "filled" : "tonal"
                        enabledState: row.modelData.active
                        icon: "mop"; text: row.modelData.dualPacman ? "Wszystko" : "Wyczyść"
                        busy: Store.taskFor({ source: "system", id: row.modelData.dualPacman ? "pacman-cache" : row.modelData.key }) !== null
                        onClicked: cv.requestClean(row.modelData.dualPacman ? "pacman-cache" : row.modelData.key, row.modelData.title, row.modelData.destructive)
                    }
                }
            }
        }

        SText {
            width: parent.width
            text: "Pozycje z ikoną tarczy wymagają hasła administratora (okno hasła KStore przez sudo -A). W razie problemów sprawdź log zadania w panelu Pobieranie (Ctrl+D)."
            color: Store.colSubtext; font.pixelSize: Store.sp(12); wrapMode: Text.WordWrap
        }
    }
}
