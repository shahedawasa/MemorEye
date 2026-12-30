const {getApp} = require("firebase-admin/app");
const {getStorage} = require("firebase-admin/storage");
const {HttpsError} = require("firebase-functions/v2/https");

const MAX_DURATION_SECONDS = 60;
const MAX_SAMPLE_RATE = 48000;
const MAX_AUDIO_BYTES =
  44 + MAX_DURATION_SECONDS * MAX_SAMPLE_RATE * 2;

/**
 * Validates a canonical mono PCM WAV recording.
 * @param {string} audioBase64 Encoded recording.
 * @return {Object} Audio bytes and duration.
 */
function validateVoiceNoteAudio(audioBase64) {
  if (
    typeof audioBase64 !== "string" ||
    !audioBase64 ||
    audioBase64.length > Math.ceil(MAX_AUDIO_BYTES / 3) * 4
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid audio size.",
    );
  }

  const buffer = Buffer.from(audioBase64, "base64");

  if (
    buffer.toString("base64") !== audioBase64 ||
    buffer.length <= 44 ||
    buffer.length > MAX_AUDIO_BYTES
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid audio encoding.",
    );
  }

  if (
    buffer.toString("ascii", 0, 4) !== "RIFF" ||
    buffer.toString("ascii", 8, 12) !== "WAVE" ||
    buffer.toString("ascii", 12, 16) !== "fmt " ||
    buffer.toString("ascii", 36, 40) !== "data" ||
    buffer.readUInt32LE(4) !== buffer.length - 8 ||
    buffer.readUInt32LE(16) !== 16
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid WAV format.",
    );
  }

  const audioFormat = buffer.readUInt16LE(20);
  const channels = buffer.readUInt16LE(22);
  const sampleRate = buffer.readUInt32LE(24);
  const byteRate = buffer.readUInt32LE(28);
  const blockAlign = buffer.readUInt16LE(32);
  const bitsPerSample = buffer.readUInt16LE(34);
  const dataSize = buffer.readUInt32LE(40);

  if (
    audioFormat !== 1 ||
    channels !== 1 ||
    bitsPerSample !== 16 ||
    sampleRate < 8000 ||
    sampleRate > MAX_SAMPLE_RATE ||
    byteRate !== sampleRate * 2 ||
    blockAlign !== 2 ||
    dataSize !== buffer.length - 44 ||
    dataSize % 2 !== 0
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Unsupported audio format.",
    );
  }

  const durationMs = Math.ceil(
      dataSize / byteRate * 1000,
  );

  if (
    durationMs <= 0 ||
    durationMs > MAX_DURATION_SECONDS * 1000
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Recording must not exceed 60 seconds.",
    );
  }

  return {
    buffer: buffer,
    durationMs: durationMs,
    sampleRate: sampleRate,
  };
}

/**
 * Returns the authorized storage bucket.
 * @return {Object} Storage bucket.
 */
function getVoiceNoteBucket() {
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

module.exports = {
  validateVoiceNoteAudio,
  getVoiceNoteBucket,
  MAX_AUDIO_BYTES,
};
