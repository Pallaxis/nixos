import QtQuick

Text {
  Theme {
    id: globalTheme
  }
  color: globalTheme.textColour
  font.family: globalTheme.fontName
  text: Number.isFinite(Network.rxMbps)
    ? " " + Network.rxMbps.toFixed(2) + "Mbps  " + Network.txMbps.toFixed(2) + "Mbps"
    : " —  —"
}
