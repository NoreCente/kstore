// Suwak w stylu Material 3
import QtQuick
import QtQuick.Controls

Slider {
    id: sl
    implicitWidth: 220
    implicitHeight: 32
    background: Item {
        x: sl.leftPadding
        y: sl.topPadding + sl.availableHeight / 2 - 8
        width: sl.availableWidth
        height: 16
        Rectangle {
            width: Math.max(8, sl.visualPosition * parent.width - 6)
            height: parent.height
            radius: 8
            color: Store.colPrimary
        }
        Rectangle {
            x: sl.visualPosition * parent.width + 6
            width: Math.max(0, parent.width - x)
            height: parent.height
            radius: 8
            color: Store.colSecondaryContainer
        }
    }
    handle: Rectangle {
        x: sl.leftPadding + sl.visualPosition * sl.availableWidth - width / 2
        y: sl.topPadding + sl.availableHeight / 2 - height / 2
        width: 4
        height: 32
        radius: 2
        color: Store.colPrimary
    }
}
