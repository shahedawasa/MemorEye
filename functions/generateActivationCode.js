const {randomBytes, createHash} = require("node:crypto");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue} = require("firebase-admin/firestore");

process.env.FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080";

initializeApp({projectId: "demo-memoreye"});

const db = getFirestore();

/**
 * Generates a one-time activation code for an unregistered device.
 * Stores the hashed code in the local Firestore emulator.
 * @return {Promise<void>}
 */
async function generateActivationCode() {
  const deviceId = process.argv[2] || "DEV007";
  const activationCode = randomBytes(16).toString("hex");

  const activationCodeHash = createHash("sha256")
      .update(activationCode)
      .digest("hex");

  const deviceRef = db.collection("devices").doc(deviceId);
  const credentialRef = db.collection("deviceCredentials").doc(deviceId);

  await db.runTransaction(async (transaction) => {
    const device = await transaction.get(deviceRef);

    if (!device.exists) {
      throw new Error("Device not found.");
    }

    if (device.data().registrationStatus !== "unregistered" ||
        device.data().patientId !== null ||
        device.data().isActive !== true) {
      throw new Error("Device is not available for registration.");
    }

    transaction.create(credentialRef, {
      activationCodeHash,
      usedAt: null,
      createdAt: FieldValue.serverTimestamp(),
    });
  });

  console.log("Device ID:", deviceId);
  console.log("Activation Code:", activationCode);
  console.log("Activation code generated successfully.");
}

generateActivationCode().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
