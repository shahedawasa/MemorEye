const {setGlobalOptions} = require("firebase-functions/v2");
const {onRequest, onCall, HttpsError} =
  require("firebase-functions/v2/https");
const {initializeApp, getApp} = require("firebase-admin/app");
const {onDocumentCreated} =
  require("firebase-functions/v2/firestore");

const {getMessaging} =
  require("firebase-admin/messaging");
const {
  validateVoiceNoteAudio,
  getVoiceNoteBucket,
  MAX_AUDIO_BYTES,
} = require("./voiceNoteAudio");
const {
  getCaregiverPhotoFile,
  uploadCaregiverPhoto,
  removeCaregiverPhoto,
} = require("./caregiverProfilePhoto");
const {
  uploadPatientPhoto,
  removeOldPatientPhoto,
} = require("./patientPhoto");
const {getPatientProfilePhoto} =
  require("./patientPhotoAccess");
const {getAuth} = require("firebase-admin/auth");
const {
  uploadFamiliarPersonPhotos,
  removeSupersededFamiliarPhotos,
} = require("./familiarPersonPhotos");
const {getFirestore, FieldValue, Timestamp} =
  require("firebase-admin/firestore");
const crypto = require("node:crypto");
const {getFamiliarPersonPhoto} =
  require("./familiarPersonPhotoAccess");

initializeApp();

setGlobalOptions({maxInstances: 10});
exports.getPatientProfilePhoto = getPatientProfilePhoto;
exports.getFamiliarPersonPhoto = getFamiliarPersonPhoto;

exports.healthCheck = onRequest((req, res) => {
  res.status(200).json({
    status: "ok",
    service: "MemorEye Backend",
  });
});

exports.registrationHealthCheck = onCall(() => {
  return {
    authInitialized: Boolean(getAuth()),
    firestoreInitialized: Boolean(getFirestore()),
  };
});

exports.registerPrimaryCaregiver = onCall(async (request) => {
  const isEmulator = process.env.FUNCTIONS_EMULATOR === "true";

  const projectId = getApp().options.projectId ||
  process.env.GCLOUD_PROJECT;

  if (
    (isEmulator && (
      projectId !== "demo-memoreye" ||
    !process.env.FIRESTORE_EMULATOR_HOST ||
    !process.env.FIREBASE_AUTH_EMULATOR_HOST
    )) ||
  (!isEmulator && (
    projectId !== "memoreye-a2047" ||
    process.env.FIRESTORE_EMULATOR_HOST ||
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

  const {fullName, phoneE164, deviceId, activationCode} =
    request.data || {};

  if (
    typeof fullName !== "string" ||
  !fullName.trim() ||
  fullName.trim().length > 150 ||
  typeof phoneE164 !== "string" ||
  !/^\+[1-9]\d{6,14}$/.test(phoneE164) ||
  typeof deviceId !== "string" ||
  !/^[A-Za-z0-9_-]{1,64}$/.test(deviceId) ||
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

  if (request.auth.token.email_verified !== true) {
    throw new HttpsError(
        "failed-precondition",
        "Please verify your email address first.",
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

exports.completePatientProfile = onCall({
  memory: "1GiB",
  concurrency: 1,
  maxInstances: 3,
  timeoutSeconds: 120,
}, async (request) => {
  const isEmulator = process.env.FUNCTIONS_EMULATOR === "true";

  const projectId = getApp().options.projectId ||
    process.env.GCLOUD_PROJECT;

  if (
    (isEmulator && (
      projectId !== "demo-memoreye" ||
      !process.env.FIRESTORE_EMULATOR_HOST
    )) ||
    (!isEmulator && (
      projectId !== "memoreye-a2047" ||
      process.env.FIRESTORE_EMULATOR_HOST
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
    photoBase64,
  } = request.data || {};

  if (!isEmulator &&
    (typeof photoBase64 !== "string" || !photoBase64)) {
    throw new HttpsError(
        "invalid-argument",
        "Patient photo is required.",
    );
  }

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
  const pendingUser = (await userRef.get()).data();

  if (
    !pendingUser ||
  pendingUser.role !== "caregiver" ||
  pendingUser.isActive !== true ||
  pendingUser.profileCompleted !== false ||
  typeof pendingUser.patientId !== "string" ||
  !pendingUser.patientId.trim() ||
  pendingUser.patientId.includes("/")
  ) {
    throw new HttpsError(
        "permission-denied",
        "Invalid caregiver account.",
    );
  }

  const expectedPatientId = pendingUser.patientId;

  const pendingPatientRef = db.collection("patients")
      .doc(expectedPatientId);

  const pendingAssignmentRef = pendingPatientRef
      .collection("caregiverAssignments")
      .doc(uid);

  const [pendingPatient, pendingAssignment] = await db.getAll(
      pendingPatientRef,
      pendingAssignmentRef,
  );

  if (
    !pendingPatient.exists ||
  pendingPatient.data().isActive !== true ||
  pendingPatient.data().primaryCaregiverUid !== uid ||
  !pendingAssignment.exists ||
  pendingAssignment.data().caregiverId !== uid ||
  pendingAssignment.data().role !== "primary" ||
  pendingAssignment.data().isActive !== true
  ) {
    throw new HttpsError(
        "permission-denied",
        "Patient access is not authorized.",
    );
  }

  const uploadedPhoto = isEmulator && photoBase64 == null ?
  null :
  await uploadPatientPhoto(expectedPatientId, photoBase64);

  const profilePhotoPath = uploadedPhoto ?
  uploadedPhoto.path : null;
  let commitMayHaveStarted = false;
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

    if (
      userData.profileCompleted !== false ||
  userData.patientId !== expectedPatientId
    ) {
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
    const sharedDataRef = patientRef.collection("sharedData");
    const existingLocation = await transaction.get(
        sharedDataRef.doc("location"),
    );
    if (!existingLocation.exists) {
      transaction.set(sharedDataRef.doc("location"), {
        latitude: null,
        longitude: null,
        locationSource: "unknown",
        locationUpdatedAt: null,
        updatedAt: timestamp,
      });
    }

    transaction.set(sharedDataRef.doc("profile"), {
      fullName: fullName.trim(),
      profilePhotoPath: profilePhotoPath,
      updatedAt: timestamp,
    });

    transaction.set(sharedDataRef.doc("personalInfo"), {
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


    transaction.update(patientRef, {
      profilePhotoPath: profilePhotoPath,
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

    commitMayHaveStarted = true;

    return patientRef.id;
  }).catch(async (error) => {
    if (uploadedPhoto && !commitMayHaveStarted) {
      await uploadedPhoto.discard();
    } else if (uploadedPhoto) {
      console.warn("Patient photo requires reconciliation.", {
        photoPath: uploadedPhoto.path,
      });
    }

    throw error;
  });

  return {
    success: true,
    patientId: patientId,
    profileCompleted: true,
    nextStep: "home",
  };
});

const familyPermissionKeys = [
  "viewPatientProfile",
  "viewPeople",
  "viewLocation",
  "voiceNotes",
  "viewAlerts",
  "viewPatientInfo",
  "sendEmergency",
];
/**
 * Validates and normalizes family member permissions.
 * @param {Object} permissions The requested permissions.
 * @return {Object} The normalized family permissions.
 */
function normalizeFamilyPermissions(permissions) {
  if (
    !permissions ||
    typeof permissions !== "object" ||
    Array.isArray(permissions)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid family permissions.",
    );
  }

  for (const key of Object.keys(permissions)) {
    if (
      !familyPermissionKeys.includes(key) ||
      typeof permissions[key] !== "boolean"
    ) {
      throw new HttpsError(
          "invalid-argument",
          "Invalid permission value.",
      );
    }
  }

  return {
    viewPatientProfile: permissions.viewPatientProfile === true,
    viewPeople: permissions.viewPeople === true,
    viewLocation: permissions.viewLocation === true,
    voiceNotes: permissions.voiceNotes === true,
    viewAlerts: permissions.viewAlerts === true,
    viewPatientInfo: permissions.viewPatientInfo === true,
    sendEmergency: true,
    editPatientProfile: false,
    manageDevice: false,
    manageFamily: false,
  };
}
/**
 * Verifies the Firebase environment for account operations.
 */
function requireAccountEnvironment() {
  const isEmulator = process.env.FUNCTIONS_EMULATOR === "true";

  const projectId = getApp().options.projectId ||
    process.env.GCLOUD_PROJECT;

  if (
    (isEmulator && (
      projectId !== "demo-memoreye" ||
      !process.env.FIRESTORE_EMULATOR_HOST ||
      !process.env.FIREBASE_AUTH_EMULATOR_HOST
    )) ||
    (!isEmulator && (
      projectId !== "memoreye-a2047" ||
      process.env.FIRESTORE_EMULATOR_HOST ||
      process.env.FIREBASE_AUTH_EMULATOR_HOST
    ))
  ) {
    throw new HttpsError(
        "failed-precondition",
        "Unexpected Firebase environment.",
    );
  }
}
exports.createFamilyInvitation = onCall(async (request) => {
  requireAccountEnvironment();

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const {
    invitedEmail,
    relationshipToPatient,
    permissions,
  } = request.data || {};

  if (
    typeof invitedEmail !== "string" ||
    invitedEmail.length > 254 ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(invitedEmail.trim()) ||
    typeof relationshipToPatient !== "string" ||
    !relationshipToPatient.trim() ||
    relationshipToPatient.length > 100
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid invitation data.",
    );
  }

  const normalizedEmail = invitedEmail.trim().toLowerCase();
  const normalizedPermissions =
    normalizeFamilyPermissions(permissions);

  const db = getFirestore();
  const uid = request.auth.uid;
  const userRef = db.collection("users").doc(uid);

  const invitationRef = db.collection("familyInvitations").doc();

  const invitationCode = crypto.randomBytes(16).toString("hex");

  const invitationCodeHash = crypto.createHash("sha256")
      .update(invitationCode)
      .digest("hex");

  const expiresAt = Timestamp.fromMillis(
      Date.now() + 24 * 60 * 60 * 1000,
  );

  await db.runTransaction(async (transaction) => {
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
      userData.profileCompleted !== true ||
      typeof userData.patientId !== "string" ||
      !userData.patientId.trim() ||
      userData.patientId.includes("/")
    ) {
      throw new HttpsError(
          "permission-denied",
          "Only the primary caregiver can create invitations.",
      );
    }

    if (
      typeof userData.email === "string" &&
      userData.email.trim().toLowerCase() === normalizedEmail
    ) {
      throw new HttpsError(
          "invalid-argument",
          "You cannot invite yourself.",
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

    transaction.create(invitationRef, {
      patientId: patientRef.id,
      createdByUid: uid,
      invitedEmail: normalizedEmail,
      invitationCodeHash: invitationCodeHash,
      relationshipToPatient: relationshipToPatient.trim(),
      permissions: normalizedPermissions,
      status: "pending",
      createdAt: FieldValue.serverTimestamp(),
      expiresAt: expiresAt,
      usedAt: null,
      usedByUid: null,
    });
  });

  return {
    success: true,
    invitationId: invitationRef.id,
    invitationCode: invitationCode,
    expiresAt: expiresAt.toDate().toISOString(),
  };
});

exports.registerFamilyMember = onCall(async (request) => {
  requireAccountEnvironment();

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const {
    fullName,
    phoneE164,
    invitationCode,
  } = request.data || {};

  if (
    typeof fullName !== "string" ||
    !fullName.trim() ||
    fullName.trim().length > 150 ||
    typeof phoneE164 !== "string" ||
    !/^\+[1-9]\d{6,14}$/.test(phoneE164.trim()) ||
    typeof invitationCode !== "string" ||
    !/^[a-f0-9]{32}$/.test(invitationCode.trim())
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid family registration data.",
    );
  }

  const uid = request.auth.uid;
  const email = request.auth.token.email;

  if (typeof email !== "string" || !email.trim()) {
    throw new HttpsError(
        "failed-precondition",
        "An email account is required.",
    );
  }
  if (request.auth.token.email_verified !== true) {
    throw new HttpsError(
        "failed-precondition",
        "Please verify your email address first.",
    );
  }
  const normalizedEmail = email.trim().toLowerCase();

  const invitationCodeHash = crypto
      .createHash("sha256")
      .update(invitationCode.trim())
      .digest("hex");

  const db = getFirestore();

  const userRef = db.collection("users").doc(uid);

  const invitationQuery = db
      .collection("familyInvitations")
      .where("invitationCodeHash", "==", invitationCodeHash)
      .limit(2);

  const result = await db.runTransaction(async (transaction) => {
    const userSnapshot = await transaction.get(userRef);

    if (userSnapshot.exists) {
      throw new HttpsError(
          "already-exists",
          "User is already registered.",
      );
    }

    const invitations = await transaction.get(invitationQuery);

    if (invitations.size !== 1) {
      throw new HttpsError(
          "permission-denied",
          "Invalid invitation code.",
      );
    }

    const invitationSnapshot = invitations.docs[0];
    const invitation = invitationSnapshot.data();

    if (
      invitation.status !== "pending" ||
      invitation.usedAt !== null ||
      invitation.usedByUid !== null
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Invitation is no longer available.",
      );
    }

    if (
      !(invitation.expiresAt instanceof Timestamp) ||
      invitation.expiresAt.toMillis() <= Date.now()
    ) {
      throw new HttpsError(
          "deadline-exceeded",
          "Invitation has expired.",
      );
    }

    if (invitation.invitedEmail !== normalizedEmail) {
      throw new HttpsError(
          "permission-denied",
          "Invitation email does not match.",
      );
    }

    const patientId = invitation.patientId;
    const caregiverUid = invitation.createdByUid;

    if (
      typeof patientId !== "string" ||
      !patientId ||
      patientId.includes("/") ||
      typeof caregiverUid !== "string" ||
      !caregiverUid ||
      caregiverUid.includes("/") ||
      caregiverUid === uid
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Invalid invitation assignment.",
      );
    }

    const patientRef = db.collection("patients").doc(patientId);

    const caregiverRef = db.collection("users").doc(caregiverUid);

    const assignmentRef = patientRef
        .collection("caregiverAssignments")
        .doc(caregiverUid);

    const familyMemberRef = patientRef
        .collection("familyMembers")
        .doc(uid);

    const patientSnapshot = await transaction.get(patientRef);
    const caregiverSnapshot = await transaction.get(caregiverRef);
    const assignmentSnapshot = await transaction.get(assignmentRef);
    const familySnapshot = await transaction.get(familyMemberRef);

    if (
      !patientSnapshot.exists ||
      patientSnapshot.data().isActive !== true ||
      patientSnapshot.data().primaryCaregiverUid !== caregiverUid
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Patient is unavailable.",
      );
    }

    if (
      !caregiverSnapshot.exists ||
      caregiverSnapshot.data().isActive !== true ||
      caregiverSnapshot.data().role !== "caregiver" ||
      caregiverSnapshot.data().patientId !== patientId ||
      caregiverSnapshot.data().profileCompleted !== true
    ) {
      throw new HttpsError(
          "permission-denied",
          "Caregiver is no longer authorized.",
      );
    }

    if (
      !assignmentSnapshot.exists ||
      assignmentSnapshot.data().isActive !== true ||
      assignmentSnapshot.data().role !== "primary" ||
      assignmentSnapshot.data().caregiverId !== caregiverUid
    ) {
      throw new HttpsError(
          "permission-denied",
          "Invalid caregiver assignment.",
      );
    }

    if (familySnapshot.exists) {
      throw new HttpsError(
          "already-exists",
          "Family membership already exists.",
      );
    }

    if (
      !invitation.permissions ||
  typeof invitation.permissions !== "object" ||
  Array.isArray(invitation.permissions)
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Invalid invitation permissions.",
      );
    }

    const requestedPermissions = {};

    for (const key of familyPermissionKeys) {
      requestedPermissions[key] = invitation.permissions[key];
    }

    const permissions =
      normalizeFamilyPermissions(requestedPermissions);

    const relationship = invitation.relationshipToPatient;

    if (
      typeof relationship !== "string" ||
      !relationship.trim() ||
      relationship.trim().length > 100
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Invalid family relationship.",
      );
    }

    const timestamp = FieldValue.serverTimestamp();

    transaction.create(userRef, {
      fullName: fullName.trim(),
      email: normalizedEmail,
      phoneE164: phoneE164.trim(),
      role: "family",
      patientId: patientId,
      isActive: true,
      createdAt: timestamp,
      updatedAt: timestamp,
    });

    transaction.create(familyMemberRef, {
      userId: uid,
      fullName: fullName.trim(),
      email: normalizedEmail,
      relationshipToPatient: relationship.trim(),
      invitationId: invitationSnapshot.id,
      permissions: permissions,
      isActive: true,
      createdAt: timestamp,
      updatedAt: timestamp,
    });

    transaction.update(invitationSnapshot.ref, {
      status: "used",
      usedAt: timestamp,
      usedByUid: uid,
    });

    return {
      success: true,
      uid: uid,
      patientId: patientId,
      role: "family",
      nextStep: "home",
    };
  });

  return result;
});
/**
 * Verifies primary caregiver authorization.
 * @param {Object} transaction Firestore transaction.
 * @param {Object} db Firestore instance.
 * @param {string} uid Authenticated user ID.
 * @return {Promise<Object>} Authorized patient reference.
 */
async function requirePrimaryCaregiver(transaction, db, uid) {
  const userRef = db.collection("users").doc(uid);
  const userSnapshot = await transaction.get(userRef);

  if (!userSnapshot.exists) {
    throw new HttpsError(
        "permission-denied",
        "User profile not found.",
    );
  }

  const user = userSnapshot.data();

  if (
    user.role !== "caregiver" ||
    user.isActive !== true ||
    user.profileCompleted !== true ||
    typeof user.patientId !== "string" ||
    !user.patientId.trim() ||
    user.patientId.includes("/")
  ) {
    throw new HttpsError(
        "permission-denied",
        "Only the primary caregiver is authorized.",
    );
  }

  const patientRef = db.collection("patients")
      .doc(user.patientId);

  const assignmentRef = patientRef
      .collection("caregiverAssignments")
      .doc(uid);

  const patientSnapshot = await transaction.get(patientRef);
  const assignmentSnapshot = await transaction.get(assignmentRef);

  if (
    !patientSnapshot.exists ||
    patientSnapshot.data().isActive !== true ||
    patientSnapshot.data().primaryCaregiverUid !== uid ||
    !assignmentSnapshot.exists ||
    assignmentSnapshot.data().isActive !== true ||
    assignmentSnapshot.data().role !== "primary" ||
    assignmentSnapshot.data().caregiverId !== uid
  ) {
    throw new HttpsError(
        "permission-denied",
        "Patient access is not authorized.",
    );
  }

  return patientRef;
}
exports.createFamiliarPerson = onCall({
  memory: "1GiB",
  concurrency: 1,
  maxInstances: 3,
  timeoutSeconds: 180,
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
    fullName,
    relationshipType,
    gender,
    memoryCue,
    photoBase64List,
    photoConsentAttested,
  } = request.data || {};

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

  const requiredFields = [
    [fullName, 150],
    [relationshipType, 100],
    [memoryCue, 1000],
  ];

  if (requiredFields.some(([value, maxLength]) =>
    typeof value !== "string" ||
    !value.trim() ||
    value.length > maxLength,
  )) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid familiar person information.",
    );
  }

  if (!["male", "female"].includes(gender)) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid gender.",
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

  if (photoConsentAttested !== true) {
    throw new HttpsError(
        "failed-precondition",
        "Photo storage consent confirmation is required.",
    );
  }

  const db = getFirestore();
  const uid = request.auth.uid;

  // Verify access before processing and uploading photos.
  const alreadyCreated = await db.runTransaction(
      async (transaction) => {
        const patientRef = await requirePrimaryCaregiver(
            transaction, db, uid,
        );

        if (patientRef.id !== patientId) {
          throw new HttpsError(
              "permission-denied",
              "Patient access denied.",
          );
        }

        const personRef = patientRef
            .collection("familiarPersons")
            .doc(personId);

        const existing = await transaction.get(personRef);

        if (existing.exists) {
          const person = existing.data();

          if (
            person.createdByUid === uid &&
            person.isActive === true
          ) {
            return true;
          }

          throw new HttpsError(
              "already-exists",
              "Familiar person already exists.",
          );
        }

        return false;
      },
  );

  // Allow safe retry using the same person ID.
  if (alreadyCreated) {
    return {
      success: true,
      personId: personId,
      alreadyCreated: true,
    };
  }

  const uploaded = await uploadFamiliarPersonPhotos(
      patientId,
      personId,
      photoBase64List,
  );

  let commitMayHaveStarted = false;

  await db.runTransaction(async (transaction) => {
    const patientRef = await requirePrimaryCaregiver(
        transaction, db, uid,
    );

    if (patientRef.id !== patientId) {
      throw new HttpsError(
          "permission-denied",
          "Patient access denied.",
      );
    }

    const personRef = patientRef
        .collection("familiarPersons")
        .doc(personId);

    const existing = await transaction.get(personRef);

    if (existing.exists) {
      throw new HttpsError(
          "already-exists",
          "Familiar person already exists.",
      );
    }

    const timestamp = FieldValue.serverTimestamp();

    transaction.create(personRef, {
      fullName: fullName.trim(),
      relationshipType: relationshipType.trim(),
      gender: gender,
      memoryCue: memoryCue.trim(),
      photoPaths: uploaded.photoPaths,
      isActive: true,

      consentStatus: "pending",
      enrollmentStatus: "notEnrolled",

      photoStorageConsentAttested: true,
      photoStorageConsentAttestedByUid: uid,
      photoStorageConsentAttestedAt: timestamp,

      createdByUid: uid,
      createdAt: timestamp,
      updatedAt: timestamp,
    });

    commitMayHaveStarted = true;
  }).catch(async (error) => {
    if (!commitMayHaveStarted) {
      await uploaded.discard();
    } else {
      console.warn("Familiar photos require reconciliation.", {
        photoPaths: uploaded.photoPaths,
      });
    }

    throw error;
  });

  return {
    success: true,
    personId: personId,
    alreadyCreated: false,
  };
});
exports.updateFamiliarPerson = onCall({
  memory: "1GiB",
  maxInstances: 3,
  concurrency: 1,
  timeoutSeconds: 180,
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
    fullName,
    relationshipType,
    gender,
    memoryCue,
    expectedRevision,
    photoBase64List,
    photoConsentAttested,
  } = request.data || {};

  if (
    typeof patientId !== "string" ||
    !patientId.trim() ||
    patientId.includes("/") ||
    [".", ".."].includes(patientId) ||
    typeof personId !== "string" ||
    !/^[A-Za-z0-9]{20}$/.test(personId) ||
    !Number.isSafeInteger(expectedRevision) ||
    expectedRevision < 0 ||
    expectedRevision >= Number.MAX_SAFE_INTEGER
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid familiar person update request.",
    );
  }

  const requiredFields = [
    [fullName, 150],
    [relationshipType, 100],
    [memoryCue, 1000],
  ];

  if (requiredFields.some(([value, maxLength]) =>
    typeof value !== "string" ||
    !value.trim() ||
    value.length > maxLength,
  )) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid familiar person information.",
    );
  }

  if (!["male", "female"].includes(gender)) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid gender.",
    );
  }

  const replacePhotos = photoBase64List != null;

  if (replacePhotos) {
    if (
      !Array.isArray(photoBase64List) ||
      photoBase64List.length < 1 ||
      photoBase64List.length > 3
    ) {
      throw new HttpsError(
          "invalid-argument",
          "Select between one and three replacement photos.",
      );
    }

    if (photoConsentAttested !== true) {
      throw new HttpsError(
          "failed-precondition",
          "Photo storage consent confirmation is required.",
      );
    }
  }

  const db = getFirestore();
  const uid = request.auth.uid;

  const readAuthorizedPerson = async (transaction) => {
    const patientRef = await requirePrimaryCaregiver(
        transaction, db, uid,
    );

    if (patientRef.id !== patientId) {
      throw new HttpsError(
          "permission-denied",
          "Patient access denied.",
      );
    }

    const personRef = patientRef
        .collection("familiarPersons")
        .doc(personId);

    const snapshot = await transaction.get(personRef);

    if (!snapshot.exists || snapshot.data().isActive !== true) {
      throw new HttpsError(
          "not-found",
          "Familiar person is unavailable.",
      );
    }

    const person = snapshot.data();

    const revision = person.revision == null ?
      0 : person.revision;

    if (revision !== expectedRevision) {
      throw new HttpsError(
          "failed-precondition",
          "Person details changed. Refresh and try again.",
      );
    }

    if (replacePhotos && person.consentStatus === "revoked") {
      throw new HttpsError(
          "failed-precondition",
          "Consent must be reviewed before replacing photos.",
      );
    }

    return {personRef, person};
  };

  // Validate authorization and version before uploading.
  await db.runTransaction(readAuthorizedPerson);

  const uploaded = replacePhotos ?
    await uploadFamiliarPersonPhotos(
        patientId,
        personId,
        photoBase64List,
    ) : null;

  let commitMayHaveStarted = false;

  const oldPhotoPaths = await db.runTransaction(
      async (transaction) => {
        const {personRef, person} =
          await readAuthorizedPerson(transaction);

        const timestamp = FieldValue.serverTimestamp();

        const changes = {
          fullName: fullName.trim(),
          relationshipType: relationshipType.trim(),
          gender: gender,
          memoryCue: memoryCue.trim(),
          revision: expectedRevision + 1,
          updatedByUid: uid,
          updatedAt: timestamp,
        };

        if (uploaded) {
          changes.photoPaths = uploaded.photoPaths;

          changes.photoStorageConsentAttested = true;
          changes.photoStorageConsentAttestedAt = timestamp;
          changes.photoStorageConsentAttestedByUid = uid;

          changes.consentStatus = "pending";
          changes.enrollmentStatus = "notEnrolled";
        }

        transaction.update(personRef, changes);

        commitMayHaveStarted = true;

        return uploaded && Array.isArray(person.photoPaths) ?
          person.photoPaths : [];
      },
  ).catch(async (error) => {
    if (uploaded && !commitMayHaveStarted) {
      await uploaded.discard();
    } else if (uploaded) {
      console.warn("Replacement photos require reconciliation.", {
        photoPaths: uploaded.photoPaths,
      });
    }

    throw error;
  });

  // Delete old photos only after confirmed Firestore success.
  if (uploaded && oldPhotoPaths.length > 0) {
    try {
      await removeSupersededFamiliarPhotos(
          patientId,
          personId,
          oldPhotoPaths,
      );
    } catch (error) {
      console.warn("Old photo cleanup requires reconciliation.", {
        code: error.code || "unknown",
      });
    }
  }

  return {
    success: true,
    personId: personId,
    revision: expectedRevision + 1,
    photosReplaced: replacePhotos,
  };
});
exports.updateFamilyPermissions = onCall(async (request) => {
  requireAccountEnvironment();

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const {familyUid, permissions} = request.data || {};

  if (
    typeof familyUid !== "string" ||
    !familyUid.trim() ||
    familyUid.length > 128 ||
    familyUid.includes("/") ||
    familyUid === request.auth.uid
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid family member ID.",
    );
  }

  const normalizedPermissions =
    normalizeFamilyPermissions(permissions);

  const db = getFirestore();
  const uid = request.auth.uid;

  return db.runTransaction(async (transaction) => {
    const patientRef = await requirePrimaryCaregiver(
        transaction,
        db,
        uid,
    );

    const familyRef = patientRef
        .collection("familyMembers")
        .doc(familyUid);

    const familyUserRef = db.collection("users")
        .doc(familyUid);

    const familySnapshot = await transaction.get(familyRef);
    const userSnapshot = await transaction.get(familyUserRef);

    if (
      !familySnapshot.exists ||
      familySnapshot.data().userId !== familyUid ||
      familySnapshot.data().isActive !== true ||
      !userSnapshot.exists ||
      userSnapshot.data().role !== "family" ||
      userSnapshot.data().isActive !== true ||
      userSnapshot.data().patientId !== patientRef.id
    ) {
      throw new HttpsError(
          "permission-denied",
          "Family member is not authorized.",
      );
    }

    transaction.update(familyRef, {
      permissions: normalizedPermissions,
      updatedAt: FieldValue.serverTimestamp(),
      updatedByUid: uid,
    });

    return {
      success: true,
      familyUid: familyUid,
      patientId: patientRef.id,
      permissions: normalizedPermissions,
    };
  });
});
exports.removeFamilyMember = onCall(async (request) => {
  requireAccountEnvironment();

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const {familyUid} = request.data || {};

  if (
    typeof familyUid !== "string" ||
    !familyUid.trim() ||
    familyUid.length > 128 ||
    familyUid.includes("/") ||
    familyUid === request.auth.uid
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid family member ID.",
    );
  }

  const db = getFirestore();
  const uid = request.auth.uid;

  return db.runTransaction(async (transaction) => {
    const patientRef = await requirePrimaryCaregiver(
        transaction,
        db,
        uid,
    );

    const familyRef = patientRef
        .collection("familyMembers")
        .doc(familyUid);

    const familyUserRef = db.collection("users")
        .doc(familyUid);

    const familySnapshot = await transaction.get(familyRef);
    const userSnapshot = await transaction.get(familyUserRef);

    if (
      !familySnapshot.exists ||
      familySnapshot.data().userId !== familyUid ||
      !userSnapshot.exists ||
      userSnapshot.data().role !== "family" ||
      userSnapshot.data().patientId !== patientRef.id
    ) {
      throw new HttpsError(
          "permission-denied",
          "Family member is not authorized.",
      );
    }

    if (
      familySnapshot.data().isActive === false &&
      userSnapshot.data().isActive === false
    ) {
      return {
        success: true,
        familyUid: familyUid,
        alreadyRemoved: true,
      };
    }

    const timestamp = FieldValue.serverTimestamp();

    transaction.update(familyRef, {
      isActive: false,
      removedAt: timestamp,
      removedByUid: uid,
      updatedAt: timestamp,
    });

    transaction.update(familyUserRef, {
      isActive: false,
      updatedAt: timestamp,
    });

    return {
      success: true,
      familyUid: familyUid,
      patientId: patientRef.id,
      alreadyRemoved: false,
    };
  });
});
exports.revokeFamilyInvitation = onCall(async (request) => {
  requireAccountEnvironment();

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const {invitationId} = request.data || {};

  if (
    typeof invitationId !== "string" ||
    !/^[A-Za-z0-9]{20}$/.test(invitationId)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid invitation ID.",
    );
  }

  const db = getFirestore();
  const uid = request.auth.uid;

  return db.runTransaction(async (transaction) => {
    const patientRef = await requirePrimaryCaregiver(
        transaction,
        db,
        uid,
    );

    const invitationRef = db
        .collection("familyInvitations")
        .doc(invitationId);

    const invitationSnapshot =
      await transaction.get(invitationRef);

    if (
      !invitationSnapshot.exists ||
      invitationSnapshot.data().patientId !== patientRef.id ||
      invitationSnapshot.data().createdByUid !== uid
    ) {
      throw new HttpsError(
          "permission-denied",
          "Invitation is not authorized.",
      );
    }

    const invitation = invitationSnapshot.data();

    if (invitation.status === "revoked") {
      return {
        success: true,
        invitationId: invitationId,
        alreadyRevoked: true,
      };
    }

    if (
      invitation.status !== "pending" ||
      invitation.usedAt !== null ||
      invitation.usedByUid !== null
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Invitation cannot be revoked.",
      );
    }

    transaction.update(invitationRef, {
      status: "revoked",
      revokedAt: FieldValue.serverTimestamp(),
      revokedByUid: uid,
    });

    return {
      success: true,
      invitationId: invitationId,
      alreadyRevoked: false,
    };
  });
});
exports.updatePatientProfile = onCall(async (request) => {
  requireAccountEnvironment();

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
    emergencyContact,
  } = request.data || {};

  const requiredFields = [
    fullName,
    dateOfBirth,
    gender,
    address,
    alzheimerStage,
    preferredLanguage,
  ];

  if (requiredFields.some((value) =>
    typeof value !== "string" || !value.trim(),
  )) {
    throw new HttpsError(
        "invalid-argument",
        "Required patient information is missing.",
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

  const patientId = await db.runTransaction(async (transaction) => {
    const patientRef = await requirePrimaryCaregiver(
        transaction,
        db,
        uid,
    );

    const patient = await transaction.get(patientRef);
    const patientData = patient.data();
    const timestamp = FieldValue.serverTimestamp();

    const personalInfo = {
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
    };

    transaction.update(patientRef, {
      fullName: fullName.trim(),
      ...personalInfo,
    });

    const sharedRef = patientRef.collection("sharedData");

    transaction.set(sharedRef.doc("profile"), {
      fullName: fullName.trim(),
      profilePhotoPath: patientData.profilePhotoPath || null,
      updatedAt: timestamp,
    });

    transaction.set(
        sharedRef.doc("personalInfo"),
        personalInfo,
    );

    return patientRef.id;
  });

  return {
    success: true,
    patientId: patientId,
  };
});
exports.removeFamiliarPerson = onCall({
  memory: "512MiB",
  maxInstances: 3,
  timeoutSeconds: 120,
}, async (request) => {
  const {getApp} = require("firebase-admin/app");

  const isEmulator = process.env.FUNCTIONS_EMULATOR === "true";

  const projectId = getApp().options.projectId ||
    process.env.GCLOUD_PROJECT;

  if (
    (isEmulator && (
      projectId !== "demo-memoreye" ||
      !process.env.FIRESTORE_EMULATOR_HOST ||
      !process.env.FIREBASE_AUTH_EMULATOR_HOST ||
      !process.env.FIREBASE_STORAGE_EMULATOR_HOST
    )) ||
    (!isEmulator && (
      projectId !== "memoreye-a2047" ||
      process.env.FIRESTORE_EMULATOR_HOST ||
      process.env.FIREBASE_AUTH_EMULATOR_HOST ||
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

  const {
    patientId,
    personId,
    expectedRevision,
  } = request.data || {};

  if (
    typeof patientId !== "string" ||
    !patientId.trim() ||
    patientId.includes("/") ||
    [".", ".."].includes(patientId) ||
    typeof personId !== "string" ||
    !/^[A-Za-z0-9]{20}$/.test(personId) ||
    !Number.isSafeInteger(expectedRevision) ||
    expectedRevision < 0 ||
    expectedRevision >= Number.MAX_SAFE_INTEGER
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid removal request.",
    );
  }

  const db = getFirestore();
  const uid = request.auth.uid;

  const result = await db.runTransaction(async (transaction) => {
    const patientRef = await requirePrimaryCaregiver(
        transaction,
        db,
        uid,
    );

    if (patientRef.id !== patientId) {
      throw new HttpsError(
          "permission-denied",
          "Patient access is not authorized.",
      );
    }

    const personRef = patientRef
        .collection("familiarPersons")
        .doc(personId);

    const snapshot = await transaction.get(personRef);

    if (!snapshot.exists) {
      throw new HttpsError(
          "not-found",
          "Familiar person not found.",
      );
    }

    const person = snapshot.data();

    const revision = person.revision === undefined ?
      0 : person.revision;

    // Allow safe retries of the same removal operation.
    if (
      person.isActive === false &&
      person.removedAt &&
      person.removedByUid === uid &&
      revision === expectedRevision + 1
    ) {
      return {
        alreadyRemoved: true,
        revision: revision,
        photoPaths: person.photoCleanupPaths || [],
      };
    }

    if (
      person.isActive !== true ||
      revision !== expectedRevision
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Person information has changed. Please refresh.",
      );
    }

    const photoPaths = person.photoPaths === undefined ?
      [] : person.photoPaths;

    if (
      !Array.isArray(photoPaths) ||
      photoPaths.length > 3
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Invalid stored photo information.",
      );
    }

    const newRevision = revision + 1;

    // Replace personal information with a removal record.
    transaction.set(personRef, {
      isActive: false,
      revision: newRevision,
      enrollmentStatus: "notEnrolled",
      photoStorageConsentAttested: false,
      photoPaths: [],
      photoCleanupPaths: photoPaths,
      photoCleanupPending: photoPaths.length > 0,
      removedByUid: uid,
      removedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });

    return {
      alreadyRemoved: false,
      revision: newRevision,
      photoPaths: photoPaths,
    };
  });

  // Delete files only after the database transaction succeeds.
  let cleanupComplete = result.photoPaths.length === 0;

  if (!cleanupComplete) {
    try {
      cleanupComplete = await removeSupersededFamiliarPhotos(
          patientId,
          personId,
          result.photoPaths,
      );

      if (cleanupComplete) {
        const personRef = db.collection("patients")
            .doc(patientId)
            .collection("familiarPersons")
            .doc(personId);

        await db.runTransaction(async (transaction) => {
          const snapshot = await transaction.get(personRef);

          if (
            snapshot.exists &&
            snapshot.data().isActive === false &&
            snapshot.data().revision === result.revision
          ) {
            transaction.update(personRef, {
              photoCleanupPaths: [],
              photoCleanupPending: false,
              updatedAt: FieldValue.serverTimestamp(),
            });
          }
        });
      }
    } catch (error) {
      cleanupComplete = false;
      console.error("Familiar person cleanup failed.", {
        patientId: patientId,
        personId: personId,
        code: error.code,
      });
    }
  }

  return {
    success: true,
    alreadyRemoved: result.alreadyRemoved,
    revision: result.revision,
    cleanupComplete: cleanupComplete,
  };
});
exports.replacePatientProfilePhoto = onCall({
  memory: "1GiB",
  maxInstances: 3,
  concurrency: 1,
  timeoutSeconds: 180,
}, async (request) => {
  requireAccountEnvironment();

  const isEmulator = process.env.FUNCTIONS_EMULATOR === "true";

  if (
    (isEmulator && !process.env.FIREBASE_STORAGE_EMULATOR_HOST) ||
    (!isEmulator && process.env.FIREBASE_STORAGE_EMULATOR_HOST)
  ) {
    throw new HttpsError(
        "failed-precondition",
        "Unexpected Storage environment.",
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
    expectedPhotoPath,
    photoBase64,
  } = request.data || {};

  if (
    typeof patientId !== "string" ||
    !patientId.trim() ||
    patientId.includes("/") ||
    [".", ".."].includes(patientId) ||
    (expectedPhotoPath !== null &&
      (typeof expectedPhotoPath !== "string" ||
        expectedPhotoPath.length > 512)) ||
    typeof photoBase64 !== "string" ||
    !photoBase64
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid photo replacement request.",
    );
  }

  const db = getFirestore();
  const uid = request.auth.uid;

  const readAuthorizedPatient = async (transaction) => {
    const patientRef = await requirePrimaryCaregiver(
        transaction,
        db,
        uid,
    );

    if (patientRef.id !== patientId) {
      throw new HttpsError(
          "permission-denied",
          "Patient access is not authorized.",
      );
    }

    const patientSnapshot = await transaction.get(patientRef);

    const sharedProfileRef = patientRef
        .collection("sharedData")
        .doc("profile");

    const sharedSnapshot = await transaction.get(sharedProfileRef);

    const currentPhotoPath =
      patientSnapshot.data().profilePhotoPath || null;

    const sharedPhotoPath = sharedSnapshot.exists ?
      sharedSnapshot.data().profilePhotoPath || null : null;

    if (currentPhotoPath !== sharedPhotoPath) {
      throw new HttpsError(
          "failed-precondition",
          "Patient photo information is inconsistent.",
      );
    }

    if (currentPhotoPath !== expectedPhotoPath) {
      throw new HttpsError(
          "failed-precondition",
          "Patient photo has changed. Please refresh.",
      );
    }

    return {
      patientRef: patientRef,
      sharedProfileRef: sharedProfileRef,
      oldPhotoPath: currentPhotoPath,
      fullName: patientSnapshot.data().fullName,
    };
  };

  // Check authorization before uploading.
  const original = await db.runTransaction(
      readAuthorizedPatient,
  );

  const uploaded = await uploadPatientPhoto(
      patientId,
      photoBase64,
  );

  let commitMayHaveStarted = false;

  try {
    await db.runTransaction(async (transaction) => {
      // Recheck authorization and current photo.
      const current = await readAuthorizedPatient(transaction);

      const timestamp = FieldValue.serverTimestamp();

      commitMayHaveStarted = true;

      transaction.update(current.patientRef, {
        profilePhotoPath: uploaded.path,
        updatedAt: timestamp,
      });

      transaction.set(
          current.sharedProfileRef,
          {
            fullName: current.fullName,
            profilePhotoPath: uploaded.path,
            updatedAt: timestamp,
          },
          {merge: true},
      );
    });
  } catch (error) {
    if (!commitMayHaveStarted) {
      await uploaded.discard();
    } else {
      console.error("Patient photo commit requires reconciliation.", {
        patientId: patientId,
        photoPath: uploaded.path,
        code: error.code,
      });
    }

    throw error;
  }

  // Delete the old photo after confirmed database success.
  let cleanupComplete = true;

  if (original.oldPhotoPath) {
    cleanupComplete = await removeOldPatientPhoto(
        patientId,
        original.oldPhotoPath,
    );
  }

  if (!cleanupComplete) {
    console.warn("Previous patient photo cleanup pending.", {
      patientId: patientId,
      photoPath: original.oldPhotoPath,
    });
  }

  return {
    success: true,
    patientId: patientId,
    profilePhotoPath: uploaded.path,
    cleanupComplete: cleanupComplete,
  };
});
/**
 * Verifies an active caregiver or family account.
 * @param {Object} transaction Firestore transaction.
 * @param {string} uid Authenticated user ID.
 * @return {Promise<Object>} Authorized account context.
 */
async function requireOwnCaregiverProfile(transaction, uid) {
  const db = getFirestore();
  const userRef = db.collection("users").doc(uid);
  const userDoc = await transaction.get(userRef);

  if (!userDoc.exists || userDoc.data().isActive !== true) {
    throw new HttpsError("permission-denied", "Account is inactive.");
  }

  const userData = userDoc.data();
  const patientId = userData.patientId;

  if (
    typeof patientId !== "string" ||
    !patientId.trim() ||
    patientId.includes("/")
  ) {
    throw new HttpsError("failed-precondition", "Patient not linked.");
  }

  const patientRef = db.collection("patients").doc(patientId);
  const patientDoc = await transaction.get(patientRef);

  if (!patientDoc.exists || patientDoc.data().isActive !== true) {
    throw new HttpsError("permission-denied", "Patient is inactive.");
  }

  let membershipRef;
  let membershipData;

  if (userData.role === "caregiver") {
    membershipRef = patientRef
        .collection("caregiverAssignments")
        .doc(uid);

    const membershipDoc = await transaction.get(membershipRef);
    membershipData = membershipDoc.data();

    if (
      userData.profileCompleted !== true ||
      patientDoc.data().primaryCaregiverUid !== uid ||
      !membershipData ||
      membershipData.isActive !== true ||
      membershipData.caregiverId !== uid ||
      membershipData.role !== "primary"
    ) {
      throw new HttpsError("permission-denied", "Invalid assignment.");
    }
  } else if (userData.role === "family") {
    membershipRef = patientRef
        .collection("familyMembers")
        .doc(uid);

    const membershipDoc = await transaction.get(membershipRef);
    membershipData = membershipDoc.data();

    if (
      !membershipData ||
      membershipData.isActive !== true ||
      membershipData.userId !== uid
    ) {
      throw new HttpsError("permission-denied", "Invalid membership.");
    }
  } else {
    throw new HttpsError("permission-denied", "Invalid account role.");
  }

  return {
    userRef: userRef,
    userData: userData,
    membershipRef: membershipRef,
    membershipData: membershipData,
  };
}

exports.getMyCaregiverProfile = onCall(async (request) => {
  requireAccountEnvironment();

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const uid = request.auth.uid;

  return getFirestore().runTransaction(async (transaction) => {
    const {userData, membershipData} =
      await requireOwnCaregiverProfile(transaction, uid);

    return {
      success: true,
      uid: uid,
      fullName: userData.fullName || "",
      email: request.auth.token.email || "",
      emailVerified: request.auth.token.email_verified === true,
      phoneE164: userData.phoneE164 || "",
      role: userData.role === "caregiver" ? "primary" : "family",
      relationshipToPatient:
        membershipData.relationshipToPatient || "",
      dateOfBirth: userData.dateOfBirth || null,
      gender: userData.gender || null,
      address: userData.address || "",
      profilePhotoPath: userData.profilePhotoPath || null,
    };
  });
});
exports.updateMyCaregiverProfile = onCall(async (request) => {
  requireAccountEnvironment();

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const data = request.data;

  const allowedFields = [
    "fullName",
    "dateOfBirth",
    "gender",
    "address",
  ];

  if (
    !data ||
    typeof data !== "object" ||
    Array.isArray(data) ||
    Object.keys(data).length === 0 ||
    Object.keys(data).some((key) => !allowedFields.includes(key))
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid profile fields.",
    );
  }

  const updates = {};

  // Full name
  if (Object.hasOwn(data, "fullName")) {
    if (
      typeof data.fullName !== "string" ||
      !data.fullName.trim() ||
      data.fullName.trim().length > 150
    ) {
      throw new HttpsError(
          "invalid-argument",
          "Invalid full name.",
      );
    }

    updates.fullName = data.fullName.trim();
  }

  // Optional date of birth
  if (Object.hasOwn(data, "dateOfBirth")) {
    if (data.dateOfBirth === null) {
      updates.dateOfBirth = null;
    } else {
      const value = data.dateOfBirth;

      if (
        typeof value !== "string" ||
        !/^\d{4}-\d{2}-\d{2}$/.test(value)
      ) {
        throw new HttpsError(
            "invalid-argument",
            "Invalid date of birth.",
        );
      }

      const date = new Date(`${value}T00:00:00.000Z`);

      if (
        Number.isNaN(date.getTime()) ||
        date.toISOString().slice(0, 10) !== value ||
        value < "1920-01-01" ||
        value > new Date().toISOString().slice(0, 10)
      ) {
        throw new HttpsError(
            "invalid-argument",
            "Invalid date of birth.",
        );
      }

      updates.dateOfBirth = value;
    }
  }

  // Optional gender
  if (Object.hasOwn(data, "gender")) {
    if (
      data.gender !== null &&
      !["male", "female"].includes(data.gender)
    ) {
      throw new HttpsError(
          "invalid-argument",
          "Invalid gender.",
      );
    }

    updates.gender = data.gender;
  }

  // Optional address
  if (Object.hasOwn(data, "address")) {
    if (
      typeof data.address !== "string" ||
      data.address.trim().length > 500
    ) {
      throw new HttpsError(
          "invalid-argument",
          "Invalid address.",
      );
    }

    updates.address = data.address.trim();
  }

  const uid = request.auth.uid;
  const db = getFirestore();

  return db.runTransaction(async (transaction) => {
    const {
      userRef,
      userData,
      membershipRef,
    } = await requireOwnCaregiverProfile(transaction, uid);

    const timestamp = FieldValue.serverTimestamp();

    transaction.update(userRef, {
      ...updates,
      updatedAt: timestamp,
    });

    // Keep the family member's name synchronized.
    if (
      userData.role === "family" &&
      Object.hasOwn(updates, "fullName")
    ) {
      transaction.update(membershipRef, {
        fullName: updates.fullName,
        updatedAt: timestamp,
      });
    }

    return {
      success: true,
      uid: uid,
      fullName: updates.fullName || userData.fullName || "",
    };
  });
});
exports.getMyCaregiverPhoto = onCall(
    {memory: "512MiB"},
    async (request) => {
      requireAccountEnvironment();

      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "Authentication is required.",
        );
      }

      const uid = request.auth.uid;
      const db = getFirestore();

      const photoPath = await db.runTransaction(async (transaction) => {
        const {userData} =
          await requireOwnCaregiverProfile(transaction, uid);

        return userData.profilePhotoPath || null;
      });

      if (photoPath === null) {
        return {
          success: true,
          profilePhotoPath: null,
          photoBase64: null,
        };
      }

      const file = getCaregiverPhotoFile(uid, photoPath);
      const [metadata] = await file.getMetadata();

      if (
        metadata.contentType !== "image/jpeg" ||
        !Number.isFinite(Number(metadata.size)) ||
        Number(metadata.size) <= 0 ||
        Number(metadata.size) > 5 * 1024 * 1024
      ) {
        throw new HttpsError(
            "failed-precondition",
            "Invalid stored photo.",
        );
      }

      const [buffer] = await file.download();

      await db.runTransaction(async (transaction) => {
        const {userData} =
          await requireOwnCaregiverProfile(transaction, uid);

        if (userData.profilePhotoPath !== photoPath) {
          throw new HttpsError(
              "aborted",
              "Profile photo has changed.",
          );
        }
      });

      return {
        success: true,
        profilePhotoPath: photoPath,
        photoBase64: buffer.toString("base64"),
      };
    },
);
exports.replaceMyCaregiverPhoto = onCall(
    {
      memory: "1GiB",
      timeoutSeconds: 180,
      concurrency: 1,
      maxInstances: 3,
    },
    async (request) => {
      requireAccountEnvironment();

      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "Authentication is required.",
        );
      }

      const {
        photoBase64,
        expectedPhotoPath,
      } = request.data || {};

      if (
        typeof photoBase64 !== "string" ||
        !photoBase64 ||
        (
          expectedPhotoPath !== null &&
          typeof expectedPhotoPath !== "string"
        )
      ) {
        throw new HttpsError(
            "invalid-argument",
            "Invalid photo data.",
        );
      }

      const uid = request.auth.uid;
      const db = getFirestore();

      // Verify authorization before uploading.
      const oldPhotoPath = await db.runTransaction(
          async (transaction) => {
            const {userData} =
              await requireOwnCaregiverProfile(transaction, uid);

            const currentPath = userData.profilePhotoPath || null;

            if (currentPath !== expectedPhotoPath) {
              throw new HttpsError(
                  "aborted",
                  "Profile photo has changed. Refresh and retry.",
              );
            }

            if (currentPath !== null) {
              getCaregiverPhotoFile(uid, currentPath);
            }

            return currentPath;
          },
      );

      const uploaded = await uploadCaregiverPhoto(uid, photoBase64);

      let writeAttempted = false;

      try {
        await db.runTransaction(async (transaction) => {
          const {userRef, userData} =
            await requireOwnCaregiverProfile(transaction, uid);

          if ((userData.profilePhotoPath || null) !== oldPhotoPath) {
            throw new HttpsError(
                "aborted",
                "Profile photo has changed. Refresh and retry.",
            );
          }

          writeAttempted = true;

          transaction.update(userRef, {
            profilePhotoPath: uploaded.path,
            updatedAt: FieldValue.serverTimestamp(),
          });
        });
      } catch (error) {
        if (!writeAttempted) {
          await uploaded.discard();
        } else {
          console.error("Caregiver photo update requires review.", {
            uid: uid,
            photoPath: uploaded.path,
          });
        }

        throw error;
      }

      let cleanupComplete = true;

      if (oldPhotoPath !== null) {
        cleanupComplete = await removeCaregiverPhoto(
            uid,
            oldPhotoPath,
        );
      }

      return {
        success: true,
        profilePhotoPath: uploaded.path,
        cleanupComplete: cleanupComplete,
      };
    },
);
exports.removeMyCaregiverPhoto = onCall(async (request) => {
  requireAccountEnvironment();

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const {expectedPhotoPath} = request.data || {};

  if (
    expectedPhotoPath !== null &&
    typeof expectedPhotoPath !== "string"
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid photo path.",
    );
  }

  const uid = request.auth.uid;
  const db = getFirestore();

  const oldPhotoPath = await db.runTransaction(
      async (transaction) => {
        const {userRef, userData} =
          await requireOwnCaregiverProfile(transaction, uid);

        const currentPath = userData.profilePhotoPath || null;

        if (currentPath !== expectedPhotoPath) {
          throw new HttpsError(
              "aborted",
              "Profile photo has changed. Refresh and retry.",
          );
        }

        if (currentPath === null) {
          return null;
        }

        getCaregiverPhotoFile(uid, currentPath);

        transaction.update(userRef, {
          profilePhotoPath: null,
          updatedAt: FieldValue.serverTimestamp(),
        });

        return currentPath;
      },
  );

  let cleanupComplete = true;

  if (oldPhotoPath !== null) {
    cleanupComplete = await removeCaregiverPhoto(
        uid,
        oldPhotoPath,
    );
  }

  return {
    success: true,
    profilePhotoPath: null,
    cleanupComplete: cleanupComplete,
  };
});
/**
 * Verifies access to a patient's voice notes.
 * @param {Object} transaction Firestore transaction.
 * @param {string} uid Authenticated account ID.
 * @param {string} patientId Patient ID.
 * @return {Promise<Object>} Authorized account information.
 */
async function requireVoiceNotesAccess(transaction, uid, patientId) {
  const account =
    await requireOwnCaregiverProfile(transaction, uid);

  if (account.userData.patientId !== patientId) {
    throw new HttpsError(
        "permission-denied",
        "Patient access denied.",
    );
  }

  if (account.userData.role === "family") {
    const permissions = account.membershipData.permissions;

    if (!permissions || permissions.voiceNotes !== true) {
      throw new HttpsError(
          "permission-denied",
          "Voice notes permission is required.",
      );
    }
  }

  return account;
}
exports.createVoiceNote = onCall(
    {
      memory: "1GiB",
      timeoutSeconds: 180,
      concurrency: 1,
      maxInstances: 3,
    },
    async (request) => {
      requireAccountEnvironment();

      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "Authentication is required.",
        );
      }

      const uid = request.auth.uid;
      const data = request.data || {};

      const {patientId, type, expectedUid} = data;

      if (expectedUid !== uid) {
        throw new HttpsError(
            "permission-denied",
            "Account mismatch.",
        );
      }

      if (
        typeof patientId !== "string" ||
        !patientId.trim() ||
        patientId.includes("/") ||
        !["text", "recording"].includes(type)
      ) {
        throw new HttpsError(
            "invalid-argument",
            "Invalid voice note information.",
        );
      }

      const db = getFirestore();

      // Check authorization before processing audio.
      await db.runTransaction(async (transaction) => {
        await requireVoiceNotesAccess(
            transaction,
            uid,
            patientId,
        );
      });

      let text = null;
      let language = null;
      let durationMs = null;
      let sampleRate = null;
      let audioPath = null;
      let audioSizeBytes = null;
      let uploadedFile = null;

      const noteRef = db.collection("patients")
          .doc(patientId)
          .collection("voiceNotes")
          .doc();

      if (type === "text") {
        if (
          typeof data.text !== "string" ||
          !data.text.trim() ||
          data.text.trim().length > 1000 ||
          !["ar", "en"].includes(data.language)
        ) {
          throw new HttpsError(
              "invalid-argument",
              "Invalid text message.",
          );
        }

        text = data.text.trim();
        language = data.language;
      } else {
        const audio = validateVoiceNoteAudio(data.audioBase64);

        durationMs = audio.durationMs;
        sampleRate = audio.sampleRate;
        audioSizeBytes = audio.buffer.length;

        audioPath =
          `patients/${patientId}/voiceNotes/${noteRef.id}/audio.wav`;

        uploadedFile = getVoiceNoteBucket().file(audioPath);

        try {
          await uploadedFile.save(audio.buffer, {
            resumable: false,
            metadata: {
              contentType: "audio/wav",
              cacheControl: "private, no-store",
            },
          });

          const [metadata] = await uploadedFile.getMetadata();

          if (
            metadata.contentType !== "audio/wav" ||
            Number(metadata.size) !== audio.buffer.length
          ) {
            throw new Error("Audio upload verification failed.");
          }
        } catch (_) {
          try {
            await uploadedFile.delete({ignoreNotFound: true});
          } catch (error) {
            console.error("Failed audio upload cleanup.", {
              audioPath: audioPath,
              code: error.code,
            });
          }

          throw new HttpsError(
              "internal",
              "Unable to upload voice recording.",
          );
        }
      }

      let writeAttempted = false;

      try {
        await db.runTransaction(async (transaction) => {
          const account = await requireVoiceNotesAccess(
              transaction,
              uid,
              patientId,
          );

          writeAttempted = true;

          transaction.create(noteRef, {
            patientId: patientId,
            type: type,
            text: text,
            language: language,
            durationMs: durationMs,
            sampleRate: sampleRate,
            audioPath: audioPath,
            audioSizeBytes: audioSizeBytes,
            createdBy: uid,
            createdByName: account.userData.fullName || "User",
            createdAt: FieldValue.serverTimestamp(),
            isActive: true,
            status: "saved",
          });
        });
      } catch (error) {
        if (uploadedFile && !writeAttempted) {
          try {
            await uploadedFile.delete({ignoreNotFound: true});
          } catch (cleanupError) {
            console.error("Voice note cleanup failed.", {
              audioPath: audioPath,
              code: cleanupError.code,
            });
          }
        } else if (uploadedFile) {
          console.error("Voice note upload requires review.", {
            audioPath: audioPath,
            noteId: noteRef.id,
          });
        }

        throw error;
      }

      return {
        success: true,
        noteId: noteRef.id,
        type: type,
        status: "saved",
      };
    },
);
exports.getVoiceNoteAudio = onCall(
    {
      memory: "512MiB",
      timeoutSeconds: 120,
    },
    async (request) => {
      requireAccountEnvironment();

      if (!request.auth) {
        throw new HttpsError(
            "unauthenticated",
            "Authentication is required.",
        );
      }

      const uid = request.auth.uid;

      const {patientId, noteId, expectedUid} =
        request.data || {};

      if (expectedUid !== uid) {
        throw new HttpsError(
            "permission-denied",
            "Account mismatch.",
        );
      }

      if (
        typeof patientId !== "string" ||
        !patientId.trim() ||
        patientId.includes("/") ||
        typeof noteId !== "string" ||
        !/^[A-Za-z0-9]{20}$/.test(noteId)
      ) {
        throw new HttpsError(
            "invalid-argument",
            "Invalid voice note information.",
        );
      }

      const db = getFirestore();

      const noteRef = db.collection("patients")
          .doc(patientId)
          .collection("voiceNotes")
          .doc(noteId);

      const expectedPath =
        `patients/${patientId}/voiceNotes/${noteId}/audio.wav`;

      const note = await db.runTransaction(async (transaction) => {
        await requireVoiceNotesAccess(
            transaction,
            uid,
            patientId,
        );

        const snapshot = await transaction.get(noteRef);

        if (!snapshot.exists || snapshot.data().isActive !== true) {
          throw new HttpsError(
              "not-found",
              "Voice note not found.",
          );
        }

        const data = snapshot.data();

        if (
          data.patientId !== patientId ||
          data.type !== "recording" ||
          data.audioPath !== expectedPath
        ) {
          throw new HttpsError(
              "failed-precondition",
              "Invalid recording information.",
          );
        }

        return data;
      });

      const file = getVoiceNoteBucket().file(expectedPath);
      const [metadata] = await file.getMetadata();
      const size = Number(metadata.size);

      if (
        metadata.contentType !== "audio/wav" ||
        !Number.isFinite(size) ||
        size <= 44 ||
        size > MAX_AUDIO_BYTES ||
        size !== note.audioSizeBytes
      ) {
        throw new HttpsError(
            "failed-precondition",
            "Invalid stored recording.",
        );
      }

      const [buffer] = await file.download();

      if (buffer.length !== size) {
        throw new HttpsError(
            "failed-precondition",
            "Recording size mismatch.",
        );
      }

      // Recheck authorization before returning audio.
      await db.runTransaction(async (transaction) => {
        await requireVoiceNotesAccess(
            transaction,
            uid,
            patientId,
        );

        const latest = await transaction.get(noteRef);

        if (
          !latest.exists ||
          latest.data().isActive !== true ||
          latest.data().audioPath !== expectedPath
        ) {
          throw new HttpsError(
              "not-found",
              "Recording is no longer available.",
          );
        }
      });

      return {
        success: true,
        noteId: noteId,
        audioBase64: buffer.toString("base64"),
        contentType: "audio/wav",
        durationMs: note.durationMs,
      };
    },
);
exports.removeVoiceNote = onCall(async (request) => {
  requireAccountEnvironment();

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const uid = request.auth.uid;

  const {patientId, noteId, expectedUid} =
    request.data || {};

  if (expectedUid !== uid) {
    throw new HttpsError(
        "permission-denied",
        "Account mismatch.",
    );
  }

  if (
    typeof patientId !== "string" ||
    !patientId.trim() ||
    patientId.includes("/") ||
    typeof noteId !== "string" ||
    !/^[A-Za-z0-9]{20}$/.test(noteId)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid voice note information.",
    );
  }

  const db = getFirestore();

  const noteRef = db.collection("patients")
      .doc(patientId)
      .collection("voiceNotes")
      .doc(noteId);

  const expectedPath =
    `patients/${patientId}/voiceNotes/${noteId}/audio.wav`;

  const cleanupPath = await db.runTransaction(
      async (transaction) => {
        const account = await requireVoiceNotesAccess(
            transaction,
            uid,
            patientId,
        );

        const snapshot = await transaction.get(noteRef);

        if (!snapshot.exists) {
          throw new HttpsError(
              "not-found",
              "Voice note not found.",
          );
        }

        const note = snapshot.data();

        if (note.patientId !== patientId) {
          throw new HttpsError(
              "permission-denied",
              "Patient access denied.",
          );
        }

        if (
          account.userData.role !== "caregiver" &&
          note.createdBy !== uid
        ) {
          throw new HttpsError(
              "permission-denied",
              "You can only remove your own voice notes.",
          );
        }

        // Support safe cleanup retries.
        if (
          note.isActive === false &&
          note.status === "removed"
        ) {
          if (note.audioCleanupPending !== true) {
            return null;
          }

          if (note.audioCleanupPath !== expectedPath) {
            throw new HttpsError(
                "failed-precondition",
                "Invalid cleanup path.",
            );
          }

          return expectedPath;
        }

        if (note.isActive !== true) {
          throw new HttpsError(
              "failed-precondition",
              "Invalid voice note status.",
          );
        }

        let pathToRemove = null;

        if (note.type === "recording") {
          if (note.audioPath !== expectedPath) {
            throw new HttpsError(
                "failed-precondition",
                "Invalid recording path.",
            );
          }

          pathToRemove = expectedPath;
        } else if (
          note.type !== "text" ||
          note.audioPath !== null
        ) {
          throw new HttpsError(
              "failed-precondition",
              "Invalid voice note type.",
          );
        }

        // Replace the document without retaining its content.
        transaction.set(noteRef, {
          patientId: patientId,
          createdBy: note.createdBy,
          isActive: false,
          status: "removed",
          audioCleanupPath: pathToRemove,
          audioCleanupPending: pathToRemove !== null,
          removedBy: uid,
          removedAt: FieldValue.serverTimestamp(),
        });

        return pathToRemove;
      },
  );

  let cleanupComplete = true;

  if (cleanupPath !== null) {
    try {
      await getVoiceNoteBucket()
          .file(cleanupPath)
          .delete({ignoreNotFound: true});

      await db.runTransaction(async (transaction) => {
        const snapshot = await transaction.get(noteRef);
        const note = snapshot.data();

        if (
          note &&
          note.isActive === false &&
          note.status === "removed" &&
          note.audioCleanupPath === cleanupPath
        ) {
          transaction.update(noteRef, {
            audioCleanupPath: null,
            audioCleanupPending: false,
          });
        }
      });
    } catch (error) {
      cleanupComplete = false;

      console.error("Voice note cleanup failed.", {
        noteId: noteId,
        code: error.code,
      });
    }
  }

  return {
    success: true,
    noteId: noteId,
    cleanupComplete: cleanupComplete,
  };
});
/**
 * Validates an authenticated push installation request.
 * @param {Object} request Firebase callable request.
 * @return {Object} Validated user ID and FID.
 */
function validatePushInstallationRequest(request) {
  requireAccountEnvironment();

  if (!request.auth) {
    throw new HttpsError(
        "unauthenticated",
        "Authentication is required.",
    );
  }

  const {expectedUid, fid} = request.data || {};
  const uid = request.auth.uid;

  if (expectedUid !== uid) {
    throw new HttpsError(
        "permission-denied",
        "Authentication session mismatch.",
    );
  }

  if (
    typeof fid !== "string" ||
    !/^[A-Za-z0-9_-]{22}$/.test(fid)
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid installation identifier.",
    );
  }

  return {uid, fid};
}


exports.registerPushInstallation = onCall(async (request) => {
  const {uid, fid} = validatePushInstallationRequest(request);

  const db = getFirestore();

  const installationId = crypto
      .createHash("sha256")
      .update(fid)
      .digest("hex");

  const installationRef = db
      .collection("pushInstallations")
      .doc(installationId);

  return db.runTransaction(async (transaction) => {
    const {userData, membershipData} =
      await requireOwnCaregiverProfile(transaction, uid);

    if (
      userData.role === "family" &&
      (
        !membershipData.permissions ||
        membershipData.permissions.viewAlerts !== true
      )
    ) {
      throw new HttpsError(
          "permission-denied",
          "Notification access denied.",
      );
    }

    const existing = await transaction.get(installationRef);

    if (existing.exists) {
      const previous = existing.data();

      const expired =
        previous.expiresAt instanceof Timestamp &&
        previous.expiresAt.toMillis() <= Date.now();

      if (previous.userId !== uid && !expired) {
        throw new HttpsError(
            "already-exists",
            "Installation belongs to another account.",
        );
      }
    }

    const timestamp = FieldValue.serverTimestamp();

    const expiresAt = Timestamp.fromMillis(
        Date.now() + 30 * 24 * 60 * 60 * 1000,
    );

    transaction.set(installationRef, {
      fid,
      userId: uid,
      patientId: userData.patientId,
      platform: "android",
      isActive: true,
      updatedAt: timestamp,
      expiresAt,
    });

    return {
      success: true,
    };
  });
});


exports.unregisterPushInstallation = onCall(async (request) => {
  const {uid, fid} = validatePushInstallationRequest(request);

  const db = getFirestore();

  const installationId = crypto
      .createHash("sha256")
      .update(fid)
      .digest("hex");

  const installationRef = db
      .collection("pushInstallations")
      .doc(installationId);

  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(installationRef);

    if (!snapshot.exists) {
      return {
        success: true,
      };
    }

    if (snapshot.data().userId !== uid) {
      throw new HttpsError(
          "permission-denied",
          "Installation access denied.",
      );
    }

    transaction.delete(installationRef);

    return {
      success: true,
    };
  });
});
exports.deliverPushNotification = onDocumentCreated(
    "notifications/{notificationId}",
    async (event) => {
      // Never send real FCM messages from local emulators.
      if (
        process.env.FUNCTIONS_EMULATOR === "true" ||
        process.env.FIRESTORE_EMULATOR_HOST
      ) {
        return;
      }

      requireAccountEnvironment();

      const projectId = getApp().options.projectId ||
        process.env.GCLOUD_PROJECT;

      if (projectId !== "memoreye-a2047") {
        return;
      }

      if (!event.data) return;

      const db = getFirestore();

      const notificationRef = event.data.ref;
      const notificationId = event.params.notificationId;

      const notification = event.data.data();

      const uid = notification.recipientUserId;
      const patientId = notification.patientId;

      if (
        typeof uid !== "string" ||
        !uid ||
        uid.includes("/") ||
        typeof patientId !== "string" ||
        !patientId ||
        patientId.includes("/")
      ) {
        return;
      }

      // Claim the delivery to prevent duplicate trigger processing.
      const claimed = await db.runTransaction(
          async (transaction) => {
            const snapshot =
              await transaction.get(notificationRef);

            if (!snapshot.exists) return false;

            const current = snapshot.data();

            if (
              current.pushStatus ||
              current.isRead === true ||
              current.recipientUserId !== uid ||
              current.patientId !== patientId
            ) {
              return false;
            }

            transaction.update(notificationRef, {
              pushStatus: "processing",
              pushAttemptedAt: FieldValue.serverTimestamp(),
            });

            return true;
          },
      );

      if (!claimed) return;

      let sentCount = 0;
      let failedCount = 0;

      try {
        const installations = await db
            .collection("pushInstallations")
            .where("userId", "==", uid)
            .get();

        for (const installation of installations.docs) {
          const candidate = installation.data();

          if (
            candidate.patientId !== patientId ||
            candidate.isActive !== true
          ) {
            continue;
          }

          // Recheck access and installation before each send.
          let fid;

          try {
            fid = await db.runTransaction(async (transaction) => {
              const {userData, membershipData} =
                await requireOwnCaregiverProfile(transaction, uid);

              if (userData.patientId !== patientId) {
                return null;
              }

              if (
                userData.role === "family" &&
                (
                  !membershipData.permissions ||
                  membershipData.permissions.viewAlerts !== true
                )
              ) {
                return null;
              }

              const latest =
                await transaction.get(installation.ref);

              const latestNotification =
                await transaction.get(notificationRef);

              if (!latest.exists || !latestNotification.exists) {
                return null;
              }

              const data = latest.data();
              const current = latestNotification.data();

              if (
                current.isRead === true ||
                current.recipientUserId !== uid ||
                current.patientId !== patientId ||
                data.userId !== uid ||
                data.patientId !== patientId ||
                data.isActive !== true ||
                data.platform !== "android" ||
                !(data.expiresAt instanceof Timestamp) ||
                data.expiresAt.toMillis() <= Date.now() ||
                typeof data.fid !== "string" ||
                !/^[A-Za-z0-9_-]{22}$/.test(data.fid)
              ) {
                return null;
              }

              return data.fid;
            });
          } catch (error) {
            if (
              error.code === "permission-denied" ||
              error.code === "failed-precondition"
            ) {
              continue;
            }

            throw error;
          }

          if (!fid) continue;

          try {
            await getMessaging().send({
              fid,
              notification: {
                title: "MemorEye",
                body: "You have a new patient update.",
              },
              android: {
                priority: "high",
                ttl: 60000,
                notification: {
                  tag: notificationId,
                },
              },
            });

            sentCount++;
          } catch (error) {
            failedCount++;

            console.error(
                "FCM delivery failed:",
                error.code || "unknown-error",
            );

            if (error.code ===
                "messaging/registration-token-not-registered") {
              await db.runTransaction(async (transaction) => {
                const snapshot =
                  await transaction.get(installation.ref);

                if (!snapshot.exists) return;

                const current = snapshot.data();

                if (
                  current.fid === fid &&
                  current.userId === uid &&
                  current.patientId === patientId
                ) {
                  transaction.delete(installation.ref);
                }
              });
            }
          }
        }

        let pushStatus = "skipped";

        if (sentCount > 0) {
          pushStatus = failedCount > 0 ? "partial" : "sent";
        } else if (failedCount > 0) {
          pushStatus = "failed";
        }

        await notificationRef.update({
          pushStatus,
          pushSentCount: sentCount,
          pushFailedCount: failedCount,
          pushFinishedAt: FieldValue.serverTimestamp(),
        });
      } catch (error) {
        console.error(
            "Push notification processing failed:",
            error.code || "unknown-error",
        );

        await notificationRef.update({
          pushStatus: "failed",
          pushSentCount: sentCount,
          pushFailedCount: failedCount,
          pushFinishedAt: FieldValue.serverTimestamp(),
        });
      }
    },
);
