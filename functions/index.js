const {setGlobalOptions} = require("firebase-functions/v2");
const {onRequest, onCall, HttpsError} =
  require("firebase-functions/v2/https");
const {initializeApp, getApp} = require("firebase-admin/app");
const {uploadPatientPhoto} = require("./patientPhoto");
const {getPatientProfilePhoto} =
  require("./patientPhotoAccess");
const {getAuth} = require("firebase-admin/auth");
const {getFirestore, FieldValue, Timestamp} =
  require("firebase-admin/firestore");
const crypto = require("node:crypto");

initializeApp();

setGlobalOptions({maxInstances: 10});
exports.getPatientProfilePhoto = getPatientProfilePhoto;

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
exports.createFamilyInvitation = onCall(async (request) => {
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
  if (process.env.FUNCTIONS_EMULATOR !== "true") {
    throw new HttpsError(
        "failed-precondition",
        "This function is currently emulator-only.",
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
exports.updateFamilyPermissions = onCall(async (request) => {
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
