pragma Singleton

import Quickshell
import QtQuick

Singleton {
  readonly property date today: clock.date
  readonly property string date: Qt.formatDateTime(today, "dd-MM")

  SystemClock {
    id: clock
    precision: SystemClock.Minutes
  }
}
