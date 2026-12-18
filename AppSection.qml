// Sekcja: nagłówek + siatka kart, zwinięta do kilku rzędów z przyciskiem „Pokaż więcej”
import QtQuick

Column {
    id: sec
    property string title: ""
    property string icon: ""
    property string source: ""
    property var items: []
    property bool loading: false
    property string error: ""
    property string emptyText: ""
    property bool updateMode: false
    property int collapsedRows: 2
    property bool expanded: false
    property alias headerExtra: extra.data

    readonly property real minCard: Store.minCardWidth
    readonly property int cols: Math.max(1, Math.floor((width + Store.gap) / (minCard + Store.gap)))
    readonly property real cardW: (width - Store.gap * (cols - 1)) / cols
    readonly property int shownCount: expanded ? items.length : Math.min(items.length, cols * collapsedRows)

    spacing: 10
    width: parent ? parent.width : 400

    Item {
        width: parent.width
        height: 36
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Rectangle {
                visible: sec.icon !== ""
                width: 32
                height: 32
                radius: Store.r(11)
                color: sec.source ? Store.sourceColor(sec.source) : Store.colSecondaryContainer
                anchors.verticalCenter: parent.verticalCenter
                MIcon {
                    anchors.centerIn: parent
                    text: sec.icon
                    size: 19
                    fill: 1
                    color: sec.source ? Store.sourceOnColor(sec.source) : Store.colOnSecondaryContainer
                }
            }
            SText {
                text: sec.title
                font.pixelSize: 19
                font.weight: Font.DemiBold
                anchors.verticalCenter: parent.verticalCenter
            }
            SText {
                visible: !sec.loading && sec.items.length > 0
                text: sec.items.length
                color: Store.colSubtext
                font.pixelSize: 14
                anchors.verticalCenter: parent.verticalCenter
            }
            Spinner {
                visible: sec.loading
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        Row {
            id: extra
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
        }
    }

    SText {
        visible: !sec.loading && (sec.error !== "" || (sec.items.length === 0 && sec.emptyText !== ""))
        width: parent.width
        text: sec.error !== "" ? "⚠ " + sec.error : sec.emptyText
        color: sec.error !== "" ? Store.colError : Store.colSubtext
        font.pixelSize: 13
        wrapMode: Text.WordWrap
        leftPadding: 4
    }

    Grid {
        columns: sec.cols
        spacing: Store.gap
        Repeater {
            model: sec.shownCount
            AppCard {
                required property int index
                width: sec.cardW
                item: sec.items[index]
                updateMode: sec.updateMode
                appearDelay: index * 30
            }
        }
    }

    Btn {
        visible: sec.items.length > sec.cols * sec.collapsedRows
        kind: "text"
        icon: sec.expanded ? "expand_less" : "expand_more"
        text: sec.expanded ? "Pokaż mniej" : "Pokaż wszystkie (" + sec.items.length + ")"
        onClicked: sec.expanded = !sec.expanded
    }
}
