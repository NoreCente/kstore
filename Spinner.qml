// Mały wskaźnik ładowania
import QtQuick

MIcon {
    text: "progress_activity"
    size: 20
    color: Store.colPrimary
    RotationAnimation on rotation {
        running: parent.visible
        from: 0; to: 360
        duration: 900
        loops: Animation.Infinite
    }
}
