const { test, before, after } = require("node:test");
const assert = require("node:assert/strict");

const {
  assertSucceeds,
  assertFails,
} = require("@firebase/rules-unit-testing");

const {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  deleteDoc,
} = require("firebase/firestore");

const {
  createTestEnvironment,
} = require("./test-environment.cjs");

let env;

const caregiverUid = "profile-test-caregiver";
const familyUid = "profile-test-family";

before(async () => {
  env = await createTestEnvironment();

  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, "users", caregiverUid), {
      fullName: "Test Caregiver",
      role: "caregiver",
      patientId: "profile-test-patient",
      isActive: true,
    });

    await setDoc(doc(db, "users", familyUid), {
      fullName: "Test Family Member",
      role: "family",
      patientId: "profile-test-patient",
      isActive: true,
    });
  });
});

after(async () => {
  if (env) {
    await env.cleanup();
  }
});

test("PROFILE-T01: Caregiver can read own account", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  const snapshot = await assertSucceeds(
    getDoc(doc(db, "users", caregiverUid)),
  );

  assert.equal(snapshot.data().fullName, "Test Caregiver");
});

test("PROFILE-T02: Family member can read own account", async () => {
  const db = env.authenticatedContext(familyUid).firestore();

  const snapshot = await assertSucceeds(
    getDoc(doc(db, "users", familyUid)),
  );

  assert.equal(snapshot.data().fullName, "Test Family Member");
});

test("PROFILE-T03: Caregiver cannot read another account", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    getDoc(doc(db, "users", familyUid)),
  );
});

test("PROFILE-T04: Unauthenticated account access denied", async () => {
  const db = env.unauthenticatedContext().firestore();

  await assertFails(
    getDoc(doc(db, "users", caregiverUid)),
  );
});

test("PROFILE-T05: Direct name update denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    updateDoc(doc(db, "users", caregiverUid), {
      fullName: "Unauthorized Name",
    }),
  );
});

test("PROFILE-T06: Direct phone update denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    updateDoc(doc(db, "users", caregiverUid), {
      phoneE164: "+962790000999",
    }),
  );
});

test("PROFILE-T07: Direct photo path update denied", async () => {
  const db = env.authenticatedContext(familyUid).firestore();

  await assertFails(
    updateDoc(doc(db, "users", familyUid), {
      profilePhotoPath: "unauthorized.jpg",
    }),
  );
});

test("PROFILE-T08: Direct role escalation denied", async () => {
  const db = env.authenticatedContext(familyUid).firestore();

  await assertFails(
    updateDoc(doc(db, "users", familyUid), {
      role: "caregiver",
    }),
  );
});

test("PROFILE-T09: Direct account deletion denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    deleteDoc(doc(db, "users", caregiverUid)),
  );
});