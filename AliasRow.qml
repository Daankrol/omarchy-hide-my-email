import QtQuick
import qs.Commons
import qs.Commons as Commons

// One Hide My Email address: its label above, the address below, and a copy
// mark on the right. A click copies it.
Rectangle {
  id: row

  property var alias: null
  property bool highlighted: false
  property bool emphasized: false
  property string badge: ""
  signal triggered()

  readonly property string labelText: alias ? alias.label : ""
  readonly property string emailText: alias ? alias.email : ""

  height: visible ? textColumn.implicitHeight + Style.space(12) : 0
  radius: Style.cornerRadius
  color: highlighted ? Style.selectionFill
    : (mouse.containsMouse ? Style.hoverFill
    : (emphasized ? Commons.Util.alpha(Commons.Color.accent, 0.12) : "transparent"))

  Column {
    id: textColumn
    anchors.left: parent.left
    anchors.right: copyMark.left
    anchors.leftMargin: Style.spacing.controlPaddingX
    anchors.rightMargin: Style.space(8)
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(2)

    Row {
      width: parent.width
      spacing: Style.space(8)

      Text {
        id: badgeText
        visible: row.badge !== ""
        textFormat: Text.PlainText
        text: row.badge
        color: Commons.Color.accent
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.bold: true
      }
      Text {
        width: parent.width - (badgeText.visible ? badgeText.width + parent.spacing : 0)
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: row.labelText
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }
    }
    Text {
      width: parent.width
      elide: Text.ElideMiddle
      textFormat: Text.PlainText
      text: row.emailText
      color: Qt.darker(Commons.Color.popups.text, 1.4)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }
  }

  Text {
    id: copyMark
    anchors.right: parent.right
    anchors.rightMargin: Style.spacing.controlPaddingX
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    text: "\u{F018F}"
    opacity: row.highlighted || mouse.containsMouse ? 1 : 0.35
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: row.triggered()
  }
}
