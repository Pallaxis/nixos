pragma ComponentBehavior: Bound

import Quickshell
import QtQuick
import QtQuick.Controls.Basic

Item {
  id: root
  anchors.fill: parent

  required property ShellScreen barScreen
  readonly property date today: DateInput.today
  readonly property var calendarLocale: Qt.locale("en_NZ")
  readonly property int availableWidth: (barScreen?.width ?? 1024) - 24
  readonly property int availableHeight: (barScreen?.height ?? 768) - 64

  readonly property color base: "#1e1e2e"
  readonly property color mantle: "#181825"
  readonly property color surface: "#313244"
  readonly property color textColour: "#cdd6f4"
  readonly property color subtext: "#a6adc8"
  readonly property color muted: "#7f849c"
  readonly property color blue: "#89b4fa"

  function toggleCalendar(showYear: bool): void {
    if (popup.visible && popup.showYear === showYear) {
      popup.visible = false;
      return;
    }

    popup.periodOffset = 0;
    popup.showYear = showYear;
    popup.visible = true;
  }

  Theme {
    id: barTheme
  }

  Text {
    id: dateText
    anchors.centerIn: parent
    color: barTheme.textColour
    font.family: barTheme.fontName
    text: DateInput.date + " "

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: event => root.toggleCalendar(event.button === Qt.RightButton)
    }
  }

  PopupWindow {
    id: popup

    property bool showYear: false
    property int periodOffset: 0
    readonly property date displayedMonth: new Date(root.today.getFullYear(),
      root.today.getMonth() + periodOffset, 1)
    readonly property int padding: 14
    readonly property int gap: showYear ? 6 : 10
    readonly property int yearMonthWidth: 176
    readonly property int yearColumns: Math.max(1, Math.min(4, Math.floor(
      (root.availableWidth - 2 * padding + gap) / (yearMonthWidth + gap)
    )))

    visible: false
    color: "transparent"
    grabFocus: true
    implicitWidth: Math.min(root.availableWidth,
      showYear ? 2 * padding + yearColumns * yearMonthWidth + (yearColumns - 1) * gap : 320)
    implicitHeight: Math.min(root.availableHeight,
      2 * padding + header.height + gap + months.height)

    anchor {
      item: dateText
      rect.x: (dateText.width - popup.width) / 2
      rect.y: dateText.height + 8
      adjustment: PopupAdjustment.SlideX | PopupAdjustment.ResizeY
    }

    onVisibleChanged: {
      if (visible) {
        monthScroll.contentY = 0;
        frame.forceActiveFocus();
      }
    }
    onShowYearChanged: monthScroll.contentY = 0

    function navigate(direction: int): void {
      periodOffset += direction * (showYear ? 12 : 1);
      monthScroll.cancelFlick();
      monthScroll.contentY = 0;
    }

    Rectangle {
      id: frame
      anchors.fill: parent
      color: root.base
      border.color: root.surface
      radius: 12

      Keys.onEscapePressed: popup.visible = false
      Keys.onLeftPressed: popup.navigate(-1)
      Keys.onRightPressed: popup.navigate(1)

      Item {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: popup.padding
        height: 28

        Text {
          id: heading
          anchors.left: parent.left
          anchors.right: navigation.left
          anchors.rightMargin: 8
          anchors.verticalCenter: parent.verticalCenter
          color: root.textColour
          font.family: barTheme.fontName
          font.pixelSize: 20
          font.weight: Font.DemiBold
          elide: Text.ElideRight
          text: popup.showYear ? popup.displayedMonth.getFullYear()
            : root.calendarLocale.monthName(popup.displayedMonth.getMonth(), Locale.LongFormat)
              + " " + popup.displayedMonth.getFullYear()
        }

        Row {
          id: navigation
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: 4

          CalendarNavigationButton {
            text: "‹"
            Accessible.name: popup.showYear ? "Previous year" : "Previous month"
            onClicked: popup.navigate(-1)
          }

          CalendarNavigationButton {
            text: "›"
            Accessible.name: popup.showYear ? "Next year" : "Next month"
            onClicked: popup.navigate(1)
          }
        }
      }

      Flickable {
        id: monthScroll
        anchors.top: header.bottom
        anchors.topMargin: popup.gap
        anchors.bottom: parent.bottom
        anchors.bottomMargin: popup.padding
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: popup.padding
        anchors.rightMargin: popup.padding

        clip: true
        contentWidth: width
        contentHeight: months.height
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        ScrollBar.vertical: ScrollBar {
          policy: ScrollBar.AsNeeded
        }

        Grid {
          id: months
          width: monthScroll.width
          columns: popup.showYear ? popup.yearColumns : 1
          spacing: popup.gap

          Repeater {
            model: popup.showYear ? 12 : 1

            CalendarMonth {
              required property int index
              month: popup.showYear ? index : popup.displayedMonth.getMonth()
              year: popup.displayedMonth.getFullYear()
              compact: popup.showYear
              width: Math.floor((months.width - (months.columns - 1) * months.spacing) / months.columns)
            }
          }
        }
      }
    }
  }

  component CalendarNavigationButton: ToolButton {
    id: button
    width: 28
    height: 28
    padding: 0
    hoverEnabled: true

    contentItem: CalendarLabel {
      text: button.text
      color: button.down || button.activeFocus ? root.blue : root.textColour
      font.pixelSize: 22
    }

    background: Rectangle {
      radius: 6
      color: button.hovered || button.down || button.activeFocus ? root.surface : root.mantle
      border.color: button.activeFocus ? root.blue : root.surface
    }
  }

  component CalendarMonth: Item {
    id: card

    required property int month
    required property int year
    required property bool compact
    readonly property int cellHeight: compact ? 17 : 28
    readonly property int cellFontSize: compact ? 11 : 14
    readonly property int padding: 4
    readonly property bool currentMonth: year === root.today.getFullYear() && month === root.today.getMonth()

    implicitHeight: calendar.height + 2 * padding
    height: implicitHeight

    Column {
      id: calendar
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.margins: card.padding
      spacing: 4

      Text {
        visible: card.compact
        color: root.textColour
        font.family: barTheme.fontName
        font.pixelSize: 13
        font.weight: Font.DemiBold
        text: root.calendarLocale.monthName(card.month, Locale.LongFormat)
      }

      Row {
        width: parent.width
        spacing: card.compact ? 4 : 8

        Column {
          id: weekLabels
          width: card.compact ? 20 : 28

          CalendarLabel {
            width: parent.width
            height: card.cellHeight
            color: root.subtext
            font.pixelSize: card.cellFontSize
            text: "Wk"
          }

          WeekNumberColumn {
            id: weekNumbers
            width: parent.width
            height: 6 * card.cellHeight
            padding: 0
            spacing: 0
            locale: root.calendarLocale
            month: card.month
            year: card.year

            delegate: CalendarLabel {
              required property int weekNumber
              width: weekNumbers.width
              height: card.cellHeight
              color: root.muted
              font.pixelSize: card.cellFontSize
              text: weekNumber
            }
          }
        }

        Rectangle {
          width: 1
          height: 7 * card.cellHeight
          color: root.surface
        }

        Column {
          id: days
          width: parent.width - weekLabels.width - 1 - 2 * parent.spacing
          readonly property real cellWidth: width / 7

          DayOfWeekRow {
            width: days.width
            height: card.cellHeight
            padding: 0
            spacing: 0
            locale: root.calendarLocale

            delegate: CalendarLabel {
              required property string shortName
              width: days.cellWidth
              height: card.cellHeight
              color: root.subtext
              font.pixelSize: card.compact ? 10 : 12
              text: card.compact ? shortName.slice(0, 2) : shortName
            }
          }

          MonthGrid {
            width: days.width
            height: 6 * card.cellHeight
            padding: 0
            spacing: 0
            locale: root.calendarLocale
            month: card.month
            year: card.year

            delegate: Item {
              id: cell
              required property var model
              readonly property bool inMonth: model.month === card.month
              readonly property bool isToday: inMonth && card.currentMonth && model.day === root.today.getDate()

              width: days.cellWidth
              height: card.cellHeight

              Rectangle {
                anchors.centerIn: parent
                width: Math.min(parent.width, parent.height) - 2
                height: width
                radius: card.compact ? 4 : 7
                color: root.blue
                visible: cell.isToday
              }

              CalendarLabel {
                anchors.fill: parent
                color: cell.isToday ? root.base : cell.inMonth ? root.textColour : root.muted
                opacity: cell.inMonth ? 1 : 0.55
                font.pixelSize: card.cellFontSize
                font.bold: cell.isToday
                text: cell.model.day
              }
            }
          }
        }
      }
    }
  }

  component CalendarLabel: Text {
    font.family: barTheme.fontName
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
  }
}
