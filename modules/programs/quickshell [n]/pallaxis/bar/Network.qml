pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root
  property real rxMbps: NaN
  property real txMbps: NaN
  property real lastSampleTime: NaN
  property var lastCounters: ({})

  function updateRates(sample: string): void {
    const lines = sample.trim().split("\n");
    const sampleTime = lines[0] ? Number(lines[0]) : NaN;
    const elapsed = sampleTime - root.lastSampleTime;
    const counters = {};
    let rxBytes = 0;
    let txBytes = 0;
    let hasRate = false;

    for (const line of lines.slice(1)) {
      const [index, rx, tx] = line.split(" ").map(Number);
      if (!Number.isInteger(index) || !Number.isSafeInteger(rx) || !Number.isSafeInteger(tx))
        continue;

      counters[index] = { rx, tx };
      const previous = root.lastCounters[index];
      if (!previous || rx < previous.rx || tx < previous.tx)
        continue;

      rxBytes += rx - previous.rx;
      txBytes += tx - previous.tx;
      hasRate = true;
    }

    const scale = hasRate && elapsed > 0 ? 8 / (elapsed * 1000000) : NaN;
    root.rxMbps = rxBytes * scale;
    root.txMbps = txBytes * scale;
    root.lastCounters = counters;
    root.lastSampleTime = sampleTime;
  }

  Process {
    id: sampler
    // Count bytes at the physical link so bridges and VPNs do not double-count them.
    command: ["sh", "-c", `
      read -r uptime idle </proc/uptime || exit 1
      printf '%s\\n' "$uptime"
      for link in /sys/class/net/*; do
        [ -e "$link/device" ] || continue
        read -r carrier 2>/dev/null <"$link/carrier" && [ "$carrier" = 1 ] || continue
        read -r index 2>/dev/null <"$link/ifindex" || continue
        read -r rx 2>/dev/null <"$link/statistics/rx_bytes" || continue
        read -r tx 2>/dev/null <"$link/statistics/tx_bytes" || continue
        printf '%s %s %s\\n' "$index" "$rx" "$tx"
      done
    `]

    stdout: StdioCollector {
      onStreamFinished: root.updateRates(text)
    }
  }

  Timer {
    interval: 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: sampler.running = true
  }
}
