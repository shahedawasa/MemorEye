const {onCall, HttpsError} =
  require("firebase-functions/v2/https");

const {getFirestore} = require("firebase-admin/firestore");
const {getStorage} = require("firebase-admin/storage");
const {getApp} = require("firebase-admin/app");

const getFamiliarPersonPhoto = onCall({
  memory: "512MiB",
  concurrency: 5,
  maxInstances: 3,
  timeoutSeconds: 30,
}, async (request) => {
  const isEmulator = process.env.FUNCTIONS_EMULATOR === "true";

  const projectId = getApp().options.projectId ||
    process.env.GCLOUD_PROJECT;

  if (
    (isEmulator && (
      projectId !== "demo-memoreye" ||
      !process.env.FIRESTORE_EMULATOR_HOST ||
      !process.env.FIREBASE_STORAGE_EMULATOR_HOST ||
      !process.env.FIREBASE_AUTH_EMULATOR_HOST
    )) ||
    (!isEmulator && (
      projectId !== "memoreye-a2047" ||
      process.env.FIRESTORE_EMULATOR_HOST ||
      process.env.FIREBASE_STORAGE_EMULATOR_HOST ||
      process.env.FIREBASE_AUTH_EMULATOR_HOST
    ))
  ) {
    throw new HttpsError(
        "failed-precondition",
        "Unexpected Firebase environment.",
    );
  }

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const {
    patientId,
    personId,
    photoIndex = 0,
  } = request.data || {};

  if (
    typeof patientId !== "string" ||
    !patientId.trim() ||
    patientId.includes("/") ||
    [".", ".."].includes(patientId) ||
    typeof personId !== "string" ||
    !/^[A-Za-z0-9]{20}$/.test(personId) ||
    !Number.isInteger(photoIndex) ||
    photoIndex < 0 ||
    photoIndex > 2
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid photo request.",
    );
  }

  const uid = request.auth.uid;
  const db = getFirestore();

  const user = (
    await db.collection("users").doc(uid).get()
  ).data();

  if (
    !user ||
    user.isActive !== true ||
    user.patientId !== patientId ||
    !["caregiver", "family"].includes(user.role)
  ) {
    throw new HttpsError(
        "permission-denied",
        "Familiar person photo access denied.",
    );
  }

  const patientRef = db.collection("patients").doc(patientId);

  const membershipRef = patientRef
      .collection(user.role === "caregiver" ?
        "caregiverAssignments" : "familyMembers")
      .doc(uid);

  const personRef = patientRef
      .collection("familiarPersons")
      .doc(personId);

  const snapshots = await db.getAll(
      patientRef,
      membershipRef,
      personRef,
  );

  const patient = snapshots[0].data();
  const membership = snapshots[1].data();
  const person = snapshots[2].data();

  if (
    !patient ||
    patient.isActive !== true ||
    !membership ||
    membership.isActive !== true ||
    !person ||
    person.isActive !== true
  ) {
    throw new HttpsError(
        "permission-denied",
        "Familiar person photo access denied.",
    );
  }

  const isCaregiver =
    user.role === "caregiver" &&
    user.profileCompleted === true &&
    patient.primaryCaregiverUid === uid &&
    membership.caregiverId === uid &&
    membership.role === "primary";

  const isFamilyMember =
    user.role === "family" &&
    membership.userId === uid &&
    membership.permissions &&
    membership.permissions.viewPeople === true;

  if (!isCaregiver && !isFamilyMember) {
    throw new HttpsError(
        "permission-denied",
        "Familiar person photo access denied.",
    );
  }

  const photoPaths = person.photoPaths;

  if (!photoPaths || photoPaths.length === 0) {
    return {photoBase64: null};
  }

  if (
    person.photoStorageConsentAttested !== true ||
    person.consentStatus === "revoked"
  ) {
    throw new HttpsError(
        "permission-denied",
        "Photo consent is unavailable.",
    );
  }

  if (!Array.isArray(photoPaths) || photoPaths.length > 3) {
    throw new HttpsError(
        "failed-precondition",
        "Invalid stored photo references.",
    );
  }

  if (photoIndex >= photoPaths.length) {
    return {photoBase64: null};
  }

  const photoPath = photoPaths[photoIndex];

  const prefix =
    `patients/${patientId}/familiarPersons/${personId}/`;

  const validFileName =
    /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}\.jpg$/;

  if (
    typeof photoPath !== "string" ||
    !photoPath.startsWith(prefix) ||
    !validFileName.test(photoPath.slice(prefix.length))
  ) {
    throw new HttpsError(
        "failed-precondition",
        "Invalid stored photo reference.",
    );
  }

  const bucketName = isEmulator ?
    "demo-memoreye.appspot.com" :
    "memoreye-a2047.firebasestorage.app";

  const file = getStorage().bucket(bucketName).file(photoPath);

  try {
    const [metadata] = await file.getMetadata();

    const size = Number(metadata.size);

    if (
      metadata.contentType !== "image/jpeg" ||
      !Number.isInteger(size) ||
      size <= 0 ||
      size > 5 * 1024 * 1024
    ) {
      throw new Error("Invalid stored photo.");
    }

    const [bytes] = await file.download();

    if (bytes.length !== size) {
      throw new Error("Invalid downloaded photo.");
    }

    return {
      photoBase64: bytes.toString("base64"),
    };
  } catch (_) {
    throw new HttpsError(
        "internal",
        "Unable to retrieve familiar person photo.",
    );
  }
});

module.exports = {
  getFamiliarPersonPhoto,
};
