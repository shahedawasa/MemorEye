const {
  test,
  before,
  beforeEach,
  after,
} = require("node:test");

const assert = require("node:assert/strict");

const {
  assertSucceeds,
  assertFails,
} = require("@firebase/rules-unit-testing");


const {
  doc,
  getDocFromServer,
  updateDoc,
  deleteField,
  setDoc,
  deleteDoc,
} = require("firebase/firestore");

const {
  createTestEnvironment,
} = require("./test-environment.cjs");

const {
  IDS,
  seedTestData,
} = require("./test-fixtures.cjs");

let testEnv;

// Initialize the isolated testing environment.
before(async () => {
  testEnv = await createTestEnvironment();

  assert.equal(
    testEnv.projectId,
    "demo-memoreye-security-tests"
  );
});

// Restore the baseline before every test.
beforeEach(async () => {
  await seedTestData(testEnv);
});

// Close connections after all tests.
after(async () => {
  if (testEnv) {
    await testEnv.cleanup();
  }
});

function familiarPersonRef(db) {
  return doc(
    db,
    "patients",
    IDS.patientA,
    "familiarPersons",
    IDS.personA
  );
}

// SEC-T01
test("SEC-T01: Primary caregiver can read familiar person", async () => {
  const db = testEnv
    .authenticatedContext(IDS.caregiverA)
    .firestore();

  const snapshot = await assertSucceeds(
    getDocFromServer(familiarPersonRef(db))
  );

  assert.ok(snapshot.exists());

  assert.equal(
    snapshot.data().fullName,
    "Test Familiar Person"
  );
});

// SEC-T02
test("SEC-T02: Authorized family member can read familiar person", async () => {
  const db = testEnv
    .authenticatedContext(IDS.familyA)
    .firestore();

  const snapshot = await assertSucceeds(
    getDocFromServer(familiarPersonRef(db))
  );

  assert.ok(snapshot.exists());

  assert.equal(
    snapshot.data().fullName,
    "Test Familiar Person"
  );
});

// SEC-T03
test("SEC-T03: Unauthenticated user cannot read familiar person", async () => {
  const db = testEnv
    .unauthenticatedContext()
    .firestore();

  await assertFails(
    getDocFromServer(familiarPersonRef(db))
  );
});
// SEC-T04
test("SEC-T04: Inactive patient blocks family access", async () => {
  await updateTestDocument(
    ["patients", IDS.patientA],
    { isActive: false }
  );

  const db = testEnv
    .authenticatedContext(IDS.familyA)
    .firestore();

  await assertFails(
    getDocFromServer(familiarPersonRef(db))
  );
});

// SEC-T05
test("SEC-T05: Inactive family membership blocks access", async () => {
  await updateTestDocument(
    familyMembershipPath(),
    { isActive: false }
  );

  const db = testEnv
    .authenticatedContext(IDS.familyA)
    .firestore();

  await assertFails(
    getDocFromServer(familiarPersonRef(db))
  );
});

// SEC-T06
test("SEC-T06: Inactive user account blocks access", async () => {
  await updateTestDocument(
    ["users", IDS.familyA],
    { isActive: false }
  );

  const db = testEnv
    .authenticatedContext(IDS.familyA)
    .firestore();

  await assertFails(
    getDocFromServer(familiarPersonRef(db))
  );
});

// SEC-T07
test("SEC-T07: Missing viewPeople permission blocks access", async () => {
  await updateTestDocument(
    familyMembershipPath(),
    {
      "permissions.viewPeople": deleteField(),
    }
  );

  const db = testEnv
    .authenticatedContext(IDS.familyA)
    .firestore();

  await assertFails(
    getDocFromServer(familiarPersonRef(db))
  );
});

// SEC-T08
test("SEC-T08: Caregiver cannot access another patient's familiar person", async () => {
  const db = testEnv
    .authenticatedContext(IDS.caregiverB)
    .firestore();

  await assertFails(
    getDocFromServer(familiarPersonRef(db))
  );
});
// SEC-T09
test("SEC-T09: Direct familiar person creation is denied", async () => {
  const db = testEnv
    .authenticatedContext(IDS.caregiverA)
    .firestore();

  const newPersonRef = doc(
    db,
    "patients",
    IDS.patientA,
    "familiarPersons",
    "test-unauthorized-person"
  );

  await assertFails(
    setDoc(newPersonRef, {
      fullName: "Unauthorized Person",
      isActive: true,
    })
  );

  await assertFails(
    getDocFromServer(newPersonRef)
  );
});

// SEC-T10
test("SEC-T10: Direct familiar person update is denied", async () => {
  const db = testEnv
    .authenticatedContext(IDS.caregiverA)
    .firestore();

  await assertFails(
    updateDoc(familiarPersonRef(db), {
      fullName: "Unauthorized Update",
    })
  );

  const snapshot = await assertSucceeds(
    getDocFromServer(familiarPersonRef(db))
  );

  assert.equal(
    snapshot.data().fullName,
    "Test Familiar Person"
  );
});

// SEC-T11
test("SEC-T11: Direct familiar person deletion is denied", async () => {
  const db = testEnv
    .authenticatedContext(IDS.caregiverA)
    .firestore();

  await assertFails(
    deleteDoc(familiarPersonRef(db))
  );

  const snapshot = await assertSucceeds(
    getDocFromServer(familiarPersonRef(db))
  );

  assert.ok(snapshot.exists());
});

// SEC-T12
test("SEC-T12: Restricted patient field update is denied", async () => {
  const db = testEnv
    .authenticatedContext(IDS.caregiverA)
    .firestore();

  const patientRef = doc(
    db,
    "patients",
    IDS.patientA
  );

  // Positive control: permitted settings update.
  await assertSucceeds(
    updateDoc(patientRef, {
      announcementCooldownSeconds: 90,
    })
  );

  // Attempt to change a restricted field.
  await assertFails(
    updateDoc(patientRef, {
      primaryCaregiverUid: IDS.caregiverB,
    })
  );

  const snapshot = await assertSucceeds(
    getDocFromServer(patientRef)
  );

  assert.equal(
    snapshot.data().primaryCaregiverUid,
    IDS.caregiverA
  );

  assert.equal(
    snapshot.data().announcementCooldownSeconds,
    90
  );
});
async function updateTestDocument(segments, changes) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await updateDoc(
      doc(db, ...segments),
      changes
    );
  });
}

function familyMembershipPath() {
  return [
    "patients",
    IDS.patientA,
    "familyMembers",
    IDS.familyA,
  ];
}
test("Removed person cannot be read by caregiver or family", async () => {
  await updateTestDocument(
    ["patients", IDS.patientA, "familiarPersons", IDS.personA],
    { isActive: false }
  );

  for (const uid of [IDS.caregiverA, IDS.familyA]) {
    const db = testEnv
      .authenticatedContext(uid)
      .firestore();

    await assertFails(
      getDocFromServer(familiarPersonRef(db))
    );
  }
});

test("Active familiar people query is authorized", async () => {
  const {
    collection,
    query,
    where,
    getDocsFromServer,
  } = require("firebase/firestore");

  for (const uid of [IDS.caregiverA, IDS.familyA]) {
    const db = testEnv
      .authenticatedContext(uid)
      .firestore();

    const peopleRef = collection(
      db,
      "patients",
      IDS.patientA,
      "familiarPersons"
    );

    const snapshot = await assertSucceeds(
      getDocsFromServer(
        query(peopleRef, where("isActive", "==", true))
      )
    );

    assert.equal(snapshot.size, 1);

    await assertFails(
      getDocsFromServer(peopleRef)
    );
  }
});

test("Removed person is excluded from active query", async () => {
  const {
    collection,
    query,
    where,
    getDocsFromServer,
  } = require("firebase/firestore");

  await updateTestDocument(
    ["patients", IDS.patientA, "familiarPersons", IDS.personA],
    { isActive: false }
  );

  for (const uid of [IDS.caregiverA, IDS.familyA]) {
    const db = testEnv
      .authenticatedContext(uid)
      .firestore();

    const snapshot = await assertSucceeds(
      getDocsFromServer(
        query(
          collection(
            db,
            "patients",
            IDS.patientA,
            "familiarPersons"
          ),
          where("isActive", "==", true)
        )
      )
    );

    assert.equal(snapshot.size, 0);
  }
});