const { randomUUID } = require("node:crypto");
const { createRequire } = require("node:module");
const path = require("node:path");

const r = createRequire(
  path.resolve(__dirname, "../functions/package.json"),
);

const { initializeApp, deleteApp } = r("firebase-admin/app");
const { getFirestore } = r("firebase-admin/firestore");
const { getAuth } = r("firebase-admin/auth");

const {
  processGlassesEvent,
} = require("../functions/alertService.js");

for (const host of [
  process.env.FIRESTORE_EMULATOR_HOST,
  process.env.FIREBASE_AUTH_EMULATOR_HOST,
]) {
  if (!host || !/^(127\.0\.0\.1|localhost):\d+$/.test(host)) {
    throw new Error("Local emulators are required.");
  }
}

const app = initializeApp({
  projectId: "demo-memoreye",
});

const db = getFirestore(app);
const auth = getAuth(app);

const id = randomUUID();
const password = "LocalTest123!";

const patientId = `alerts-patient-${id}`;
const deviceId = `alerts-device-${id}`;

async function main() {
  const caregiver = await auth.createUser({
    email: `alerts-caregiver-${id}@example.com`,
    password,
    emailVerified: true,
  });

  const family = await auth.createUser({
    email: `alerts-family-${id}@example.com`,
    password,
    emailVerified: true,
  });

  const restricted = await auth.createUser({
    email: `alerts-restricted-${id}@example.com`,
    password,
    emailVerified: true,
  });

  const patientRef = db.collection("patients").doc(patientId);

  await patientRef.set({
    fullName: "Alert Test Patient",
    primaryCaregiverUid: caregiver.uid,
    isActive: true,
  });

  await db.collection("users").doc(caregiver.uid).set({
    fullName: "Alert Test Caregiver",
    email: caregiver.email,
    role: "caregiver",
    patientId,
    profileCompleted: true,
    isActive: true,
  });

  await patientRef
    .collection("caregiverAssignments")
    .doc(caregiver.uid)
    .set({
      caregiverId: caregiver.uid,
      relationshipToPatient: "Daughter",
      role: "primary",
      isActive: true,
    });

  for (const account of [family, restricted]) {
    const authorized = account.uid === family.uid;

    await db.collection("users").doc(account.uid).set({
      fullName: authorized
        ? "Authorized Family"
        : "Restricted Family",
      email: account.email,
      patientId,
      role: "family",
      isActive: true,
    });

    await patientRef
      .collection("familyMembers")
      .doc(account.uid)
      .set({
        userId: account.uid,
        isActive: true,
        relationshipToPatient: "Son",
        permissions: {
          viewAlerts: authorized,
          viewPatientProfile: false,
          viewPatientInfo: false,
          viewPeople: false,
          viewLocation: false,
          voiceNotes: false,
          sendEmergency: false,
        },
      });
  }

  await db.collection("devices").doc(deviceId).set({
    patientId,
    registeredByUid: caregiver.uid,
    registrationStatus: "registered",
    isActive: true,
  });

  await processGlassesEvent(db, {
    deviceId,
    eventId: "initial-worn",
    type: "glasses_worn",
    sequence: 1,
  });

  await processGlassesEvent(db, {
    deviceId,
    eventId: "removed",
    type: "glasses_removed",
    sequence: 2,
  });

  await processGlassesEvent(db, {
    deviceId,
    eventId: "worn-again",
    type: "glasses_worn",
    sequence: 3,
  });

  console.log("\nLOCAL EMULATOR UI TEST ACCOUNTS");
  console.log("Caregiver:", caregiver.email);
  console.log("Authorized family:", family.email);
  console.log("Restricted family:", restricted.email);
  console.log("Password:", password);
  console.log("Device ID:", deviceId);
  console.log("\nTwo simulated device alerts created.");
}

main()
  .catch((error) => {
    console.error(error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await deleteApp(app);
  });