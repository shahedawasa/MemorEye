const ALERT_TYPES = Object.freeze({
  glasses_removed: Object.freeze({
    title: "Glasses removed",
    description: "The patient has removed their MemorEye glasses.",
    severity: "warning",
  }),

  glasses_worn: Object.freeze({
    title: "Glasses worn",
    description: "The patient is wearing their MemorEye glasses again.",
    severity: "info",
  }),

  stranger_detected: Object.freeze({
    title: "Unknown person detected",
    description: "An unfamiliar person was detected near the patient.",
    severity: "warning",
  }),

  emergency_requested: Object.freeze({
    title: "Emergency assistance requested",
    description: "An emergency assistance request was received.",
    severity: "critical",
  }),

  safe_zone_exit: Object.freeze({
    title: "Safe zone alert",
    description: "The patient has left the configured safe zone.",
    severity: "warning",
  }),

  low_battery: Object.freeze({
    title: "Low battery",
    description: "The MemorEye device battery is running low.",
    severity: "warning",
  }),

  device_disconnected: Object.freeze({
    title: "Device disconnected",
    description: "Connection to the MemorEye device has been lost.",
    severity: "warning",
  }),

  device_reconnected: Object.freeze({
    title: "Device reconnected",
    description: "Connection to the MemorEye device has been restored.",
    severity: "info",
  }),
});

module.exports = {ALERT_TYPES};
