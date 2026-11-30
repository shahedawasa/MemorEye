const {setGlobalOptions} = require("firebase-functions/v2");
const {onRequest, onCall, HttpsError} =
  require("firebase-functions/v2/https");
const {initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {getFirestore, FieldValue, Timestamp} =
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

exports.completePatientProfile = onCall(async (request) => {
  if (process.env.FUNCTIONS_EMULATOR !== "true") {
    throw new HttpsError(
        "failed-precondition",
        "Local testing only.",
    );
  }

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const {
    fullName,
    dateOfBirth,
    gender,
    nationality,
    maritalStatus,
    address,
    alzheimerStage,
    preferredLanguage,
    relationshipToPatient,
    emergencyContact,
  } = request.data || {};

  const requiredFields = [
    fullName,
    dateOfBirth,
    gender,
    address,
    alzheimerStage,
    preferredLanguage,
    relationshipToPatient,
  ];

  if (requiredFields.some((value) =>
    typeof value !== "string" || !value.trim(),
  )) {
    throw new HttpsError(
        "invalid-argument",
        "Required patient information is missing.",
    );
  }

  if (
    !emergencyContact ||
    typeof emergencyContact.name !== "string" ||
    !emergencyContact.name.trim() ||
    typeof emergencyContact.phone !== "string" ||
    !/^\+[1-9]\d{6,14}$/.test(emergencyContact.phone) ||
    typeof emergencyContact.relationship !== "string" ||
    !emergencyContact.relationship.trim()
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid emergency contact information.",
    );
  }

  if ([nationality, maritalStatus].some((value) =>
    value != null && typeof value !== "string",
  )) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid optional information.",
    );
  }

  const allowedGenders = ["male", "female"];
  const allowedStages = ["mild", "moderate", "severe"];
  const allowedLanguages = ["ar", "en"];
  const allowedMaritalStatuses = [
    "single",
    "married",
    "divorced",
    "widowed",
  ];

  if (
    !allowedGenders.includes(gender) ||
  !allowedStages.includes(alzheimerStage) ||
  !allowedLanguages.includes(preferredLanguage) ||
  (maritalStatus != null &&
    maritalStatus.trim() !== "" &&
    !allowedMaritalStatuses.includes(maritalStatus))
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid patient profile values.",
    );
  }
  const textLimits = [
    [fullName, 150],
    [nationality, 100],
    [address, 500],
    [relationshipToPatient, 100],
    [emergencyContact.name, 150],
    [emergencyContact.relationship, 100],
  ];

  if (textLimits.some(([value, maxLength]) =>
    typeof value === "string" && value.length > maxLength,
  )) {
    throw new HttpsError(
        "invalid-argument",
        "Patient information exceeds allowed length.",
    );
  }
  const birthDate = new Date(dateOfBirth);

  if (
    !/^\d{4}-\d{2}-\d{2}$/.test(dateOfBirth) ||
    Number.isNaN(birthDate.getTime()) ||
    birthDate.toISOString().slice(0, 10) !== dateOfBirth ||
    birthDate > new Date()
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid date of birth.",
    );
  }

  const db = getFirestore();
  const uid = request.auth.uid;
  const userRef = db.collection("users").doc(uid);

  const patientId = await db.runTransaction(async (transaction) => {
    const user = await transaction.get(userRef);

    if (!user.exists) {
      throw new HttpsError(
          "permission-denied",
          "User profile not found.",
      );
    }

    const userData = user.data();

    if (
      userData.role !== "caregiver" ||
      userData.isActive !== true ||
      typeof userData.patientId !== "string" ||
      !userData.patientId.trim()
    ) {
      throw new HttpsError(
          "permission-denied",
          "Invalid caregiver account.",
      );
    }

    if (userData.profileCompleted !== false) {
      throw new HttpsError(
          "failed-precondition",
          "Patient profile is not pending completion.",
      );
    }

    const patientRef = db.collection("patients")
        .doc(userData.patientId);

    const assignmentRef = patientRef
        .collection("caregiverAssignments")
        .doc(uid);

    const patient = await transaction.get(patientRef);
    const assignment = await transaction.get(assignmentRef);

    if (
      !patient.exists ||
      patient.data().isActive !== true ||
      patient.data().primaryCaregiverUid !== uid ||
      !assignment.exists ||
      assignment.data().caregiverId !== uid ||
      assignment.data().role !== "primary" ||
      assignment.data().isActive !== true
    ) {
      throw new HttpsError(
          "permission-denied",
          "Patient access is not authorized.",
      );
    }

    const timestamp = FieldValue.serverTimestamp();

    transaction.update(patientRef, {
      fullName: fullName.trim(),
      dateOfBirth: Timestamp.fromDate(birthDate),
      gender: gender.trim(),
      nationality: nationality ? nationality.trim() : null,
      maritalStatus: maritalStatus ? maritalStatus.trim() : null,
      address: address.trim(),
      alzheimerStage: alzheimerStage.trim(),
      preferredLanguage: preferredLanguage.trim(),
      emergencyContact: {
        name: emergencyContact.name.trim(),
        phone: emergencyContact.phone,
        relationship: emergencyContact.relationship.trim(),
      },
      updatedAt: timestamp,
    });

    transaction.update(assignmentRef, {
      relationshipToPatient: relationshipToPatient.trim(),
      updatedAt: timestamp,
    });

    transaction.update(userRef, {
      profileCompleted: true,
      updatedAt: timestamp,
    });

    return patientRef.id;
  });

  return {
    success: true,
    patientId: patientId,
    profileCompleted: true,
    nextStep: "home",
  };
});
