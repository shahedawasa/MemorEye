const assert = require("node:assert/strict");
const { randomUUID } = require("node:crypto");
const { createRequire } = require("node:module");
const path = require("node:path");

const requireFromFunctions = createRequire(
  path.resolve(__dirname, "../functions/package.json"),
);

const {
  initializeApp,
  deleteApp,
} = requireFromFunctions("firebase-admin/app");

const {
  getFirestore,
} = requireFromFunctions("firebase-admin/firestore");

const {
  processGlassesEvent,
} = require("../functions/alertService.js");

const emulatorHost = process.env.FIRESTORE_EMULATOR_HOST;

if (
  !emulatorHost ||
  !/^(127\.0\.0\.1|localhost):\d+$/.test(emulatorHost)
) {
  throw new Error("This test requires the local Firestore Emulator.");
}

const app = initializeApp({
  projectId: "demo-memoreye-security-tests",
});

const db = getFirestore(app);

const testId = randomUUID();

const patientId = `alert-patient-${testId}`;
const caregiverUid = `caregiver-${testId}`;
const familyUid = `family-${testId}`;
const restrictedUid = `restricted-${testId}`;
const inactiveUid = `inactive-${testId}`;
const removedUid = `removed-${testId}`;
const deviceId = `device-${testId}`;

const patientRef = db.collection("patients").doc(patientId);
const deviceRef = db.collection("devices").doc(deviceId);

function familyRef(uid) {
  return patientRef.collection("familyMembers").doc(uid);
}

function event(type, sequence, eventId = `event-${sequence}`) {
  return {
    deviceId,
    eventId,
    type,
    sequence,
  };
}

async function getAlerts() {
  return patientRef.collection("alerts").get();
}

async function getNotifications() {
  return db.collection("notifications")
    .where("patientId", "==", patientId)
    .get();
}

async function seed() {
  await patientRef.set({
    fullName: "Test Patient",
    primaryCaregiverUid: caregiverUid,
    isActive: true,
  });

  await db.collection("users").doc(caregiverUid).set({
    fullName: "Test Caregiver",
    role: "caregiver",
    patientId,
    profileCompleted: true,
    isActive: true,
  });

  await patientRef
    .collection("caregiverAssignments")
    .doc(caregiverUid)
    .set({
      caregiverId: caregiverUid,
      role: "primary",
      isActive: true,
    });

  for (const uid of [
    familyUid,
    restrictedUid,
    inactiveUid,
    removedUid,
  ]) {
    await db.collection("users").doc(uid).set({
      role: "family",
      patientId,
      isActive: uid !== inactiveUid,
    });

    await familyRef(uid).set({
      userId: uid,
      isActive: uid !== removedUid,
      permissions: {
        viewAlerts: uid !== restrictedUid,
      },
    });
  }

  await deviceRef.set({
    patientId,
    registeredByUid: caregiverUid,
    registrationStatus: "registered",
    isActive: true,
  });
}

async function main() {
  await seed();

  // 01: Invalid event rejected.
  await assert.rejects(
    processGlassesEvent(db, event("invalid-event", 1)),
    { code: "invalid-argument" },
  );

  console.log("PASS 01: Invalid event rejected");

  // 02: Unknown device rejected.
  await assert.rejects(
    processGlassesEvent(db, {
      ...event("glasses_removed", 1),
      deviceId: "unknown-device",
    }),
    { code: "not-found" },
  );

  console.log("PASS 02: Unknown device rejected");

  // 03: Initial worn status does not trigger an alert.
  const initial = await processGlassesEvent(
    db,
    event("glasses_worn", 1),
  );

  assert.equal(initial.alertId, null);
  assert.equal((await getAlerts()).size, 0);

  console.log("PASS 03: Initial worn status recorded silently");

  // 04: Glasses removal creates an alert.
  const removal = await processGlassesEvent(
    db,
    event("glasses_removed", 2),
  );

  assert.ok(removal.alertId);
  assert.equal(removal.notificationCount, 2);
  assert.equal((await getAlerts()).size, 1);

  console.log("PASS 04: Glasses removal alert created");

  // 05: Only authorized users receive notifications.
  const notifications = await getNotifications();

  const recipients = notifications.docs
    .map((item) => item.data().recipientUserId)
    .sort();

  assert.deepEqual(
    recipients,
    [caregiverUid, familyUid].sort(),
  );

  for (const notification of notifications.docs) {
    const data = notification.data();

    assert.equal(data.type, "glasses_removed");
    assert.equal(data.alertId, removal.alertId);
    assert.equal(data.patientId, patientId);
    assert.equal(data.deviceId, deviceId);
    assert.equal(data.isRead, false);
    assert.equal(data.readAt, null);
    assert.equal(data.severity, "warning");
    assert.ok(data.createdAt);
  }

  console.log("PASS 05: Authorized recipients only");

  // 06: Device wear status is persisted.
  let device = (await deviceRef.get()).data();

  assert.equal(device.wearStatus, "removed");
  assert.equal(device.lastWearEventSequence, 2);

  console.log("PASS 06: Device wear status persisted");

  // 07: Retrying the same event does not create duplicates.
  const duplicate = await processGlassesEvent(
    db,
    event("glasses_removed", 2),
  );

  assert.equal(duplicate.duplicate, true);
  assert.equal(duplicate.alertId, removal.alertId);
  assert.equal((await getAlerts()).size, 1);
  assert.equal((await getNotifications()).size, 2);

  console.log("PASS 07: Duplicate event prevented");

  // 08: Reusing an event ID with different data is rejected.
  await assert.rejects(
    processGlassesEvent(
      db,
      event("glasses_worn", 3, "event-2"),
    ),
    { code: "already-exists" },
  );

  console.log("PASS 08: Event ID conflict rejected");

  // 09: Same sensor state produces no additional alert.
  const unchanged = await processGlassesEvent(
    db,
    event("glasses_removed", 3),
  );

  assert.equal(unchanged.alertId, null);
  assert.equal(unchanged.notificationCount, 0);
  assert.equal((await getAlerts()).size, 1);

  console.log("PASS 09: Repeated sensor state ignored");

  // 10: Wearing the glasses again creates a new alert.
  const worn = await processGlassesEvent(
    db,
    event("glasses_worn", 4),
  );

  assert.ok(worn.alertId);
  assert.equal(worn.notificationCount, 2);
  assert.equal((await getAlerts()).size, 2);

  device = (await deviceRef.get()).data();

  assert.equal(device.wearStatus, "worn");

  console.log("PASS 10: Glasses worn alert created");

  // 11: Outdated events cannot change the current state.
  await assert.rejects(
    processGlassesEvent(
      db,
      event("glasses_removed", 2, "old-event"),
    ),
    { code: "failed-precondition" },
  );

  assert.equal(
    (await deviceRef.get()).data().wearStatus,
    "worn",
  );

  console.log("PASS 11: Outdated event rejected");

  // 12: Revoked permission prevents new notifications.
  await familyRef(familyUid).update({
    "permissions.viewAlerts": false,
  });

  const nextRemoval = await processGlassesEvent(
    db,
    event("glasses_removed", 5),
  );

  assert.equal(nextRemoval.notificationCount, 1);

  const latestNotifications = (await getNotifications()).docs
    .filter(
      (item) => item.data().alertId === nextRemoval.alertId,
    );

  assert.equal(latestNotifications.length, 1);
  assert.equal(
    latestNotifications[0].data().recipientUserId,
    caregiverUid,
  );

  console.log("PASS 12: Revoked permission respected");

  // 13: Inactive device cannot create events.
  await deviceRef.update({
    isActive: false,
  });

  await assert.rejects(
    processGlassesEvent(db, event("glasses_worn", 6)),
    { code: "failed-precondition" },
  );

  await deviceRef.update({
    isActive: true,
  });

  console.log("PASS 13: Inactive device rejected");

  // 14: Incorrect patient-device association rejected.
  await deviceRef.update({
    registeredByUid: "incorrect-caregiver",
  });

  await assert.rejects(
    processGlassesEvent(db, event("glasses_worn", 6)),
    { code: "failed-precondition" },
  );

  await deviceRef.update({
    registeredByUid: caregiverUid,
  });

  console.log("PASS 14: Invalid device association rejected");

  // 15: Inactive patient cannot receive new alerts.
  await patientRef.update({
    isActive: false,
  });

  await assert.rejects(
    processGlassesEvent(db, event("glasses_worn", 6)),
    { code: "failed-precondition" },
  );

  assert.equal((await getAlerts()).size, 3);
  assert.equal((await getNotifications()).size, 5);

  console.log("PASS 15: Inactive patient rejected");

  console.log("\nAll 15 alert integration tests passed.");
}

main()
  .catch((error) => {
    console.error(error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await deleteApp(app);
  });