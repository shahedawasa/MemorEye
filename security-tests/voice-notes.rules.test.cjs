const { test, before, after } = require("node:test");
const assert = require("node:assert/strict");

const {
  assertSucceeds,
  assertFails,
} = require("@firebase/rules-unit-testing");

const {
  doc,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
  deleteDoc,
  collection,
  query,
  where,
} = require("firebase/firestore");

const {
  createTestEnvironment,
} = require("./test-environment.cjs");

let env;

const patientId = "voice-rules-test-patient";
const caregiverUid = "voice-rules-caregiver";
const familyUid = "voice-rules-family";
const restrictedUid = "voice-rules-restricted";

function noteRef(db, noteId = "active-note") {
  return doc(
    db,
    "patients",
    patientId,
    "voiceNotes",
    noteId,
  );
}

before(async () => {
  env = await createTestEnvironment();

  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, "patients", patientId), {
      fullName: "Test Patient",
      primaryCaregiverUid: caregiverUid,
      isActive: true,
    });

    await setDoc(doc(db, "users", caregiverUid), {
      role: "caregiver",
      patientId,
      profileCompleted: true,
      isActive: true,
    });

    await setDoc(
      doc(
        db,
        "patients",
        patientId,
        "caregiverAssignments",
        caregiverUid,
      ),
      {
        caregiverId: caregiverUid,
        role: "primary",
        isActive: true,
      },
    );

    for (const uid of [familyUid, restrictedUid]) {
      await setDoc(doc(db, "users", uid), {
        role: "family",
        patientId,
        isActive: true,
      });

      await setDoc(
        doc(db, "patients", patientId, "familyMembers", uid),
        {
          userId: uid,
          isActive: true,
          permissions: {
            voiceNotes: uid === familyUid,
          },
        },
      );
    }

    await setDoc(noteRef(db), {
      patientId,
      type: "text",
      text: "Test message",
      createdBy: caregiverUid,
      isActive: true,
      status: "saved",
    });

    await setDoc(noteRef(db, "removed-note"), {
      patientId,
      createdBy: caregiverUid,
      isActive: false,
      status: "removed",
    });
  });
});

after(async () => {
  if (env) {
    await env.cleanup();
  }
});

test("VOICE-T01: Caregiver can read active note", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertSucceeds(getDoc(noteRef(db)));
});

test("VOICE-T02: Authorized family can read active note", async () => {
  const db = env.authenticatedContext(familyUid).firestore();

  await assertSucceeds(getDoc(noteRef(db)));
});

test("VOICE-T03: Restricted family cannot read note", async () => {
  const db = env.authenticatedContext(restrictedUid).firestore();

  await assertFails(getDoc(noteRef(db)));
});

test("VOICE-T04: Anonymous access denied", async () => {
  const db = env.unauthenticatedContext().firestore();

  await assertFails(getDoc(noteRef(db)));
});

test("VOICE-T05: Removed note cannot be read", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(getDoc(noteRef(db, "removed-note")));
});

test("VOICE-T06: Active notes query succeeds", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  const activeQuery = query(
    collection(db, "patients", patientId, "voiceNotes"),
    where("isActive", "==", true),
  );

  const snapshot = await assertSucceeds(
    getDocs(activeQuery),
  );

  assert.equal(snapshot.size, 1);
  assert.equal(snapshot.docs[0].id, "active-note");
});

test("VOICE-T07: Unfiltered notes query denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    getDocs(
      collection(db, "patients", patientId, "voiceNotes"),
    ),
  );
});

test("VOICE-T08: Direct voice note creation denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    setDoc(noteRef(db, "new-note"), {
      patientId,
      createdBy: caregiverUid,
      isActive: true,
    }),
  );
});

test("VOICE-T09: Direct voice note update denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    updateDoc(noteRef(db), {
      text: "Unauthorized update",
    }),
  );
});

test("VOICE-T10: Direct voice note deletion denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(deleteDoc(noteRef(db)));
});