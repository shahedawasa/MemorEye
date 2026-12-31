const assert = require("node:assert/strict");
const { randomUUID, randomBytes, createHash } = require("node:crypto");
const { createRequire } = require("node:module");
const path = require("node:path");

const r = createRequire(
  path.resolve(__dirname, "../functions/package.json"),
);

const { initializeApp, deleteApp } = r("firebase-admin/app");
const {
  getFirestore,
  Timestamp,
} = r("firebase-admin/firestore");

const { getAuth } = r("firebase-admin/auth");

if (
  process.env.FIRESTORE_EMULATOR_HOST !== "127.0.0.1:8080" ||
  process.env.FIREBASE_AUTH_EMULATOR_HOST !== "127.0.0.1:9099"
) {
  throw new Error("Local Firebase Emulators are required.");
}

const projectId = "demo-memoreye";

const app = initializeApp({ projectId });
const db = getFirestore(app);
const auth = getAuth(app);

const id = randomUUID();
const patientId = `push-patient-${id}`;
const password = "LocalTest123!";

function newFid() {
  return randomBytes(16).toString("base64url");
}

function installationRef(fid) {
  const hash = createHash("sha256")
    .update(fid)
    .digest("hex");

  return db.collection("pushInstallations").doc(hash);
}

async function createAccount(role) {
  const user = await auth.createUser({
    email: `push-${role}-${id}@example.com`,
    password,
    emailVerified: true,
  });

  const response = await fetch(
    "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-api-key",
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        email: user.email,
        password,
        returnSecureToken: true,
      }),
    },
  );

  const result = await response.json();

  assert.equal(response.ok, true);
  assert.ok(result.idToken);

  return {
    uid: user.uid,
    token: result.idToken,
  };
}

async function call(name, data, account) {
  const headers = {
    "Content-Type": "application/json",
  };

  if (account) {
    headers.Authorization = `Bearer ${account.token}`;
  }

  const response = await fetch(
    `http://127.0.0.1:5001/${projectId}/us-central1/${name}`,
    {
      method: "POST",
      headers,
      body: JSON.stringify({ data }),
    },
  );

  return response.json();
}

function assertError(result, code) {
  assert.equal(
    result.error?.status,
    code,
    JSON.stringify(result),
  );
}

function assertSuccess(result) {
  assert.equal(
    result.result?.success,
    true,
    JSON.stringify(result),
  );
}

function payload(account, fid) {
  return {
    expectedUid: account.uid,
    fid,
  };
}

async function main() {
  const caregiver = await createAccount("caregiver");
  const family = await createAccount("family");
  const restricted = await createAccount("restricted");

  const patientRef = db.collection("patients").doc(patientId);

  await patientRef.set({
    isActive: true,
    primaryCaregiverUid: caregiver.uid,
  });

  await db.collection("users").doc(caregiver.uid).set({
    role: "caregiver",
    patientId,
    isActive: true,
    profileCompleted: true,
  });

  await patientRef
    .collection("caregiverAssignments")
    .doc(caregiver.uid)
    .set({
      caregiverId: caregiver.uid,
      role: "primary",
      isActive: true,
    });

  for (const account of [family, restricted]) {
    await db.collection("users").doc(account.uid).set({
      role: "family",
      patientId,
      isActive: true,
    });

    await patientRef
      .collection("familyMembers")
      .doc(account.uid)
      .set({
        userId: account.uid,
        isActive: true,
        permissions: {
          viewAlerts: account.uid === family.uid,
        },
      });
  }

  const caregiverFid = newFid();
  const familyFid = newFid();

  // 01
  assertError(
    await call(
      "registerPushInstallation",
      payload(caregiver, caregiverFid),
    ),
    "UNAUTHENTICATED",
  );

  console.log("PASS 01: Authentication required");

  // 02
  assertError(
    await call(
      "registerPushInstallation",
      payload(family, caregiverFid),
      caregiver,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 02: Session mismatch rejected");

  // 03
  assertError(
    await call(
      "registerPushInstallation",
      payload(caregiver, "invalid-fid"),
      caregiver,
    ),
    "INVALID_ARGUMENT",
  );

  console.log("PASS 03: Invalid FID rejected");

  // 04
  assertSuccess(
    await call(
      "registerPushInstallation",
      payload(caregiver, caregiverFid),
      caregiver,
    ),
  );

  const caregiverInstallation =
    (await installationRef(caregiverFid).get()).data();

  assert.equal(caregiverInstallation.userId, caregiver.uid);
  assert.equal(caregiverInstallation.patientId, patientId);
  assert.equal(caregiverInstallation.isActive, true);
  assert.ok(
    caregiverInstallation.expiresAt.toMillis() > Date.now(),
  );

  console.log("PASS 04: Caregiver installation registered");

  // 05
  assertSuccess(
    await call(
      "registerPushInstallation",
      payload(family, familyFid),
      family,
    ),
  );

  console.log("PASS 05: Authorized family registered");

  // 06
  assertError(
    await call(
      "registerPushInstallation",
      payload(restricted, newFid()),
      restricted,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 06: Restricted family rejected");

  // 07
  assertSuccess(
    await call(
      "registerPushInstallation",
      payload(caregiver, caregiverFid),
      caregiver,
    ),
  );

  console.log("PASS 07: Existing registration refreshed");

  // 08
  assertError(
    await call(
      "registerPushInstallation",
      payload(family, caregiverFid),
      family,
    ),
    "ALREADY_EXISTS",
  );

  console.log("PASS 08: Cross-account registration prevented");

  // 09
  assertError(
    await call(
      "unregisterPushInstallation",
      payload(family, caregiverFid),
      family,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 09: Cross-account removal prevented");

  // 10
  const familyRef = patientRef
    .collection("familyMembers")
    .doc(family.uid);

  await familyRef.update({
    "permissions.viewAlerts": false,
  });

  assertError(
    await call(
      "registerPushInstallation",
      payload(family, newFid()),
      family,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 10: Revoked permission blocks registration");

  // 11
  assertSuccess(
    await call(
      "unregisterPushInstallation",
      payload(family, familyFid),
      family,
    ),
  );

  assert.equal(
    (await installationRef(familyFid).get()).exists,
    false,
  );

  console.log("PASS 11: Unregistration after revocation succeeds");

  // 12
  assertSuccess(
    await call(
      "unregisterPushInstallation",
      payload(caregiver, caregiverFid),
      caregiver,
    ),
  );

  assert.equal(
    (await installationRef(caregiverFid).get()).exists,
    false,
  );

  console.log("PASS 12: Caregiver installation removed");

  // 13
  await familyRef.update({
    "permissions.viewAlerts": true,
  });

  assertSuccess(
    await call(
      "registerPushInstallation",
      payload(family, caregiverFid),
      family,
    ),
  );

  assert.equal(
    (await installationRef(caregiverFid).get()).data().userId,
    family.uid,
  );

  console.log("PASS 13: Account switching succeeds");

  // 14
  await installationRef(caregiverFid).update({
    expiresAt: Timestamp.fromMillis(0),
  });

  assertSuccess(
    await call(
      "registerPushInstallation",
      payload(caregiver, caregiverFid),
      caregiver,
    ),
  );

  assert.equal(
    (await installationRef(caregiverFid).get()).data().userId,
    caregiver.uid,
  );

  console.log("PASS 14: Expired installation can be registered");

  // 15
  await db.collection("users").doc(caregiver.uid).update({
    isActive: false,
  });

  assertError(
    await call(
      "registerPushInstallation",
      payload(caregiver, newFid()),
      caregiver,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 15: Inactive account rejected");

  console.log("\nAll 15 push installation tests passed.");
}

main()
  .catch((error) => {
    console.error(error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await deleteApp(app);
  });