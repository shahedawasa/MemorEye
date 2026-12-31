const {HttpsError} = require("firebase-functions/v2/https");
const {FieldValue} = require("firebase-admin/firestore");
const {ALERT_TYPES} = require("./alertTypes");

/**
 * Processes an authenticated glasses wear event.
 * This is an internal backend service, not a public endpoint.
 * @param {Object} db Firestore instance.
 * @param {Object} event Validated device event.
 * @return {Promise<Object>} Processing result.
 */
async function processGlassesEvent(db, event) {
  const {deviceId, eventId, type, sequence} = event || {};

  if (
    typeof deviceId !== "string" ||
    !/^[A-Za-z0-9_-]{1,64}$/.test(deviceId) ||
    typeof eventId !== "string" ||
    !/^[A-Za-z0-9_-]{1,128}$/.test(eventId) ||
    !["glasses_removed", "glasses_worn"].includes(type) ||
    !Number.isSafeInteger(sequence) ||
    sequence <= 0
  ) {
    throw new HttpsError(
        "invalid-argument",
        "Invalid glasses event.",
    );
  }

  return db.runTransaction(async (transaction) => {
    const deviceRef = db.collection("devices").doc(deviceId);

    const deviceSnapshot = await transaction.get(deviceRef);

    if (!deviceSnapshot.exists) {
      throw new HttpsError(
          "not-found",
          "Device not found.",
      );
    }

    const device = deviceSnapshot.data();

    if (
      device.isActive !== true ||
      device.registrationStatus !== "registered" ||
      typeof device.patientId !== "string" ||
      !device.patientId ||
      device.patientId.includes("/")
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Device is not active or registered.",
      );
    }

    const patientId = device.patientId;
    const patientRef = db.collection("patients").doc(patientId);
    const patientSnapshot = await transaction.get(patientRef);

    if (!patientSnapshot.exists) {
      throw new HttpsError(
          "not-found",
          "Patient not found.",
      );
    }

    const patient = patientSnapshot.data();
    const caregiverUid = patient.primaryCaregiverUid;

    if (
      patient.isActive !== true ||
      typeof caregiverUid !== "string" ||
      !caregiverUid ||
      caregiverUid.includes("/") ||
      device.registeredByUid !== caregiverUid
    ) {
      throw new HttpsError(
          "failed-precondition",
          "Invalid patient-device association.",
      );
    }

    const receiptRef = deviceRef
        .collection("eventReceipts")
        .doc(eventId);

    const receiptSnapshot = await transaction.get(receiptRef);

    if (receiptSnapshot.exists) {
      const receipt = receiptSnapshot.data();

      if (
        receipt.patientId !== patientId ||
        receipt.type !== type ||
        receipt.sequence !== sequence
      ) {
        throw new HttpsError(
            "already-exists",
            "Event ID conflict.",
        );
      }

      return {
        success: true,
        duplicate: true,
        alertId: receipt.alertId,
      };
    }

    const previousSequence =
      device.lastWearEventSequence || 0;

    if (sequence <= previousSequence) {
      throw new HttpsError(
          "failed-precondition",
          "Outdated device event.",
      );
    }

    const wearStatus = type === "glasses_worn" ?
      "worn" : "removed";

    const previousStatus = device.wearStatus || "unknown";

    const timestamp = FieldValue.serverTimestamp();

    // Avoid repeated alerts for an unchanged sensor state.
    const shouldNotify =
      previousStatus !== wearStatus &&
      !(previousStatus === "unknown" && wearStatus === "worn");

    const recipients = new Set();

    if (shouldNotify) {
      const caregiverSnapshot = await transaction.get(
          db.collection("users").doc(caregiverUid),
      );

      const assignmentSnapshot = await transaction.get(
          patientRef
              .collection("caregiverAssignments")
              .doc(caregiverUid),
      );

      if (caregiverSnapshot.exists && assignmentSnapshot.exists) {
        const caregiver = caregiverSnapshot.data();
        const assignment = assignmentSnapshot.data();

        if (
          caregiver.isActive === true &&
          caregiver.role === "caregiver" &&
          caregiver.profileCompleted === true &&
          caregiver.patientId === patientId &&
          assignment.isActive === true &&
          assignment.role === "primary" &&
          assignment.caregiverId === caregiverUid
        ) {
          recipients.add(caregiverUid);
        }
      }

      const familySnapshot = await transaction.get(
          patientRef.collection("familyMembers")
              .where("isActive", "==", true)
              .limit(101),
      );

      if (familySnapshot.size > 100) {
        throw new HttpsError(
            "resource-exhausted",
            "Family membership limit exceeded.",
        );
      }

      for (const memberDoc of familySnapshot.docs) {
        const member = memberDoc.data();

        if (
          member.userId !== memberDoc.id ||
          !member.permissions ||
          member.permissions.viewAlerts !== true
        ) {
          continue;
        }

        const userSnapshot = await transaction.get(
            db.collection("users").doc(memberDoc.id),
        );

        if (!userSnapshot.exists) {
          continue;
        }

        const user = userSnapshot.data();

        if (
          user.isActive === true &&
          user.role === "family" &&
          user.patientId === patientId
        ) {
          recipients.add(memberDoc.id);
        }
      }
    }

    let alertId = null;

    if (shouldNotify) {
      const definition = ALERT_TYPES[type];
      const alertRef = patientRef.collection("alerts").doc();

      alertId = alertRef.id;

      transaction.create(alertRef, {
        patientId,
        deviceId,
        eventId,
        sequence,
        type,
        source: "device",
        title: definition.title,
        description: definition.description,
        severity: definition.severity,
        createdAt: timestamp,
      });

      for (const recipientUserId of recipients) {
        const notificationRef =
          db.collection("notifications").doc();

        transaction.create(notificationRef, {
          alertId,
          patientId,
          deviceId,
          recipientUserId,
          type,
          title: definition.title,
          description: definition.description,
          severity: definition.severity,
          isRead: false,
          readAt: null,
          createdAt: timestamp,
        });
      }
    }

    transaction.update(deviceRef, {
      wearStatus,
      lastWearEventSequence: sequence,
      wearStatusUpdatedAt: timestamp,
      updatedAt: timestamp,
    });

    transaction.create(receiptRef, {
      patientId,
      eventId,
      type,
      sequence,
      alertId,
      createdAt: timestamp,
    });

    return {
      success: true,
      duplicate: false,
      alertId,
      notificationCount: recipients.size,
    };
  });
}

module.exports = {processGlassesEvent};
