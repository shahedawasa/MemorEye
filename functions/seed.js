const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue} = require("firebase-admin/firestore");

process.env.FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080";

initializeApp({projectId: "demo-memoreye"});

const db = getFirestore();

/**
 * Creates an unregistered test device in the Firestore emulator.
 * @return {Promise<void>}
 */
async function seed() {
  const deviceId = process.argv[2] || "DEV007";

  await db.collection("devices").doc(deviceId).create({
    deviceId: deviceId,
    patientId: null,
    isActive: true,
    registrationStatus: "unregistered",
    registeredAt: null,
    registeredByUid: null,
    connectionStatus: "disconnected",
    telemetrySource: "simulation",
    wearStatus: "unknown",
    isCharging: false,
    batteryLevelPercent: null,
    batteryUpdatedAt: null,
    lastSeenAt: null,
    lastRemovedAt: null,
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
  });

  console.log(`${deviceId} created successfully.`);
}

seed().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
