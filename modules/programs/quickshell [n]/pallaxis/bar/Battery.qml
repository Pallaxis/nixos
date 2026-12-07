pragma Singleton

import Quickshell
import Quickshell.Services.UPower

Singleton {
  readonly property UPowerDevice device: UPower.displayDevice
  readonly property bool hasBattery: device.ready && device.isPresent
  readonly property bool isCharging: device.state === UPowerDeviceState.Charging
  readonly property int percentage: {
    const reported = Math.round(device.percentage * 100);
    const stoppedCharging = device.state === UPowerDeviceState.FullyCharged
      || device.state === UPowerDeviceState.PendingCharge;
    return reported === 99 && !UPower.onBattery && stoppedCharging ? 100 : reported;
  }
}
