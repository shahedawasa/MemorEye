const assert = require("node:assert/strict");
const { createRequire } = require("node:module");
const path = require("node:path");
const { randomUUID } = require("node:crypto");

process.env.GCLOUD_PROJECT = "demo-memoreye";
process.env.FIREBASE_AUTH_EMULATOR_HOST = "127.0.0.1:9099";
process.env.FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080";
process.env.FIREBASE_STORAGE_EMULATOR_HOST = "127.0.0.1:9199";

const requireFromFunctions = createRequire(
  path.resolve(__dirname, "../functions/package.json"),
);

const { initializeApp, deleteApp } = requireFromFunctions("firebase-admin/app");

const { getFirestore } = requireFromFunctions("firebase-admin/firestore");

const { getStorage } = requireFromFunctions("firebase-admin/storage");

const sharp = requireFromFunctions("sharp");

const app = initializeApp({
  projectId: "demo-memoreye",
  storageBucket: "demo-memoreye.appspot.com",
});

const db = getFirestore(app);
const bucket = getStorage(app).bucket();

async function callFunction(
  data,
  token,
  functionName = "completePatientProfile",
) {
  const headers = {
    "Content-Type": "application/json",
  };

  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }

  const response = await fetch(
    `http://127.0.0.1:5001/demo-memoreye/us-central1/${functionName}`,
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

async function main() {
  const authResponse = await fetch(
    "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-api-key",
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        email: `test-${randomUUID()}@example.com`,
        password: "LocalTest123!",
        returnSecureToken: true,
      }),
    },
  );

  assert.equal(authResponse.ok, true);

  const auth = await authResponse.json();
  const uid = auth.localId;
  const token = auth.idToken;

  const patientId = `test-${randomUUID()}`;

  const userRef = db.collection("users").doc(uid);
  const patientRef = db.collection("patients").doc(patientId);

  await userRef.set({
    role: "caregiver",
    patientId,
    isActive: true,
    profileCompleted: false,
  });

  await patientRef.set({
    fullName: "",
    primaryCaregiverUid: uid,
    isActive: true,
  });

  await patientRef.collection("caregiverAssignments").doc(uid).set({
    caregiverId: uid,
    role: "primary",
    isActive: true,
  });

  const locationRef = patientRef.collection("sharedData").doc("location");

  await locationRef.set({
    latitude: 10,
    longitude: 20,
    locationSource: "simulation",
  });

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

  const payload = {
    fullName: "Test Patient",
    dateOfBirth: "1958-06-20",
    gender: "male",
    nationality: "Jordanian",
    maritalStatus: "married",
    address: "Test Address",
    alzheimerStage: "mild",
    preferredLanguage: "en",
    relationshipToPatient: "Daughter",
    emergencyContact: {
      name: "Test Caregiver",
      phone: "+962790000001",
      relationship: "Daughter",
    },
    photoBase64: image.toString("base64"),
  };

  // Test 1: Unauthenticated request
  const unauthorized = await callFunction(payload);

  assert.equal(unauthorized.body.error?.status, "UNAUTHENTICATED");

  console.log("PASS: Unauthenticated request rejected");

  // Test 2: Invalid image
  const invalid = await callFunction(
    {
      ...payload,
      photoBase64: Buffer.from("not an image").toString("base64"),
    },
    token,
  );

  assert.equal(invalid.body.error?.status, "INVALID_ARGUMENT");

  assert.equal((await userRef.get()).data().profileCompleted, false);

  console.log("PASS: Invalid image rejected");

  // Test 3: Valid profile and photo
  const valid = await callFunction(payload, token);

  assert.equal(valid.ok, true, JSON.stringify(valid.body));

  assert.equal(valid.body.result.success, true);

  const user = (await userRef.get()).data();
  const patient = (await patientRef.get()).data();

  const profile = (
    await patientRef.collection("sharedData").doc("profile").get()
  ).data();

  assert.equal(user.profileCompleted, true);

  assert.ok(
    patient.profilePhotoPath.startsWith(`patients/${patientId}/profile/`),
  );

  assert.equal(profile.profilePhotoPath, patient.profilePhotoPath);

  const [metadata] = await bucket.file(patient.profilePhotoPath).getMetadata();

  assert.equal(metadata.contentType, "image/jpeg");
  assert.ok(Number(metadata.size) > 0);

  console.log("PASS: Photo uploaded to Storage");
  console.log("PASS: Firestore profile completed");

  // Test 4: Existing location is preserved
  const location = (await locationRef.get()).data();

  assert.equal(location.latitude, 10);
  assert.equal(location.longitude, 20);

  console.log("PASS: Existing location preserved");

  // Test 5: Duplicate completion rejected
  const duplicate = await callFunction(payload, token);

  assert.equal(duplicate.ok, false);

  console.log("PASS: Duplicate completion rejected");

  // Test 6: Safe photo cleanup
  process.env.FUNCTIONS_EMULATOR = "true";

  const { uploadPatientPhoto } = requireFromFunctions("./patientPhoto.js");

  const temporaryPhoto = await uploadPatientPhoto(
    patientId,
    payload.photoBase64,
  );

  assert.notEqual(temporaryPhoto.path, patient.profilePhotoPath);

  const temporaryFile = bucket.file(temporaryPhoto.path);

  assert.equal((await temporaryFile.exists())[0], true);

  await temporaryPhoto.discard();

  assert.equal((await temporaryFile.exists())[0], false);

  await temporaryPhoto.discard();

  console.log("PASS: Temporary photo cleanup");

  const savedFile = bucket.file(patient.profilePhotoPath);

  assert.equal((await savedFile.exists())[0], true);

  console.log("PASS: Original patient photo preserved");
  // Test 7: Photo retrieval authorization
  const readPhoto = (authToken, targetId = patientId) =>
    callFunction({ patientId: targetId }, authToken, "getPatientProfilePhoto");

  // Unauthenticated access
  const anonymousPhoto = await readPhoto(null);

  assert.equal(anonymousPhoto.body.error?.status, "UNAUTHENTICATED");

  console.log("PASS: Unauthenticated photo access denied");

  // Primary caregiver access
  const caregiverPhoto = await readPhoto(token);

  assert.equal(caregiverPhoto.ok, true);

  const [originalBytes] = await savedFile.download();

  assert.deepEqual(
    Buffer.from(caregiverPhoto.body.result.photoBase64, "base64"),
    originalBytes,
  );

  console.log("PASS: Authorized caregiver photo access");

  // Cross-patient access
  const otherPatientId = `other-${randomUUID()}`;

  await db.collection("patients").doc(otherPatientId).set({
    isActive: true,
  });

  const crossPatient = await readPhoto(token, otherPatientId);

  assert.equal(crossPatient.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Cross-patient photo access denied");

  // Create family test account
  const familyAuthResponse = await fetch(
    "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-api-key",
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        email: `family-${randomUUID()}@example.com`,
        password: "LocalTest123!",
        returnSecureToken: true,
      }),
    },
  );

  assert.equal(familyAuthResponse.ok, true);

  const familyAuth = await familyAuthResponse.json();

  const familyUid = familyAuth.localId;
  const familyToken = familyAuth.idToken;

  const familyUserRef = db.collection("users").doc(familyUid);

  await familyUserRef.set({
    role: "family",
    isActive: true,
    patientId,
  });

  const familyRef = patientRef.collection("familyMembers").doc(familyUid);

  await familyRef.set({
    userId: familyUid,
    isActive: true,
    permissions: {
      viewPatientProfile: true,
    },
  });

  // Authorized family member
  const familyPhoto = await readPhoto(familyToken);

  assert.equal(familyPhoto.ok, true);

  assert.equal(
    familyPhoto.body.result.photoBase64,
    caregiverPhoto.body.result.photoBase64,
  );

  console.log("PASS: Authorized family photo access");

  // Revoked permission
  await familyRef.update({
    "permissions.viewPatientProfile": false,
  });

  const restrictedFamily = await readPhoto(familyToken);

  assert.equal(restrictedFamily.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Family without permission denied");

  // Inactive membership
  await familyRef.update({
    "permissions.viewPatientProfile": true,
    isActive: false,
  });

  const inactiveFamily = await readPhoto(familyToken);

  assert.equal(inactiveFamily.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Inactive family membership denied");

  // Inactive user
  await familyRef.update({ isActive: true });
  await familyUserRef.update({ isActive: false });

  const inactiveUser = await readPhoto(familyToken);

  assert.equal(inactiveUser.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Inactive user photo access denied");

  // Inactive patient
  await patientRef.update({ isActive: false });

  const inactivePatient = await readPhoto(token);

  assert.equal(inactivePatient.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Inactive patient photo access denied");
  console.log("\nALL INTEGRATION TESTS PASSED");
}

main()
  .catch((error) => {
    console.error(error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await db.terminate();
    await deleteApp(app);
  });
