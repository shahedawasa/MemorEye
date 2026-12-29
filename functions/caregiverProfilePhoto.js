const {getApp} = require("firebase-admin/app");
const {getStorage} = require("firebase-admin/storage");
const {HttpsError} = require("firebase-functions/v2/https");
const crypto = require("node:crypto");

const {normalizePatientPhoto} = require("./patientPhoto");

/**
 * Returns the authorized environment's storage bucket.
 * @return {Object} Firebase Storage bucket.
 */
function getProfileBucket() {
  const projectId = getApp().options.projectId ||
    process.env.GCLOUD_PROJECT;

  const isEmulator = process.env.FUNCTIONS_EMULATOR === "true";

  if (isEmulator) {
    if (
      projectId !== "demo-memoreye" ||
      !process.env.FIREBASE_STORAGE_EMULATOR_HOST
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Storage emulator is not configured.",
      );
    }

    return getStorage().bucket("demo-memoreye.appspot.com");
  }

  if (
    projectId !== "memoreye-a2047" ||
    process.env.FIREBASE_STORAGE_EMULATOR_HOST
  ) {
    throw new HttpsError(
        "failed-precondition",
        "Unexpected Firebase environment.",
    );
  }

  return getStorage().bucket(
      "memoreye-a2047.firebasestorage.app",
  );
}

/**
 * Validates a caregiver's private photo path.
 * @param {string} uid Account ID.
 * @param {string} photoPath Storage path.
 * @return {Object} Storage file.
 */
function getCaregiverPhotoFile(uid, photoPath) {
  if (
    typeof uid !== "string" ||
    !uid.trim() ||
    uid.includes("/")
  ) {
    throw new HttpsError("invalid-argument", "Invalid account ID.");
  }

  const prefix = `users/${uid}/profile/`;

  if (
    typeof photoPath !== "string" ||
    !photoPath.startsWith(prefix)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid profile photo path.",
    );
  }

  const fileName = photoPath.slice(prefix.length);
  const pattern =
    /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}\.jpg$/;

  if (!pattern.test(fileName)) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid profile photo file.",
    );
  }

  return getProfileBucket().file(photoPath);
}

/**
 * Removes a superseded caregiver photo.
 * @param {string} uid Account ID.
 * @param {string} photoPath Storage path.
 * @return {Promise<boolean>} Cleanup result.
 */
async function removeCaregiverPhoto(uid, photoPath) {
  try {
    const file = getCaregiverPhotoFile(uid, photoPath);

    await file.delete({ignoreNotFound: true});

    return true;
  } catch (error) {
    console.error("Caregiver photo cleanup failed.", {
      code: error.code,
    });

    return false;
  }
}

/**
 * Normalizes and uploads a private caregiver photo.
 * @param {string} uid Account ID.
 * @param {string} photoBase64 Encoded image.
 * @return {Promise<Object>} Uploaded photo and cleanup function.
 */
async function uploadCaregiverPhoto(uid, photoBase64) {
  const photoId = crypto.randomUUID();
  const photoPath = `users/${uid}/profile/${photoId}.jpg`;
  const file = getCaregiverPhotoFile(uid, photoPath);

  const normalizedPhoto = await normalizePatientPhoto(photoBase64);

  const discard = async () => {
    return removeCaregiverPhoto(uid, photoPath);
  };

  try {
    await file.save(normalizedPhoto, {
      resumable: false,
      metadata: {
        contentType: "image/jpeg",
        cacheControl: "private, no-store",
      },
    });

    const [metadata] = await file.getMetadata();

    if (
      metadata.contentType !== "image/jpeg" ||
      Number(metadata.size) !== normalizedPhoto.length
    ) {
      throw new Error("Photo verification failed.");
    }

    return {
      path: photoPath,
      discard: discard,
    };
  } catch (_) {
    await discard();

    throw new HttpsError(
        "internal",
        "Caregiver photo upload failed.",
    );
  }
}

module.exports = {
  getCaregiverPhotoFile,
  uploadCaregiverPhoto,
  removeCaregiverPhoto,
};
