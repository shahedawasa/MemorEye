const {onCall, HttpsError} =
  require("firebase-functions/v2/https");

const {getFirestore} = require("firebase-admin/firestore");
const {getStorage} = require("firebase-admin/storage");
const {getApp} = require("firebase-admin/app");

const MAX_PHOTO_BYTES = 5 * 1024 * 1024;

const getPatientProfilePhoto = onCall({
  memory: "512MiB",
  maxInstances: 3,
  concurrency: 5,
  timeoutSeconds: 30,
}, async (request) => {
  const isEmulator = process.env.FUNCTIONS_EMULATOR === "true";

  const projectId = getApp().options.projectId ||
    process.env.GCLOUD_PROJECT;

  if (
    (isEmulator && (
      projectId !== "demo-memoreye" ||
      !process.env.FIRESTORE_EMULATOR_HOST ||
      !process.env.FIREBASE_STORAGE_EMULATOR_HOST
    )) ||
    (!isEmulator && (
      projectId !== "memoreye-a2047" ||
      process.env.FIRESTORE_EMULATOR_HOST ||
      process.env.FIREBASE_STORAGE_EMULATOR_HOST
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

  const uid = request.auth.uid;
  const {patientId} = request.data || {};

  if (
    typeof patientId !== "string" ||
    !patientId.trim() ||
    patientId.includes("/") ||
    [".", ".."].includes(patientId)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid patient ID.",
    );
  }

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
        "Patient photo access denied.",
    );
  }

  const patientRef = db.collection("patients").doc(patientId);

  const membershipRef = patientRef
      .collection(user.role === "caregiver" ?
        "caregiverAssignments" : "familyMembers")
      .doc(uid);

  const profileRef = patientRef
      .collection("sharedData")
      .doc("profile");

  const snapshots = await db.getAll(
      patientRef,
      membershipRef,
      profileRef,
  );

  const patient = snapshots[0].data();
  const membership = snapshots[1].data();
  const profile = snapshots[2].data();

  if (
    !patient ||
    patient.isActive !== true ||
    !membership ||
    membership.isActive !== true
  ) {
    throw new HttpsError(
        "permission-denied",
        "Patient photo access denied.",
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
membership.permissions.viewPatientProfile === true;

  if (!isCaregiver && !isFamilyMember) {
    throw new HttpsError(
        "permission-denied",
        "Patient photo access denied.",
    );
  }

  const photoPath = profile ? profile.profilePhotoPath : null;

  if (photoPath == null && patient.profilePhotoPath == null) {
    return {photoBase64: null};
  }

  const prefix = `patients/${patientId}/profile/`;

  const validFileName =
    /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}\.jpg$/;

  if (
    typeof photoPath !== "string" ||
    photoPath !== patient.profilePhotoPath ||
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
      size > MAX_PHOTO_BYTES
    ) {
      throw new Error("Invalid stored image.");
    }

    const [bytes] = await file.download();

    if (bytes.length !== size) {
      throw new Error("Invalid downloaded image.");
    }

    return {
      photoBase64: bytes.toString("base64"),
    };
  } catch (_) {
    throw new HttpsError(
        "internal",
        "Patient photo could not be retrieved.",
    );
  }
});

module.exports = {
  getPatientProfilePhoto,
};
