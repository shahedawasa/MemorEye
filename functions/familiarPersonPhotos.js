const {getStorage} = require("firebase-admin/storage");
const {getApp} = require("firebase-admin/app");
const {HttpsError} = require("firebase-functions/v2/https");
const crypto = require("node:crypto");

const {normalizePatientPhoto} = require("./patientPhoto");

/**
 * Validates and uploads familiar person photos.
 * Must only be called after authorization.
 * @param {string} patientId Patient ID.
 * @param {string} personId Familiar person ID.
 * @param {Array<string>} photoBase64List Encoded photos.
 * @return {Promise<Object>} Uploaded paths and cleanup function.
 */
async function uploadFamiliarPersonPhotos(
    patientId,
    personId,
    photoBase64List,
) {
  if (
    typeof patientId !== "string" ||
    !patientId.trim() ||
    patientId.includes("/") ||
    [".", ".."].includes(patientId) ||
    typeof personId !== "string" ||
    !/^[A-Za-z0-9]{20}$/.test(personId)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid patient or person ID.",
    );
  }

  if (
    !Array.isArray(photoBase64List) ||
    photoBase64List.length < 1 ||
    photoBase64List.length > 3
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Select between one and three photos.",
    );
  }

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

  const normalizedPhotos = [];
  const imageHashes = new Set();

  // Validate every photo before uploading any file.
  for (const encodedPhoto of photoBase64List) {
    const normalized = await normalizePatientPhoto(encodedPhoto);

    const hash = crypto.createHash("sha256")
        .update(normalized)
        .digest("hex");

    if (imageHashes.has(hash)) {
      throw new HttpsError(
          "invalid-argument",
          "Duplicate photos are not allowed.",
      );
    }

    imageHashes.add(hash);
    normalizedPhotos.push(normalized);
  }

  const bucketName = isEmulator ?
    "demo-memoreye.appspot.com" :
    "memoreye-a2047.firebasestorage.app";

  const bucket = getStorage().bucket(bucketName);

  const photoPaths = [];
  const createdFiles = [];

  const discard = async () => {
    for (const file of createdFiles) {
      try {
        await file.delete({ignoreNotFound: true});
      } catch (error) {
        console.error("Familiar person photo cleanup failed.", {
          photoPath: file.name,
          code: error.code,
        });
      }
    }
  };

  try {
    for (const normalized of normalizedPhotos) {
      const photoId = crypto.randomUUID();

      const photoPath =
        `patients/${patientId}/familiarPersons/${personId}/${photoId}.jpg`;

      const file = bucket.file(photoPath);

      createdFiles.push(file);

      await file.save(normalized, {
        resumable: false,
        metadata: {
          contentType: "image/jpeg",
          cacheControl: "private, no-store",
        },
      });

      const [metadata] = await file.getMetadata();

      if (
        metadata.contentType !== "image/jpeg" ||
        Number(metadata.size) !== normalized.length
      ) {
        throw new Error("Uploaded photo verification failed.");
      }

      photoPaths.push(photoPath);
    }

    return {
      photoPaths: photoPaths,
      discard: discard,
    };
  } catch (_) {
    await discard();

    throw new HttpsError(
        "internal",
        "Familiar person photo upload failed.",
    );
  }
}
/**
 * Removes superseded familiar person photos.
 * Must only be called after a confirmed database update.
 * @param {string} patientId Patient ID.
 * @param {string} personId Familiar person ID.
 * @param {Array<string>} photoPaths Old photo paths.
* @return {Promise<boolean>} Whether cleanup completed.
 */
async function removeSupersededFamiliarPhotos(
    patientId,
    personId,
    photoPaths,
) {
  if (
    typeof patientId !== "string" ||
    !patientId.trim() ||
    patientId.includes("/") ||
    [".", ".."].includes(patientId) ||
    typeof personId !== "string" ||
    !/^[A-Za-z0-9]{20}$/.test(personId) ||
    !Array.isArray(photoPaths) ||
    photoPaths.length > 3
  ) {
    throw new Error("Invalid photo cleanup request.");
  }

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
    throw new Error("Unexpected Firebase environment.");
  }

  const bucketName = isEmulator ?
    "demo-memoreye.appspot.com" :
    "memoreye-a2047.firebasestorage.app";

  const bucket = getStorage().bucket(bucketName);

  const prefix =
    `patients/${patientId}/familiarPersons/${personId}/`;

  const validFileName =
    /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}\.jpg$/;

  let cleanupComplete = true;
  for (const photoPath of new Set(photoPaths)) {
    if (
      typeof photoPath !== "string" ||
      !photoPath.startsWith(prefix) ||
      !validFileName.test(photoPath.slice(prefix.length))
    ) {
      cleanupComplete = false;
      console.warn("Invalid old familiar photo path skipped.");
      continue;
    }

    try {
      await bucket.file(photoPath).delete({
        ignoreNotFound: true,
      });
    } catch (error) {
      cleanupComplete = false;

      console.error("Old familiar photo cleanup failed.", {
        photoPath: photoPath,
        code: error.code,
      });
    }
  }
  return cleanupComplete;
}
module.exports = {
  uploadFamiliarPersonPhotos,
  removeSupersededFamiliarPhotos,
};
