pragma Singleton

import Quickshell
import Quickshell.Services.UPower

Singleton {
  readonly property UPowerDevice device: UPower.displayDevice
  readonly property bool hasBattery: device.ready && device.isPresent
  readonly property bool onExternalPower: !UPower.onBattery
  readonly property int percentage: {
    const reported = Math.round(device.percentage * 100);
    const stoppedCharging = device.state === UPowerDeviceState.FullyCharged
      || device.state === UPowerDeviceState.PendingCharge;
    return reported >= 98 && onExternalPower && stoppedCharging ? 100 : reported;
  }
}
