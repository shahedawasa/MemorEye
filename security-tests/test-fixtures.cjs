const {
  doc,
  writeBatch,
} = require("firebase/firestore");

const IDS = Object.freeze({
  patientA: "test-patient-a",
  patientB: "test-patient-b",
  caregiverA: "test-caregiver-a",
  caregiverB: "test-caregiver-b",
  familyA: "test-family-a",
  personA: "test-person-a",
});

async function seedTestData(testEnv) {
  if (testEnv.projectId !== "demo-memoreye-security-tests") {
    throw new Error("Unsafe test environment.");
  }

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const batch = writeBatch(db);

    // Primary caregivers and their patients.
    for (const [patientId, caregiverId] of [
      [IDS.patientA, IDS.caregiverA],
      [IDS.patientB, IDS.caregiverB],
    ]) {
      batch.set(doc(db, "users", caregiverId), {
        role: "caregiver",
        patientId: patientId,
        isActive: true,
        profileCompleted: true,
      });

      batch.set(doc(db, "patients", patientId), {
        fullName: "Test Patient",
        primaryCaregiverUid: caregiverId,
        isActive: true,
        announcementCooldownSeconds: 60,
      });

      batch.set(
        doc(
          db,
          "patients",
          patientId,
          "caregiverAssignments",
          caregiverId
        ),
        {
          caregiverId: caregiverId,
          role: "primary",
          isActive: true,
        }
      );
    }

    // Family member account.
    batch.set(doc(db, "users", IDS.familyA), {
      role: "family",
      patientId: IDS.patientA,
      isActive: true,
    });

    // Family membership and permissions.
    batch.set(
      doc(
        db,
        "patients",
        IDS.patientA,
        "familyMembers",
        IDS.familyA
      ),
      {
        userId: IDS.familyA,
        isActive: true,
        permissions: {
          viewPeople: true,
        },
      }
    );

    // Familiar person.
    batch.set(
      doc(
        db,
        "patients",
        IDS.patientA,
        "familiarPersons",
        IDS.personA
      ),
      {
        fullName: "Test Familiar Person",
        relationship: "Daughter",
        isActive: true,
      }
    );

    await batch.commit();
  });
}

module.exports = {
  IDS,
  seedTestData,
};