const { test } = require("node:test");
const assert = require("node:assert/strict");

const {
  doc,
  getDocFromServer,
} = require("firebase/firestore");

const {
  createTestEnvironment,
} = require("./test-environment.cjs");

const {
  IDS,
  seedTestData,
} = require("./test-fixtures.cjs");

test("Create and verify isolated test fixtures", async () => {
  const testEnv = await createTestEnvironment();

  try {
    assert.equal(
      testEnv.projectId,
      "demo-memoreye-security-tests"
    );

    await seedTestData(testEnv);

    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();

      const documents = [
        ["users", IDS.caregiverA],
        ["users", IDS.caregiverB],
        ["users", IDS.familyA],
        ["patients", IDS.patientA],
        ["patients", IDS.patientB],
        [
          "patients",
          IDS.patientA,
          "caregiverAssignments",
          IDS.caregiverA,
        ],
        [
          "patients",
          IDS.patientB,
          "caregiverAssignments",
          IDS.caregiverB,
        ],
        [
          "patients",
          IDS.patientA,
          "familyMembers",
          IDS.familyA,
        ],
        [
          "patients",
          IDS.patientA,
          "familiarPersons",
          IDS.personA,
        ],
      ];

      for (const segments of documents) {
        const ref = doc(db, ...segments);
        const snapshot = await getDocFromServer(ref);

        assert.ok(
          snapshot.exists(),
          `Missing document: ${ref.path}`
        );

        console.log(`Verified: ${ref.path}`);
      }

      const familyMembership = await getDocFromServer(
        doc(
          db,
          "patients",
          IDS.patientA,
          "familyMembers",
          IDS.familyA
        )
      );

      assert.equal(
        familyMembership.data().permissions.viewPeople,
        true
      );

      console.log("Family permission verified.");
      console.log("All 9 test documents verified.");
    });
  } finally {
    await testEnv.cleanup();
  }
});