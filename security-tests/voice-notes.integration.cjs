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

const app = initializeApp({
  projectId: "demo-memoreye",
  storageBucket: "demo-memoreye.appspot.com",
});

const db = getFirestore(app);
const bucket = getStorage(app).bucket();

async function createAccount() {
  const email = `voice-${randomUUID()}@example.com`;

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

async function callFunction(name, data, account) {
  const headers = {
    "Content-Type": "application/json",
  };

  if (account) {
    headers.Authorization = `Bearer ${account.token}`;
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

function assertError(response, status) {
  assert.equal(response.ok, false);

  assert.equal(
    response.body.error?.status,
    status,
    JSON.stringify(response.body),
  );
}

function createWav(seconds = 2) {
  const sampleRate = 16000;
  const dataSize = seconds * sampleRate * 2;

  const buffer = Buffer.alloc(44 + dataSize);

  buffer.write("RIFF", 0);
  buffer.writeUInt32LE(36 + dataSize, 4);
  buffer.write("WAVE", 8);
  buffer.write("fmt ", 12);

  buffer.writeUInt32LE(16, 16);
  buffer.writeUInt16LE(1, 20);
  buffer.writeUInt16LE(1, 22);
  buffer.writeUInt32LE(sampleRate, 24);
  buffer.writeUInt32LE(sampleRate * 2, 28);
  buffer.writeUInt16LE(2, 32);
  buffer.writeUInt16LE(16, 34);

  buffer.write("data", 36);
  buffer.writeUInt32LE(dataSize, 40);

  return buffer;
}

async function main() {
  const caregiver = await createAccount();
  const family = await createAccount();
  const restricted = await createAccount();

  const patientId = `voice-test-${randomUUID()}`;
  const patientRef = db.collection("patients").doc(patientId);
  const notesRef = patientRef.collection("voiceNotes");

  await patientRef.set({
    fullName: "Test Patient",
    primaryCaregiverUid: caregiver.uid,
    isActive: true,
  });

  await db.collection("users").doc(caregiver.uid).set({
    fullName: "Test Caregiver",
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
      role: "primary",
      relationshipToPatient: "Daughter",
      isActive: true,
    });

  for (const account of [family, restricted]) {
    await db.collection("users").doc(account.uid).set({
      fullName: "Test Family Member",
      email: account.email,
      role: "family",
      patientId,
      isActive: true,
    });

    await patientRef
      .collection("familyMembers")
      .doc(account.uid)
      .set({
        userId: account.uid,
        fullName: "Test Family Member",
        relationshipToPatient: "Son",
        isActive: true,
        permissions: {
          voiceNotes: account.uid === family.uid,
        },
      });
  }

  const payload = (account, data) => ({
    patientId,
    expectedUid: account.uid,
    ...data,
  });

  const textPayload = {
    type: "text",
    text: "Hello, this is a test message.",
    language: "en",
  };

  const wav = createWav(2);
  const audioBase64 = wav.toString("base64");

  const recordingPayload = {
    type: "recording",
    audioBase64,
  };

  // 1. Authentication.
  assertError(
    await callFunction("createVoiceNote", textPayload),
    "UNAUTHENTICATED",
  );

  console.log("PASS 01: Authentication required");

  // 2. Account mismatch.
  assertError(
    await callFunction(
      "createVoiceNote",
      payload(family, {
        ...textPayload,
        expectedUid: caregiver.uid,
      }),
      family,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 02: Account mismatch rejected");

  // 3. Caregiver text message.
  const textNote = assertSuccess(
    await callFunction(
      "createVoiceNote",
      payload(caregiver, textPayload),
      caregiver,
    ),
  );

  const savedText = (await notesRef.doc(textNote.noteId).get()).data();

  assert.equal(savedText.type, "text");
  assert.equal(savedText.text, textPayload.text);
  assert.equal(savedText.createdBy, caregiver.uid);
  assert.equal(savedText.status, "saved");
  assert.equal(savedText.audioPath, null);

  console.log("PASS 03: Caregiver text message saved");

  // 4. Authorized family message in Arabic.
  const familyNote = assertSuccess(
    await callFunction(
      "createVoiceNote",
      payload(family, {
        type: "text",
        text: "مرحبا، هذه رسالة تجريبية.",
        language: "ar",
      }),
      family,
    ),
  );

  assert.equal(
    (await notesRef.doc(familyNote.noteId).get()).data().language,
    "ar",
  );

  console.log("PASS 04: Authorized family text message saved");

  // 5. Missing permission.
  assertError(
    await callFunction(
      "createVoiceNote",
      payload(restricted, textPayload),
      restricted,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 05: Missing permission blocks access");

  // 6. Cross-patient operation.
  assertError(
    await callFunction(
      "createVoiceNote",
      payload(caregiver, {
        ...textPayload,
        patientId: "another-patient",
      }),
      caregiver,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 06: Cross-patient access denied");

  // 7. Invalid text.
  for (const invalid of [
    { text: "" },
    { text: "x".repeat(1001) },
    { language: "invalid" },
  ]) {
    assertError(
      await callFunction(
        "createVoiceNote",
        payload(caregiver, {
          ...textPayload,
          ...invalid,
        }),
        caregiver,
      ),
      "INVALID_ARGUMENT",
    );
  }

  console.log("PASS 07: Invalid text messages rejected");

  // 8. Invalid audio.
  assertError(
    await callFunction(
      "createVoiceNote",
      payload(caregiver, {
        type: "recording",
        audioBase64: Buffer.from("invalid").toString("base64"),
      }),
      caregiver,
    ),
    "INVALID_ARGUMENT",
  );

  console.log("PASS 08: Invalid recording rejected");

  // 9. Duration limit.
  assertError(
    await callFunction(
      "createVoiceNote",
      payload(caregiver, {
        type: "recording",
        audioBase64: createWav(61).toString("base64"),
      }),
      caregiver,
    ),
    "INVALID_ARGUMENT",
  );

  console.log("PASS 09: Recording duration limit enforced");

  // 10. Save recording.
  const recording = assertSuccess(
    await callFunction(
      "createVoiceNote",
      payload(caregiver, recordingPayload),
      caregiver,
    ),
  );

  const recordingRef = notesRef.doc(recording.noteId);

  const savedRecording = (await recordingRef.get()).data();

  assert.equal(savedRecording.durationMs, 2000);
  assert.equal(savedRecording.sampleRate, 16000);
  assert.equal(savedRecording.audioSizeBytes, wav.length);

  const [exists] = await bucket
    .file(savedRecording.audioPath)
    .exists();

  assert.equal(exists, true);

  console.log("PASS 10: Audio uploaded and metadata saved");

  // 11. Retrieve recording.
  const retrieved = assertSuccess(
    await callFunction(
      "getVoiceNoteAudio",
      payload(caregiver, {
        noteId: recording.noteId,
      }),
      caregiver,
    ),
  );

  assert.equal(retrieved.audioBase64, audioBase64);
  assert.equal(retrieved.contentType, "audio/wav");

  console.log("PASS 11: Authorized audio playback");

  // 12. Authorized family can retrieve recording.
  assertSuccess(
    await callFunction(
      "getVoiceNoteAudio",
      payload(family, {
        noteId: recording.noteId,
      }),
      family,
    ),
  );

  console.log("PASS 12: Family audio playback authorized");

  // 13. Restricted family cannot retrieve recording.
  assertError(
    await callFunction(
      "getVoiceNoteAudio",
      payload(restricted, {
        noteId: recording.noteId,
      }),
      restricted,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 13: Unauthorized playback denied");

  // 14. Family cannot remove another user's note.
  assertError(
    await callFunction(
      "removeVoiceNote",
      payload(family, {
        noteId: recording.noteId,
      }),
      family,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 14: Family cannot delete caregiver notes");

  // 15. Family recording and own deletion.
  const familyRecording = assertSuccess(
    await callFunction(
      "createVoiceNote",
      payload(family, recordingPayload),
      family,
    ),
  );

  const familyRecordingPath = (
    await notesRef.doc(familyRecording.noteId).get()
  ).data().audioPath;

  const removedFamilyRecording = assertSuccess(
    await callFunction(
      "removeVoiceNote",
      payload(family, {
        noteId: familyRecording.noteId,
      }),
      family,
    ),
  );

  assert.equal(removedFamilyRecording.cleanupComplete, true);

  const [familyAudioExists] = await bucket
    .file(familyRecordingPath)
    .exists();

  assert.equal(familyAudioExists, false);

  console.log("PASS 15: Family can remove own recording");

  // 16. Caregiver removes a family note.
  assertSuccess(
    await callFunction(
      "removeVoiceNote",
      payload(caregiver, {
        noteId: familyNote.noteId,
      }),
      caregiver,
    ),
  );

  const removedText = (
    await notesRef.doc(familyNote.noteId).get()
  ).data();

  assert.equal(removedText.isActive, false);
  assert.equal(removedText.text, undefined);

  console.log("PASS 16: Caregiver can remove family notes");

  // 17. Recording deletion and storage cleanup.
  const removedRecording = assertSuccess(
    await callFunction(
      "removeVoiceNote",
      payload(caregiver, {
        noteId: recording.noteId,
      }),
      caregiver,
    ),
  );

  assert.equal(removedRecording.cleanupComplete, true);

  const removedData = (await recordingRef.get()).data();

  assert.equal(removedData.isActive, false);
  assert.equal(removedData.status, "removed");
  assert.equal(removedData.audioCleanupPending, false);
  assert.equal(removedData.audioPath, undefined);

  const [removedExists] = await bucket
    .file(savedRecording.audioPath)
    .exists();

  assert.equal(removedExists, false);

  console.log("PASS 17: Recording and storage file removed");

  // 18. Removed recording cannot be retrieved.
  assertError(
    await callFunction(
      "getVoiceNoteAudio",
      payload(caregiver, {
        noteId: recording.noteId,
      }),
      caregiver,
    ),
    "NOT_FOUND",
  );

  console.log("PASS 18: Removed recording is inaccessible");

  // 19. Revoked permission.
  const familyRef = patientRef
    .collection("familyMembers")
    .doc(family.uid);

  await familyRef.update({
    "permissions.voiceNotes": false,
  });

  assertError(
    await callFunction(
      "createVoiceNote",
      payload(family, textPayload),
      family,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 19: Revoked permission enforced");

  // 20. Inactive account.
  await db.collection("users").doc(caregiver.uid).update({
    isActive: false,
  });

  assertError(
    await callFunction(
      "createVoiceNote",
      payload(caregiver, textPayload),
      caregiver,
    ),
    "PERMISSION_DENIED",
  );

  console.log("PASS 20: Inactive account blocked");

  console.log("\nAll 20 voice notes test scenarios passed.");
  if (process.env.MEMOREYE_VOICE_UI_TEST === "true") {
  await db.collection("users").doc(caregiver.uid).update({
    isActive: true,
  });

  await familyRef.update({
    "permissions.voiceNotes": true,
  });

  const { getAuth } = requireFromFunctions("firebase-admin/auth");

  for (const account of [caregiver, family, restricted]) {
    await getAuth(app).updateUser(account.uid, {
      emailVerified: true,
    });
  }

  console.log("\nLOCAL EMULATOR UI TEST ACCOUNTS");
  console.log("Caregiver:", caregiver.email);
  console.log("Authorized family:", family.email);
  console.log("Restricted family:", restricted.email);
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