const {getStorage} = require("firebase-admin/storage");
const {getApp} = require("firebase-admin/app");
const crypto = require("node:crypto");
const sharp = require("sharp");
const {HttpsError} = require("firebase-functions/v2/https");

const MAX_PHOTO_BYTES = 5 * 1024 * 1024;
const MAX_IMAGE_DIMENSION = 6000;
const MAX_IMAGE_PIXELS = 24000000;
const OUTPUT_IMAGE_DIMENSION = 1600;

/**
 * Validates and normalizes a patient photo.
 * @param {string} photoBase64 Encoded photo.
 * @return {Promise<Buffer>} Normalized JPEG image.
 */
async function normalizePatientPhoto(photoBase64) {
  const maxEncodedLength = Math.ceil(MAX_PHOTO_BYTES / 3) * 4;

  if (
    typeof photoBase64 !== "string" ||
    photoBase64.length === 0 ||
    photoBase64.length > maxEncodedLength ||
    !/^[A-Za-z0-9+/]+={0,2}$/.test(photoBase64) ||
    photoBase64.length % 4 !== 0
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid patient photo data.",
    );
  }

  const bytes = Buffer.from(photoBase64, "base64");

  if (
    bytes.length === 0 ||
    bytes.length > MAX_PHOTO_BYTES ||
    bytes.toString("base64") !== photoBase64
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid patient photo size or encoding.",
    );
  }

  const isJpeg = bytes.subarray(0, 3)
      .equals(Buffer.from("ffd8ff", "hex"));

  const isPng = bytes.subarray(0, 8)
      .equals(Buffer.from("89504e470d0a1a0a", "hex"));

  const isWebp =
    bytes.toString("ascii", 0, 4) === "RIFF" &&
    bytes.toString("ascii", 8, 12) === "WEBP";

  if (!isJpeg && !isPng && !isWebp) {
    throw new HttpsError(
        "invalid-argument",
        "Unsupported image format.",
    );
  }

  // Reject animated PNG files.
  if (isPng) {
    let offset = 8;

    while (offset + 12 <= bytes.length) {
      const length = bytes.readUInt32BE(offset);
      const type = bytes.toString("ascii", offset + 4, offset + 8);

      if (offset + length + 12 > bytes.length) {
        throw new HttpsError(
            "invalid-argument",
            "Invalid PNG image.",
        );
      }

      if (type === "acTL") {
        throw new HttpsError(
            "invalid-argument",
            "Animated images are not allowed.",
        );
      }

      offset += length + 12;
    }
  }

  try {
    const image = sharp(bytes, {
      limitInputPixels: MAX_IMAGE_PIXELS,
      failOn: "warning",
    });

    const metadata = await image.metadata();

    if (!["jpeg", "png", "webp"].includes(metadata.format)) {
      throw new HttpsError(
          "invalid-argument",
          "Unsupported image format.",
      );
    }

    const {width, height, pages} = metadata;

    if (
      !width ||
      !height ||
      width <= 0 ||
      height <= 0 ||
      width > MAX_IMAGE_DIMENSION ||
      height > MAX_IMAGE_DIMENSION ||
      width * height > MAX_IMAGE_PIXELS
    ) {
      throw new HttpsError(
          "invalid-argument",
          "Invalid image dimensions.",
      );
    }

    if ((pages || 1) !== 1) {
      throw new HttpsError(
          "invalid-argument",
          "Animated images are not allowed.",
      );
    }

    const output = await image
        .rotate()
        .resize({
          width: OUTPUT_IMAGE_DIMENSION,
          height: OUTPUT_IMAGE_DIMENSION,
          fit: "inside",
          withoutEnlargement: true,
        })
        .flatten({background: "#ffffff"})
        .jpeg({quality: 85})
        .toBuffer();

    if (output.length === 0 || output.length > MAX_PHOTO_BYTES) {
      throw new HttpsError(
          "invalid-argument",
          "Invalid processed image.",
      );
    }

    return output;
  } catch (error) {
    if (error instanceof HttpsError) {
      throw error;
    }

    throw new HttpsError(
        "invalid-argument",
        "Invalid or corrupted patient photo.",
    );
  }
}
/**
 * Normalizes and uploads a private patient photo.
 * Must only be called after authorization checks.
 * @param {string} patientId Patient document ID.
 * @param {string} photoBase64 Encoded image.
 * @return {Promise<Object>} Uploaded photo and cleanup function.
 */
async function uploadPatientPhoto(patientId, photoBase64) {
  if (
    typeof patientId !== "string" ||
    !patientId.trim() ||
    patientId.includes("/")
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid patient ID.",
    );
  }

  const isEmulator = process.env.FUNCTIONS_EMULATOR === "true";

  const projectId = getApp().options.projectId ||
    process.env.GCLOUD_PROJECT;

  let bucketName;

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

    bucketName = "demo-memoreye.appspot.com";
  } else {
    if (
      projectId !== "memoreye-a2047" ||
      process.env.FIREBASE_STORAGE_EMULATOR_HOST
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Unexpected Firebase environment.",
      );
    }

    bucketName = "memoreye-a2047.firebasestorage.app";
  }

  const normalizedPhoto = await normalizePatientPhoto(photoBase64);

  const photoId = crypto.randomUUID();

  const photoPath =
    `patients/${patientId}/profile/${photoId}.jpg`;

  const bucket = getStorage().bucket(bucketName);
  const file = bucket.file(photoPath);
  const discard = async () => {
    try {
      await file.delete({ignoreNotFound: true});
    } catch (error) {
      console.error("Patient photo cleanup failed.", {
        photoPath: photoPath,
        code: error.code,
      });
    }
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
      throw new Error("Uploaded image verification failed.");
    }

    return {
      path: photoPath,
      discard: discard,
    };
  } catch (_) {
    await discard();

    throw new HttpsError(
        "internal",
        "Patient photo upload failed.",
    );
  }
}
/**
 * Deletes a superseded patient profile photo.
 * @param {string} patientId Patient ID.
 * @param {string} photoPath Old photo path.
 * @return {Promise<boolean>} Whether cleanup completed.
 */
async function removeOldPatientPhoto(patientId, photoPath) {
  const prefix = `patients/${patientId}/profile/`;

  const validFileName =
    /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}\.jpg$/;

  if (
    typeof patientId !== "string" ||
    !patientId.trim() ||
    patientId.includes("/") ||
    [".", ".."].includes(patientId) ||
    typeof photoPath !== "string" ||
    !photoPath.startsWith(prefix) ||
    !validFileName.test(photoPath.slice(prefix.length))
  ) {
    return false;
  }

  const isEmulator = process.env.FUNCTIONS_EMULATOR === "true";

  const projectId = getApp().options.projectId ||
    process.env.GCLOUD_PROJECT;

  if (
    (isEmulator && (
      projectId !== "demo-memoreye" ||
      !process.env.FIREBASE_STORAGE_EMULATOR_HOST
    )) ||
    (!isEmulator && (
      projectId !== "memoreye-a2047" ||
      process.env.FIREBASE_STORAGE_EMULATOR_HOST
    ))
  ) {
    return false;
  }

  const bucketName = isEmulator ?
    "demo-memoreye.appspot.com" :
    "memoreye-a2047.firebasestorage.app";

  try {
    await getStorage()
        .bucket(bucketName)
        .file(photoPath)
        .delete({ignoreNotFound: true});

    return true;
  } catch (error) {
    console.error("Old patient photo cleanup failed.", {
      photoPath: photoPath,
      code: error.code,
    });

    return false;
  }
}
module.exports = {
  normalizePatientPhoto,
  uploadPatientPhoto,
  removeOldPatientPhoto,
};
