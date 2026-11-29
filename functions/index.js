const {setGlobalOptions} = require("firebase-functions/v2");
const {onRequest, onCall, HttpsError} =
  require("firebase-functions/v2/https");
const {initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {getFirestore, FieldValue} =
  require("firebase-admin/firestore");
const crypto = require("node:crypto");

initializeApp();

setGlobalOptions({maxInstances: 10});

exports.healthCheck = onRequest((req, res) => {
  res.status(200).json({
    status: "ok",
    service: "MemorEye Backend",
  });
});

exports.registrationHealthCheck = onCall(() => {
  if (process.env.FUNCTIONS_EMULATOR !== "true") {
    throw new HttpsError("failed-precondition", "Local testing only.");
  }

  return {
    authInitialized: Boolean(getAuth()),
    firestoreInitialized: Boolean(getFirestore()),
  };
});

exports.registerPrimaryCaregiver = onCall(async (request) => {
  if (process.env.FUNCTIONS_EMULATOR !== "true") {
    throw new HttpsError("failed-precondition", "Local testing only.");
  }

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const {fullName, phoneE164, deviceId, activationCode} =
    request.data || {};

  if (
    typeof fullName !== "string" ||
    !fullName.trim() ||
    typeof phoneE164 !== "string" ||
    !/^\+[1-9]\d{6,14}$/.test(phoneE164) ||
    typeof deviceId !== "string" ||
    !deviceId.trim() ||
    typeof activationCode !== "string" ||
    !/^[a-f0-9]{32}$/.test(activationCode)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid registration data.",
    );
  }
  const db = getFirestore();
  const uid = request.auth.uid;
  const email = request.auth.token.email;

  if (!email) {
    throw new HttpsError(
        "failed-precondition",
        "An email account is required.",
    );
  }

  const userRef = db.collection("users").doc(uid);
  const patientRef = db.collection("patients").doc();
  const deviceRef = db.collection("devices").doc(deviceId);
  const credentialRef =
    db.collection("deviceCredentials").doc(deviceId);

  const assignmentRef = patientRef
      .collection("caregiverAssignments")
      .doc(uid);

  const submittedHash = crypto.createHash("sha256")
      .update(activationCode)
      .digest("hex");

  await db.runTransaction(async (transaction) => {
    const user = await transaction.get(userRef);
    const device = await transaction.get(deviceRef);
    const credential = await transaction.get(credentialRef);

    if (user.exists) {
      throw new HttpsError(
          "already-exists",
          "User is already registered.",
      );
    }

    if (!device.exists) {
      throw new HttpsError(
          "not-found",
          "Device not found.",
      );
    }

    if (
      device.data().isActive !== true ||
      device.data().registrationStatus !== "unregistered" ||
      device.data().patientId !== null
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Device is not available for registration.",
      );
    }

    if (
      !credential.exists ||
      credential.data().usedAt !== null ||
      credential.data().activationCodeHash !== submittedHash
    ) {
      throw new HttpsError(
          "permission-denied",
          "Invalid or used activation code.",
      );
    }

    const timestamp = FieldValue.serverTimestamp();

    transaction.create(userRef, {
      fullName: fullName.trim(),
      email: email,
      phoneE164: phoneE164,
      role: "caregiver",
      patientId: patientRef.id,
      isActive: true,
      profileCompleted: false,
      createdAt: timestamp,
      updatedAt: timestamp,
    });

    transaction.create(patientRef, {
      fullName: "",
      primaryCaregiverUid: uid,
      isActive: true,
      createdAt: timestamp,
      updatedAt: timestamp,
    });

    transaction.create(assignmentRef, {
      caregiverId: uid,
      role: "primary",
      relationshipToPatient: null,
      isActive: true,
      createdAt: timestamp,
      updatedAt: timestamp,
    });

    transaction.update(deviceRef, {
      patientId: patientRef.id,
      registrationStatus: "registered",
      registeredByUid: uid,
      registeredAt: timestamp,
      updatedAt: timestamp,
    });

    transaction.update(credentialRef, {
      usedAt: timestamp,
      usedByUid: uid,
    });
  });

  return {
    success: true,
    uid: uid,
    patientId: patientRef.id,
    deviceId: deviceId,
    profileCompleted: false,
    nextStep: "completePatientProfile",
  };
});
