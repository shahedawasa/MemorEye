process.env.FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080";

const {initializeApp} = require("firebase-admin/app");
const {getFirestore, FieldValue} = require("firebase-admin/firestore");

initializeApp({
  projectId: "demo-memoreye",
});

const db = getFirestore();

/**
 * Creates missing shared data documents for existing patients.
 * @return {Promise<void>}
 */
async function backfillSharedData() {
  const patients = await db.collection("patients").get();

  let processed = 0;
  let skipped = 0;
  let created = 0;

  for (const patientDoc of patients.docs) {
    const result = await db.runTransaction(async (transaction) => {
      const patient = await transaction.get(patientDoc.ref);
      const data = patient.data();

      if (
        !patient.exists ||
        data.isActive !== true ||
        typeof data.primaryCaregiverUid !== "string" ||
        !data.primaryCaregiverUid ||
        data.primaryCaregiverUid.includes("/")
      ) {
        return {skipped: true, created: 0};
      }

      const userRef = db.collection("users")
          .doc(data.primaryCaregiverUid);

      const assignmentRef = patientDoc.ref
          .collection("caregiverAssignments")
          .doc(data.primaryCaregiverUid);

      const user = await transaction.get(userRef);
      const assignment = await transaction.get(assignmentRef);

      if (
        !user.exists ||
        user.data().isActive !== true ||
        user.data().role !== "caregiver" ||
        user.data().profileCompleted !== true ||
        user.data().patientId !== patientDoc.id ||
        !assignment.exists ||
        assignment.data().isActive !== true ||
        assignment.data().role !== "primary" ||
        assignment.data().caregiverId !== data.primaryCaregiverUid
      ) {
        return {skipped: true, created: 0};
      }

      const sharedRef = patientDoc.ref.collection("sharedData");

      const profileRef = sharedRef.doc("profile");
      const personalInfoRef = sharedRef.doc("personalInfo");
      const locationRef = sharedRef.doc("location");

      const profile = await transaction.get(profileRef);
      const personalInfo = await transaction.get(personalInfoRef);
      const location = await transaction.get(locationRef);

      const timestamp = FieldValue.serverTimestamp();

      let documentsCreated = 0;

      if (!profile.exists) {
        transaction.create(profileRef, {
          fullName: data.fullName || null,
          profilePhotoPath: data.profilePhotoPath || null,
          updatedAt: timestamp,
        });

        documentsCreated++;
      }

      if (!personalInfo.exists) {
        transaction.create(personalInfoRef, {
          dateOfBirth: data.dateOfBirth || null,
          gender: data.gender || null,
          nationality: data.nationality || null,
          maritalStatus: data.maritalStatus || null,
          address: data.address || null,
          alzheimerStage: data.alzheimerStage || null,
          preferredLanguage: data.preferredLanguage || null,
          emergencyContact: data.emergencyContact || null,
          updatedAt: timestamp,
        });

        documentsCreated++;
      }

      if (!location.exists) {
        transaction.create(locationRef, {
          latitude: typeof data.latitude === "number" ?
      data.latitude : null,
          longitude: typeof data.longitude === "number" ?
      data.longitude : null,
          locationSource: data.locationSource || "unknown",
          locationUpdatedAt: data.locationUpdatedAt || null,
          updatedAt: timestamp,
        });

        documentsCreated++;
      }

      return {
        skipped: false,
        created: documentsCreated,
      };
    });

    if (result.skipped) {
      skipped++;
    } else {
      processed++;
      created += result.created;
    }
  }

  console.log("Shared Data Backfill Completed");
  console.log(`Total patients: ${patients.size}`);
  console.log(`Processed patients: ${processed}`);
  console.log(`Skipped patients: ${skipped}`);
  console.log(`Created documents: ${created}`);
}

backfillSharedData().catch((error) => {
  console.error("Backfill failed:", error.code || "unknown");
  process.exitCode = 1;
});
