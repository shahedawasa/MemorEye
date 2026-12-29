const assert = require("node:assert/strict");
const { createRequire } = require("node:module");
const { randomUUID } = require("node:crypto");
const path = require("node:path");

process.env.GCLOUD_PROJECT = "demo-memoreye";
process.env.FIREBASE_AUTH_EMULATOR_HOST = "127.0.0.1:9099";
process.env.FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080";
process.env.FIREBASE_STORAGE_EMULATOR_HOST = "127.0.0.1:9199";

const requireFromFunctions = createRequire(
  path.resolve(__dirname, "../functions/package.json"),
);

const {
  initializeApp,
  deleteApp,
} = requireFromFunctions("firebase-admin/app");

const { getFirestore } = requireFromFunctions(
  "firebase-admin/firestore",
);

const { getStorage } = requireFromFunctions(
  "firebase-admin/storage",
);

const sharp = requireFromFunctions("sharp");

const app = initializeApp({
  projectId: "demo-memoreye",
  storageBucket: "demo-memoreye.appspot.com",
});

const db = getFirestore(app);
const bucket = getStorage(app).bucket();

async function createAccount() {
  const email = `profile-${randomUUID()}@example.com`;

  const response = await fetch(
    "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-api-key",
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        email,
        password: "LocalTest123!",
        returnSecureToken: true,
      }),
    },
  );

  const body = await response.json();

  assert.equal(response.ok, true, JSON.stringify(body));

  return {
    uid: body.localId,
    token: body.idToken,
    email,
  };
}

async function callFunction(name, data = {}, token) {
  const headers = {
    "Content-Type": "application/json",
  };

  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }

  const response = await fetch(
    `http://127.0.0.1:5001/demo-memoreye/us-central1/${name}`,
    {
      method: "POST",
      headers,
      body: JSON.stringify({ data }),
    },
  );

  return {
    ok: response.ok,
    body: await response.json(),
  };
}

function assertSuccess(response) {
  assert.equal(
    response.ok,
    true,
    JSON.stringify(response.body),
  );

  assert.equal(response.body.result.success, true);

  return response.body.result;
}

function assertError(response, expectedStatus) {
  assert.equal(response.ok, false);

  assert.equal(
    response.body.error?.status,
    expectedStatus,
    JSON.stringify(response.body),
  );
}

async function main() {
  const caregiver = await createAccount();
  const family = await createAccount();

  const patientId = `profile-test-${randomUUID()}`;
  const patientRef = db.collection("patients").doc(patientId);

  const caregiverRef = db.collection("users").doc(caregiver.uid);
  const familyRef = db.collection("users").doc(family.uid);

  const membershipRef = patientRef
    .collection("familyMembers")
    .doc(family.uid);

  await patientRef.set({
    fullName: "Test Patient",
    primaryCaregiverUid: caregiver.uid,
    isActive: true,
  });

  await caregiverRef.set({
    fullName: "Test Caregiver",
    email: caregiver.email,
    phoneE164: "+962790000101",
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
      role: "primary",
      relationshipToPatient: "Daughter",
      isActive: true,
    });

  await familyRef.set({
    fullName: "Test Family Member",
    email: family.email,
    phoneE164: "+962790000102",
    role: "family",
    patientId,
    isActive: true,
  });

  await membershipRef.set({
    userId: family.uid,
    fullName: "Test Family Member",
    relationshipToPatient: "Son",
    permissions: {},
    isActive: true,
  });

  // 1. Unauthenticated profile access.
  assertError(
    await callFunction("getMyCaregiverProfile"),
    "UNAUTHENTICATED",
  );

  console.log("PASS 01: Authentication required");

  // 2. Primary caregiver profile.
  const primaryProfile = assertSuccess(
    await callFunction(
      "getMyCaregiverProfile",
      {},
      caregiver.token,
    ),
  );

  assert.equal(primaryProfile.uid, caregiver.uid);
  assert.equal(primaryProfile.fullName, "Test Caregiver");
  assert.equal(primaryProfile.relationshipToPatient, "Daughter");
  assert.equal(primaryProfile.role, "primary");
  assert.equal(primaryProfile.profilePhotoPath, null);

  console.log("PASS 02: Primary caregiver profile");

  // 3. Family member profile.
  const familyProfile = assertSuccess(
    await callFunction(
      "getMyCaregiverProfile",
      {},
      family.token,
    ),
  );

  assert.equal(familyProfile.uid, family.uid);
  assert.equal(familyProfile.role, "family");
  assert.equal(familyProfile.relationshipToPatient, "Son");

  console.log("PASS 03: Family member profile");

  // 4. Supplied UID cannot select another account.
  const ownProfile = assertSuccess(
    await callFunction(
      "getMyCaregiverProfile",
      { uid: caregiver.uid },
      family.token,
    ),
  );

  assert.equal(ownProfile.uid, family.uid);

  console.log("PASS 04: Cross-account profile access prevented");

  // 5. Update personal information.
  assertSuccess(
    await callFunction(
      "updateMyCaregiverProfile",
      {
        fullName: "Updated Caregiver",
        dateOfBirth: "1998-06-15",
        gender: "female",
        address: "Test Address",
      },
      caregiver.token,
    ),
  );

  const saved = (await caregiverRef.get()).data();

  assert.equal(saved.fullName, "Updated Caregiver");
  assert.equal(saved.dateOfBirth, "1998-06-15");
  assert.equal(saved.gender, "female");
  assert.equal(saved.address, "Test Address");

  console.log("PASS 05: Personal information persisted");

  // 6. Family name synchronization.
  assertSuccess(
    await callFunction(
      "updateMyCaregiverProfile",
      { fullName: "Updated Family Member" },
      family.token,
    ),
  );

  assert.equal(
    (await familyRef.get()).data().fullName,
    "Updated Family Member",
  );

  assert.equal(
    (await membershipRef.get()).data().fullName,
    "Updated Family Member",
  );

  console.log("PASS 06: Family name synchronized");

  // 7. Protected fields.
  for (const fields of [
    { role: "caregiver" },
    { isActive: true },
    { patientId: "another-patient" },
    { phoneE164: "+962790000999" },
    { email: "other@example.com" },
    { permissions: { manageFamily: true } },
    { profilePhotoPath: "invalid.jpg" },
    { uid: caregiver.uid },
  ]) {
    assertError(
      await callFunction(
        "updateMyCaregiverProfile",
        fields,
        family.token,
      ),
      "INVALID_ARGUMENT",
    );
  }

  console.log("PASS 07: Protected fields cannot be modified");

  // 8. Invalid personal information.
  for (const fields of [
    { fullName: "" },
    { dateOfBirth: "2025-02-30" },
    { dateOfBirth: "2099-01-01" },
    { gender: "invalid" },
    { address: "x".repeat(501) },
  ]) {
    assertError(
      await callFunction(
        "updateMyCaregiverProfile",
        fields,
        caregiver.token,
      ),
      "INVALID_ARGUMENT",
    );
  }

  console.log("PASS 08: Invalid data rejected");

  const image = await sharp({
    create: {
      width: 100,
      height: 100,
      channels: 3,
      background: "#6546A6",
    },
  })
    .png()
    .toBuffer();

  const photoBase64 = image.toString("base64");

  // 9. No photo by default.
  const noPhoto = assertSuccess(
    await callFunction(
      "getMyCaregiverPhoto",
      {},
      caregiver.token,
    ),
  );

  assert.equal(noPhoto.photoBase64, null);

  console.log("PASS 09: Optional photo supported");

  // 10. Unauthenticated photo upload.
  assertError(
    await callFunction("replaceMyCaregiverPhoto", {
      photoBase64,
      expectedPhotoPath: null,
    }),
    "UNAUTHENTICATED",
  );

  console.log("PASS 10: Unauthorized upload rejected");

  // 11. Invalid image upload.
  assertError(
    await callFunction(
      "replaceMyCaregiverPhoto",
      {
        photoBase64: Buffer.from("invalid image").toString("base64"),
        expectedPhotoPath: null,
      },
      caregiver.token,
    ),
    "INVALID_ARGUMENT",
  );

  console.log("PASS 11: Invalid image rejected");

  // 12. Upload valid profile photo.
  const uploaded = assertSuccess(
    await callFunction(
      "replaceMyCaregiverPhoto",
      {
        photoBase64,
        expectedPhotoPath: null,
      },
      caregiver.token,
    ),
  );

  const firstPath = uploaded.profilePhotoPath;

  assert.ok(
    firstPath.startsWith(`users/${caregiver.uid}/profile/`),
  );

  assert.equal(
    (await caregiverRef.get()).data().profilePhotoPath,
    firstPath,
  );

  const [exists] = await bucket.file(firstPath).exists();
  assert.equal(exists, true);

  console.log("PASS 12: Private profile photo uploaded");

  // 13. Retrieve authorized photo.
  const retrieved = assertSuccess(
    await callFunction(
      "getMyCaregiverPhoto",
      {},
      caregiver.token,
    ),
  );

  assert.equal(retrieved.profilePhotoPath, firstPath);

  const metadata = await sharp(
    Buffer.from(retrieved.photoBase64, "base64"),
  ).metadata();

  assert.equal(metadata.format, "jpeg");

  console.log("PASS 13: Stored JPEG retrieved");

  // 14. Family cannot retrieve caregiver photo.
  const familyPhoto = assertSuccess(
    await callFunction(
      "getMyCaregiverPhoto",
      {
        uid: caregiver.uid,
        profilePhotoPath: firstPath,
      },
      family.token,
    ),
  );

  assert.equal(familyPhoto.photoBase64, null);

  console.log("PASS 14: Cross-account photo access prevented");

  // 15. Stale photo update rejected.
  assertError(
    await callFunction(
      "replaceMyCaregiverPhoto",
      {
        photoBase64,
        expectedPhotoPath: null,
      },
      caregiver.token,
    ),
    "ABORTED",
  );

  console.log("PASS 15: Stale photo update rejected");

  // 16. Replace existing photo.
  const replaced = assertSuccess(
    await callFunction(
      "replaceMyCaregiverPhoto",
      {
        photoBase64,
        expectedPhotoPath: firstPath,
      },
      caregiver.token,
    ),
  );

  assert.notEqual(replaced.profilePhotoPath, firstPath);
  assert.equal(replaced.cleanupComplete, true);

  const [oldExists] = await bucket.file(firstPath).exists();
  assert.equal(oldExists, false);

  console.log("PASS 16: Photo replaced and old file removed");

  // 17. Remove profile photo.
  const removed = assertSuccess(
    await callFunction(
      "removeMyCaregiverPhoto",
      {
        expectedPhotoPath: replaced.profilePhotoPath,
      },
      caregiver.token,
    ),
  );

  assert.equal(removed.cleanupComplete, true);

  assert.equal(
    (await caregiverRef.get()).data().profilePhotoPath,
    null,
  );

  const [removedExists] = await bucket
    .file(replaced.profilePhotoPath)
    .exists();

  assert.equal(removedExists, false);

  console.log("PASS 17: Photo removed from profile and storage");

  // 18. Inactive membership blocks access.
  await membershipRef.update({ isActive: false });

  assertError(
    await callFunction(
      "getMyCaregiverProfile",
      {},
      family.token,
    ),
    "PERMISSION_DENIED",
  );

  assertError(
    await callFunction(
      "updateMyCaregiverProfile",
      { fullName: "Unauthorized Name" },
      family.token,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 18: Inactive membership blocked");

  // 19. Inactive account blocks photo access.
  await caregiverRef.update({ isActive: false });

  assertError(
    await callFunction(
      "getMyCaregiverPhoto",
      {},
      caregiver.token,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 19: Inactive account blocked");

  console.log("\nAll 19 caregiver profile test scenarios passed.");
  if (process.env.MEMOREYE_PROFILE_UI_TEST === "true") {
  await caregiverRef.update({ isActive: true });
  await membershipRef.update({ isActive: true });

  const { getAuth } = requireFromFunctions("firebase-admin/auth");

  await getAuth(app).updateUser(caregiver.uid, {
    emailVerified: true,
  });

  await getAuth(app).updateUser(family.uid, {
    emailVerified: true,
  });

  console.log("\nLOCAL EMULATOR UI TEST ACCOUNTS");
  console.log("Caregiver:", caregiver.email);
  console.log("Family member:", family.email);
  console.log("Password: LocalTest123!");
}
}

main()
  .catch((error) => {
    console.error(error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await deleteApp(app);
  });