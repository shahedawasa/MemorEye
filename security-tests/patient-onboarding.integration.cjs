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
  // Test 8: Familiar person creation

  // Restore active test accounts after previous security tests.
  await patientRef.update({ isActive: true });
  await familyUserRef.update({ isActive: true });

  await familyRef.update({
    isActive: true,
    "permissions.viewPeople": true,
  });

  const peopleRef = patientRef.collection("familiarPersons");

  const personId = peopleRef.doc().id;
  const personRef = peopleRef.doc(personId);

  const secondImage = await sharp({
    create: {
      width: 100,
      height: 100,
      channels: 3,
      background: "#FFFFFF",
    },
  })
    .png()
    .toBuffer();

  const personPayload = {
    patientId,
    personId,
    fullName: "Test Familiar Person",
    relationshipType: "Son",
    gender: "male",
    memoryCue: "We used to walk together.",
    photoConsentAttested: true,
    photoBase64List: [image.toString("base64"), secondImage.toString("base64")],
  };

  const createPerson = (data, authToken) =>
    callFunction(data, authToken, "createFamiliarPerson");

  // 1. Unauthenticated request
  const anonymousPerson = await createPerson(personPayload, null);

  assert.equal(anonymousPerson.body.error?.status, "UNAUTHENTICATED");

  console.log("PASS: Unauthenticated person creation denied");

  // 2. Family member cannot create people
  const familyCreation = await createPerson(personPayload, familyToken);

  assert.equal(familyCreation.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Family person creation denied");

  // 3. Cross-patient creation
  const crossPatientCreation = await createPerson(
    {
      ...personPayload,
      patientId: otherPatientId,
    },
    token,
  );

  assert.equal(crossPatientCreation.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Cross-patient creation denied");

  // 4. Missing consent confirmation
  const missingConsent = await createPerson(
    {
      ...personPayload,
      photoConsentAttested: false,
    },
    token,
  );

  assert.equal(missingConsent.body.error?.status, "FAILED_PRECONDITION");

  console.log("PASS: Missing consent confirmation rejected");

  // 5. Invalid number of photos
  for (const invalidPhotos of [[], Array(4).fill(image.toString("base64"))]) {
    const invalidCount = await createPerson(
      {
        ...personPayload,
        photoBase64List: invalidPhotos,
      },
      token,
    );

    assert.equal(invalidCount.body.error?.status, "INVALID_ARGUMENT");
  }

  console.log("PASS: Invalid photo count rejected");

  // 6. Invalid image
  const invalidPersonImage = await createPerson(
    {
      ...personPayload,
      photoBase64List: [
        image.toString("base64"),
        Buffer.from("invalid image").toString("base64"),
      ],
    },
    token,
  );

  assert.equal(invalidPersonImage.body.error?.status, "INVALID_ARGUMENT");

  console.log("PASS: Invalid familiar person image rejected");

  // 7. Duplicate photos
  const duplicatePhotos = await createPerson(
    {
      ...personPayload,
      photoBase64List: [image.toString("base64"), image.toString("base64")],
    },
    token,
  );

  assert.equal(duplicatePhotos.body.error?.status, "INVALID_ARGUMENT");

  console.log("PASS: Duplicate photos rejected");

  // Verify that failed requests created no documents or files.
  assert.equal((await personRef.get()).exists, false);

  const photoPrefix = `patients/${patientId}/familiarPersons/${personId}/`;

  const [beforeFiles] = await bucket.getFiles({
    prefix: photoPrefix,
  });

  assert.equal(beforeFiles.length, 0);

  console.log("PASS: Failed requests left no files or documents");

  // 8. Successful creation
  const personCreation = await createPerson(personPayload, token);

  assert.equal(personCreation.ok, true, JSON.stringify(personCreation.body));

  assert.equal(personCreation.body.result.success, true);

  const createdPerson = (await personRef.get()).data();

  assert.equal(createdPerson.fullName, personPayload.fullName);
  assert.equal(createdPerson.isActive, true);
  assert.equal(createdPerson.createdByUid, uid);
  assert.equal(createdPerson.consentStatus, "pending");
  assert.equal(createdPerson.enrollmentStatus, "notEnrolled");
  assert.equal(createdPerson.photoStorageConsentAttested, true);
  assert.equal(createdPerson.photoPaths.length, 2);

  for (const photoPath of createdPerson.photoPaths) {
    assert.ok(photoPath.startsWith(photoPrefix));

    const [metadata] = await bucket.file(photoPath).getMetadata();

    assert.equal(metadata.contentType, "image/jpeg");
    assert.ok(Number(metadata.size) > 0);
  }

  console.log("PASS: Familiar person created successfully");
  console.log("PASS: Both familiar person photos uploaded");
  console.log("PASS: Consent and enrollment states preserved");

  // 9. Safe retry with same ID
  const retryPerson = await createPerson(personPayload, token);

  assert.equal(retryPerson.ok, true);
  assert.equal(retryPerson.body.result.alreadyCreated, true);

  const [afterFiles] = await bucket.getFiles({
    prefix: photoPrefix,
  });

  assert.equal(afterFiles.length, 2);

  console.log("PASS: Duplicate creation and upload prevented");
  // Test 9: Familiar person photo retrieval

  const readPersonPhoto = (authToken, index = 0, targetPatientId = patientId) =>
    callFunction(
      {
        patientId: targetPatientId,
        personId,
        photoIndex: index,
      },
      authToken,
      "getFamiliarPersonPhoto",
    );

  // Unauthenticated access
  const anonymousPersonPhoto = await readPersonPhoto(null);

  assert.equal(anonymousPersonPhoto.body.error?.status, "UNAUTHENTICATED");

  console.log("PASS: Unauthenticated familiar photo access denied");

  // Authorized caregiver: verify both photos
  for (let index = 0; index < 2; index++) {
    const result = await readPersonPhoto(token, index);

    assert.equal(result.ok, true);

    const [storedBytes] = await bucket
      .file(createdPerson.photoPaths[index])
      .download();

    assert.deepEqual(
      Buffer.from(result.body.result.photoBase64, "base64"),
      storedBytes,
    );
  }

  console.log("PASS: Caregiver retrieved both familiar photos");

  // Authorized family member
  const authorizedFamilyPhoto = await readPersonPhoto(familyToken);

  assert.equal(authorizedFamilyPhoto.ok, true);
  assert.ok(authorizedFamilyPhoto.body.result.photoBase64);

  console.log("PASS: Authorized family familiar photo access");

  // Family without viewPeople permission
  await familyRef.update({
    "permissions.viewPeople": false,
  });

  const deniedFamilyPhoto = await readPersonPhoto(familyToken);

  assert.equal(deniedFamilyPhoto.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Family without viewPeople denied");

  await familyRef.update({
    "permissions.viewPeople": true,
  });

  // Cross-patient access
  const crossPatientPhoto = await readPersonPhoto(token, 0, otherPatientId);

  assert.equal(crossPatientPhoto.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Cross-patient familiar photo access denied");

  // Invalid photo index
  const invalidIndex = await readPersonPhoto(token, 4);

  assert.equal(invalidIndex.body.error?.status, "INVALID_ARGUMENT");

  console.log("PASS: Invalid photo index rejected");

  // Photo does not exist at requested index
  const missingPhoto = await readPersonPhoto(token, 2);

  assert.equal(missingPhoto.ok, true);
  assert.equal(missingPhoto.body.result.photoBase64, null);

  console.log("PASS: Missing photo handled");

  // Inactive familiar person
  await personRef.update({ isActive: false });

  const inactivePersonPhoto = await readPersonPhoto(token);

  assert.equal(inactivePersonPhoto.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Inactive familiar person photo access denied");

  await personRef.update({ isActive: true });

  // Missing storage consent confirmation
  await personRef.update({
    photoStorageConsentAttested: false,
  });

  const noConsentPhoto = await readPersonPhoto(token);

  assert.equal(noConsentPhoto.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Familiar photo without consent denied");

  await personRef.update({
    photoStorageConsentAttested: true,
  });

  // Invalid stored Storage path
  await personRef.update({
    photoPaths: [patient.profilePhotoPath],
  });

  const invalidPhotoPath = await readPersonPhoto(token);

  assert.equal(invalidPhotoPath.body.error?.status, "FAILED_PRECONDITION");

  console.log("PASS: Invalid Storage path rejected");

  // Restore original photo paths
  await personRef.update({
    photoPaths: createdPerson.photoPaths,
  });
  // Test 10: Familiar person update

  const updatePayload = {
    patientId,
    personId,
    fullName: "Updated Familiar Person",
    relationshipType: "Son",
    gender: "male",
    memoryCue: "Updated memory story.",
    expectedRevision: 0,
  };

  const updatePerson = (data, authToken) =>
    callFunction(data, authToken, "updateFamiliarPerson");

  // 1. Unauthenticated update
  const anonymousUpdate = await updatePerson(updatePayload, null);

  assert.equal(anonymousUpdate.body.error?.status, "UNAUTHENTICATED");

  console.log("PASS: Unauthenticated person update denied");

  // 2. Family member update
  const familyUpdate = await updatePerson(updatePayload, familyToken);

  assert.equal(familyUpdate.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Family person update denied");

  // 3. Cross-patient update
  const crossPatientUpdate = await updatePerson(
    {
      ...updatePayload,
      patientId: otherPatientId,
    },
    token,
  );

  assert.equal(crossPatientUpdate.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Cross-patient update denied");

  // 4. Metadata-only update
  const metadataUpdate = await updatePerson(updatePayload, token);

  assert.equal(metadataUpdate.ok, true, JSON.stringify(metadataUpdate.body));

  assert.equal(metadataUpdate.body.result.revision, 1);
  assert.equal(metadataUpdate.body.result.photosReplaced, false);

  const updatedPerson = (await personRef.get()).data();

  assert.equal(updatedPerson.fullName, updatePayload.fullName);
  assert.equal(updatedPerson.memoryCue, updatePayload.memoryCue);
  assert.equal(updatedPerson.revision, 1);

  assert.deepEqual(updatedPerson.photoPaths, createdPerson.photoPaths);

  console.log("PASS: Familiar person information updated");

  for (const photoPath of updatedPerson.photoPaths) {
    assert.equal((await bucket.file(photoPath).exists())[0], true);
  }

  console.log("PASS: Original photos preserved during metadata update");

  // 5. Stale revision rejected
  const staleUpdate = await updatePerson(updatePayload, token);

  assert.equal(staleUpdate.body.error?.status, "FAILED_PRECONDITION");

  console.log("PASS: Stale revision rejected");

  // Replacement image
  const replacementImage = await sharp({
    create: {
      width: 120,
      height: 120,
      channels: 3,
      background: "#FFA500",
    },
  })
    .png()
    .toBuffer();

  const replacementPayload = {
    ...updatePayload,
    expectedRevision: 1,
    photoConsentAttested: true,
    photoBase64List: [replacementImage.toString("base64")],
  };

  // 6. Missing consent
  const missingReplacementConsent = await updatePerson(
    {
      ...replacementPayload,
      photoConsentAttested: false,
    },
    token,
  );

  assert.equal(
    missingReplacementConsent.body.error?.status,
    "FAILED_PRECONDITION",
  );

  console.log("PASS: Photo replacement without consent denied");

  // 7. Invalid replacement photo
  const invalidReplacement = await updatePerson(
    {
      ...replacementPayload,
      photoBase64List: [Buffer.from("invalid image").toString("base64")],
    },
    token,
  );

  assert.equal(invalidReplacement.body.error?.status, "INVALID_ARGUMENT");

  const afterFailedUpdate = (await personRef.get()).data();

  assert.equal(afterFailedUpdate.revision, 1);

  assert.deepEqual(afterFailedUpdate.photoPaths, createdPerson.photoPaths);

  for (const photoPath of createdPerson.photoPaths) {
    assert.equal((await bucket.file(photoPath).exists())[0], true);
  }

  console.log("PASS: Failed replacement preserved original photos");

  // Simulate previously enrolled test record.
  await personRef.update({
    consentStatus: "granted",
    enrollmentStatus: "ready",
  });

  // 8. Successful replacement
  const replacementResult = await updatePerson(replacementPayload, token);

  assert.equal(
    replacementResult.ok,
    true,
    JSON.stringify(replacementResult.body),
  );

  assert.equal(replacementResult.body.result.photosReplaced, true);
  assert.equal(replacementResult.body.result.revision, 2);

  const replacedPerson = (await personRef.get()).data();

  assert.equal(replacedPerson.photoPaths.length, 1);
  assert.equal(replacedPerson.revision, 2);

  assert.notEqual(replacedPerson.photoPaths[0], createdPerson.photoPaths[0]);

  const [replacementMetadata] = await bucket
    .file(replacedPerson.photoPaths[0])
    .getMetadata();

  assert.equal(replacementMetadata.contentType, "image/jpeg");

  console.log("PASS: New familiar photo uploaded and linked");

  // 9. Old photo cleanup
  for (const oldPath of createdPerson.photoPaths) {
    assert.equal((await bucket.file(oldPath).exists())[0], false);
  }

  const [remainingPhotos] = await bucket.getFiles({
    prefix: photoPrefix,
  });

  assert.equal(remainingPhotos.length, 1);

  console.log("PASS: Superseded photos removed");

  // 10. Consent and enrollment reset
  assert.equal(replacedPerson.consentStatus, "pending");
  assert.equal(replacedPerson.enrollmentStatus, "notEnrolled");

  console.log("PASS: Consent and enrollment reset after replacement");

  // 11. Retrieve replacement image
  const retrievedReplacement = await readPersonPhoto(token);

  assert.equal(retrievedReplacement.ok, true);

  const [replacementBytes] = await bucket
    .file(replacedPerson.photoPaths[0])
    .download();

  assert.deepEqual(
    Buffer.from(retrievedReplacement.body.result.photoBase64, "base64"),
    replacementBytes,
  );

  console.log("PASS: Replacement photo retrieved successfully");
  // Familiar person removal tests
  const removePerson = async (data, authToken) => {
    const headers = {
      "Content-Type": "application/json",
    };

    if (authToken) {
      headers.Authorization = `Bearer ${authToken}`;
    }

    const response = await fetch(
      "http://127.0.0.1:5001/demo-memoreye/us-central1/removeFamiliarPerson",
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
  };

  const removalPayload = {
    patientId,
    personId,
    expectedRevision: 2,
  };

  // 1. Unauthenticated removal
  const unauthenticatedRemoval = await removePerson(removalPayload);

  assert.equal(unauthenticatedRemoval.body.error?.status, "UNAUTHENTICATED");

  console.log("PASS: Unauthenticated removal denied");

  // 2. Family member removal
  const familyRemoval = await removePerson(removalPayload, familyToken);

  assert.equal(familyRemoval.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Family member removal denied");

  // 3. Cross-patient removal
  const crossPatientRemoval = await removePerson(
    {
      ...removalPayload,
      patientId: otherPatientId,
    },
    token,
  );

  assert.equal(crossPatientRemoval.body.error?.status, "PERMISSION_DENIED");

  console.log("PASS: Cross-patient removal denied");

  // 4. Stale revision
  const staleRemoval = await removePerson(
    {
      ...removalPayload,
      expectedRevision: 1,
    },
    token,
  );

  assert.equal(staleRemoval.body.error?.status, "FAILED_PRECONDITION");

  console.log("PASS: Stale removal rejected");

  // 5. Failed requests preserve existing data
  const beforeRemoval = (await personRef.get()).data();

  assert.equal(beforeRemoval.isActive, true);
  assert.equal(beforeRemoval.revision, 2);

  for (const photoPath of beforeRemoval.photoPaths) {
    assert.equal((await bucket.file(photoPath).exists())[0], true);
  }

  console.log("PASS: Failed removals preserved person and photos");

  // Create an unrelated test record.
  const siblingRef = personRef.parent.doc();

  await siblingRef.set({
    fullName: "Unrelated Test Person",
    isActive: true,
  });

  // 6. Authorized removal
  const removalResult = await removePerson(removalPayload, token);

  assert.equal(removalResult.ok, true, JSON.stringify(removalResult.body));

  assert.equal(removalResult.body.result.success, true);
  assert.equal(removalResult.body.result.revision, 3);
  assert.equal(removalResult.body.result.cleanupComplete, true);

  console.log("PASS: Familiar person removed successfully");

  // 7. Verify removal record
  const removedPerson = (await personRef.get()).data();

  assert.equal(removedPerson.isActive, false);
  assert.equal(removedPerson.enrollmentStatus, "notEnrolled");
  assert.equal(removedPerson.photoStorageConsentAttested, false);
  assert.equal(removedPerson.photoCleanupPending, false);

  assert.deepEqual(removedPerson.photoPaths, []);
  assert.deepEqual(removedPerson.photoCleanupPaths, []);

  assert.equal(removedPerson.fullName, undefined);
  assert.equal(removedPerson.memoryCue, undefined);

  console.log("PASS: Personal information removed");

  // 8. Verify Storage cleanup
  const [filesAfterRemoval] = await bucket.getFiles({
    prefix: photoPrefix,
  });

  assert.equal(filesAfterRemoval.length, 0);

  console.log("PASS: Removed person photos cleaned up");

  // 9. Photo access blocked
  const removedPhotoAccess = await readPersonPhoto(token);

  assert.equal(removedPhotoAccess.ok, false);

  console.log("PASS: Removed person photo access denied");

  // 10. Other people unaffected
  const siblingSnapshot = await siblingRef.get();

  assert.equal(siblingSnapshot.exists, true);
  assert.equal(siblingSnapshot.data().isActive, true);

  console.log("PASS: Other familiar people preserved");

  // 11. Safe retry
  const retryRemoval = await removePerson(removalPayload, token);

  assert.equal(retryRemoval.ok, true);
  assert.equal(retryRemoval.body.result.alreadyRemoved, true);
  assert.equal(retryRemoval.body.result.revision, 3);
  assert.equal(retryRemoval.body.result.cleanupComplete, true);

  console.log("PASS: Duplicate removal safely handled");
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
