// Główny przycisk akcji aplikacji – zależy od stanu (zainstalowana, w kolejce, aktualizacja)
import QtQuick

Btn {
    id: ab
    property var item: null
    property bool updateMode: false
    property bool iconOnly: false
    readonly property var task: item ? Store.taskFor(item) : null
    readonly property bool inst: item ? Store.isInstalled(item) : false
    readonly property bool archUpdate: updateMode && item && item.source === "arch"
    readonly property bool local: item?.source === "appimage-local" || item?.source === "deb" || item?.source === "file"
    readonly property bool manual: item?.source === "appimage" && !item?.auto && !inst

    busy: task !== null
    progress: task && task.status === "running" ? (task.progress ?? -1) : -1
    visible: !archUpdate
    kind: task ? "tonal" : local || updateMode ? "filled" : inst ? "tonal" : manual ? "outlined" : "filled"
    icon: task ? (task.status === "queued" ? "schedule" : "downloading")
        : local ? (item.source === "appimage-local" ? "add_to_home_screen" : "install_desktop")
        : updateMode ? "upgrade" : inst ? "open_in_new" : manual ? "language" : "download"
    text: iconOnly && !task ? ""
        : task ? (task.status === "queued" ? "W kolejce"
            : task.action === "remove" ? "Usuwam…"
            : (task.action === "update" || task.action === "updateall") ? "Aktualizuję…"
            : (task.progress ?? -1) >= 0 ? Math.round(task.progress * 100) + "%" : "Instaluję…")
        : item?.source === "appimage-local" ? "Dodaj do menu"
        : item?.source === "deb" ? "Zainstaluj .deb"
        : item?.source === "file" ? (item.kind === "exe" || item.kind === "winzip" ? "Zainstaluj (Wine)" : "Zainstaluj")
        : updateMode ? "Aktualizuj" : inst ? "Otwórz" : manual ? "Strona" : "Zainstaluj"
    onClicked: {
        if (task) {
            Store.downloadsOpen = true;
            return;
        }
        if (local)
            Store.enqueue("install", item);
        else if (updateMode)
            Store.enqueue("update", item);
        else if (inst)
            Store.launch(item);
        else if (manual)
            Store.openDetails(item);
        else
            Store.enqueue("install", item);
    }
}
