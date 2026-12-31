const { test, before, after } = require("node:test");
const assert = require("node:assert/strict");

const {
  assertSucceeds,
  assertFails,
} = require("@firebase/rules-unit-testing");

const {
  doc,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
  deleteDoc,
  collection,
  query,
  where,
  serverTimestamp,
  Timestamp,
} = require("firebase/firestore");

const {
  createTestEnvironment,
} = require("./test-environment.cjs");

let env;

const patientId = "notification-test-patient";
const caregiverUid = "notification-test-caregiver";
const familyUid = "notification-test-family";
const restrictedUid = "notification-test-restricted";

function notificationRef(db, uid) {
  return doc(db, "notifications", `notification-${uid}`);
}

function familyRef(db, uid) {
  return doc(
    db,
    "patients",
    patientId,
    "familyMembers",
    uid,
  );
}

function notificationData(uid) {
  return {
    patientId,
    recipientUserId: uid,
    type: "fall_detected",
    title: "Possible fall detected",
    description: "A possible fall was detected.",
    severity: "critical",
    isRead: false,
    readAt: null,
    createdAt: Timestamp.now(),
  };
}

function notificationQuery(db, uid) {
  return query(
    collection(db, "notifications"),
    where("patientId", "==", patientId),
    where("recipientUserId", "==", uid),
  );
}

before(async () => {
  env = await createTestEnvironment();

  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, "patients", patientId), {
      fullName: "Test Patient",
      primaryCaregiverUid: caregiverUid,
      isActive: true,
    });

    await setDoc(doc(db, "users", caregiverUid), {
      role: "caregiver",
      patientId,
      profileCompleted: true,
      isActive: true,
    });

    await setDoc(
      doc(
        db,
        "patients",
        patientId,
        "caregiverAssignments",
        caregiverUid,
      ),
      {
        caregiverId: caregiverUid,
        role: "primary",
        isActive: true,
      },
    );

    for (const uid of [familyUid, restrictedUid]) {
      await setDoc(doc(db, "users", uid), {
        role: "family",
        patientId,
        isActive: true,
      });

      await setDoc(familyRef(db, uid), {
        userId: uid,
        isActive: true,
        permissions: {
          viewAlerts: uid === familyUid,
        },
      });
    }

    for (const uid of [
      caregiverUid,
      familyUid,
      restrictedUid,
    ]) {
      await setDoc(
        notificationRef(db, uid),
        notificationData(uid),
      );
    }

    await setDoc(
      doc(db, "notifications", "notification-other-patient"),
      {
        ...notificationData(caregiverUid),
        patientId: "another-patient",
      },
    );
  });
});

after(async () => {
  if (env) {
    await env.cleanup();
  }
});

test("NOTIF-T01: Caregiver can read own notification", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertSucceeds(
    getDoc(notificationRef(db, caregiverUid)),
  );
});

test("NOTIF-T02: Authorized family can read own notification", async () => {
  const db = env.authenticatedContext(familyUid).firestore();

  await assertSucceeds(
    getDoc(notificationRef(db, familyUid)),
  );
});

test("NOTIF-T03: Restricted family access denied", async () => {
  const db = env.authenticatedContext(restrictedUid).firestore();

  await assertFails(
    getDoc(notificationRef(db, restrictedUid)),
  );
});

test("NOTIF-T04: Anonymous access denied", async () => {
  const db = env.unauthenticatedContext().firestore();

  await assertFails(
    getDoc(notificationRef(db, caregiverUid)),
  );
});

test("NOTIF-T05: Cross-account access denied", async () => {
  const db = env.authenticatedContext(familyUid).firestore();

  await assertFails(
    getDoc(notificationRef(db, caregiverUid)),
  );
});

test("NOTIF-T06: Caregiver notification query succeeds", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  const snapshot = await assertSucceeds(
    getDocs(notificationQuery(db, caregiverUid)),
  );

  assert.equal(snapshot.size, 1);
});

test("NOTIF-T07: Authorized family query succeeds", async () => {
  const db = env.authenticatedContext(familyUid).firestore();

  const snapshot = await assertSucceeds(
    getDocs(notificationQuery(db, familyUid)),
  );

  assert.equal(snapshot.size, 1);
});

test("NOTIF-T08: Unfiltered notification query denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    getDocs(collection(db, "notifications")),
  );
});

test("NOTIF-T09: Recipient-only query denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    getDocs(
      query(
        collection(db, "notifications"),
        where("recipientUserId", "==", caregiverUid),
      ),
    ),
  );
});

test("NOTIF-T10: Cross-patient access denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    getDoc(
      doc(db, "notifications", "notification-other-patient"),
    ),
  );
});

test("NOTIF-T11: Revoked permission blocks access", async () => {
  await env.withSecurityRulesDisabled(async (context) => {
    await updateDoc(
      familyRef(context.firestore(), familyUid),
      {
        "permissions.viewAlerts": false,
      },
    );
  });

  try {
    const db = env.authenticatedContext(familyUid).firestore();

    await assertFails(
      getDoc(notificationRef(db, familyUid)),
    );

    await assertFails(
      getDocs(notificationQuery(db, familyUid)),
    );
  } finally {
    await env.withSecurityRulesDisabled(async (context) => {
      await updateDoc(
        familyRef(context.firestore(), familyUid),
        {
          "permissions.viewAlerts": true,
        },
      );
    });
  }
});

test("NOTIF-T12: Inactive membership blocks access", async () => {
  await env.withSecurityRulesDisabled(async (context) => {
    await updateDoc(
      familyRef(context.firestore(), familyUid),
      {
        isActive: false,
      },
    );
  });

  try {
    const db = env.authenticatedContext(familyUid).firestore();

    await assertFails(
      getDoc(notificationRef(db, familyUid)),
    );
  } finally {
    await env.withSecurityRulesDisabled(async (context) => {
      await updateDoc(
        familyRef(context.firestore(), familyUid),
        {
          isActive: true,
        },
      );
    });
  }
});

test("NOTIF-T13: Inactive user blocks access", async () => {
  await env.withSecurityRulesDisabled(async (context) => {
    await updateDoc(
      doc(context.firestore(), "users", familyUid),
      {
        isActive: false,
      },
    );
  });

  try {
    const db = env.authenticatedContext(familyUid).firestore();

    await assertFails(
      getDoc(notificationRef(db, familyUid)),
    );
  } finally {
    await env.withSecurityRulesDisabled(async (context) => {
      await updateDoc(
        doc(context.firestore(), "users", familyUid),
        {
          isActive: true,
        },
      );
    });
  }
});

test("NOTIF-T14: Direct notification creation denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    setDoc(
      doc(db, "notifications", "unauthorized-notification"),
      notificationData(caregiverUid),
    ),
  );
});

test("NOTIF-T15: Direct notification deletion denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    deleteDoc(notificationRef(db, caregiverUid)),
  );
});

test("NOTIF-T16: Notification content cannot be modified", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    updateDoc(notificationRef(db, caregiverUid), {
      title: "Modified alert",
      isRead: true,
      readAt: serverTimestamp(),
    }),
  );

  await assertFails(
    updateDoc(notificationRef(db, caregiverUid), {
      recipientUserId: familyUid,
    }),
  );
});

test("NOTIF-T17: Invalid read status and timestamp denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    updateDoc(notificationRef(db, caregiverUid), {
      isRead: "true",
      readAt: serverTimestamp(),
    }),
  );

  await assertFails(
    updateDoc(notificationRef(db, caregiverUid), {
      isRead: true,
      readAt: Timestamp.fromMillis(0),
    }),
  );

  await assertFails(
    updateDoc(notificationRef(db, caregiverUid), {
      isRead: true,
    }),
  );
});

test("NOTIF-T18: Caregiver can mark own notification as read", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertSucceeds(
    updateDoc(notificationRef(db, caregiverUid), {
      isRead: true,
      readAt: serverTimestamp(),
    }),
  );

  const snapshot = await assertSucceeds(
    getDoc(notificationRef(db, caregiverUid)),
  );

  assert.equal(snapshot.data().isRead, true);
  assert.ok(snapshot.data().readAt instanceof Timestamp);

  await assertFails(
    updateDoc(notificationRef(db, caregiverUid), {
      isRead: false,
      readAt: null,
    }),
  );
});

test("NOTIF-T19: Family can mark own notification as read", async () => {
  const db = env.authenticatedContext(familyUid).firestore();

  await assertSucceeds(
    updateDoc(notificationRef(db, familyUid), {
      isRead: true,
      readAt: serverTimestamp(),
    }),
  );
});

test("NOTIF-T20: Restricted family cannot mark notification as read", async () => {
  const db = env.authenticatedContext(restrictedUid).firestore();

  await assertFails(
    updateDoc(notificationRef(db, restrictedUid), {
      isRead: true,
      readAt: serverTimestamp(),
    }),
  );
});
test("NOTIF-T21: Push installations cannot be read directly", async () => {
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(
      doc(db, "pushInstallations", "security-test-installation"),
      {
        userId: caregiverUid,
        patientId,
        fid: "abcdefghijklmnopqrstuv",
        platform: "android",
        isActive: true,
      },
    );
  });

  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    getDoc(
      doc(db, "pushInstallations", "security-test-installation"),
    ),
  );

  await assertFails(
    getDocs(collection(db, "pushInstallations")),
  );
});

test("NOTIF-T22: Direct push installation creation denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    setDoc(doc(db, "pushInstallations", "unauthorized"), {
      userId: caregiverUid,
      patientId,
      isActive: true,
    }),
  );
});

test("NOTIF-T23: Direct push installation update denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    updateDoc(
      doc(db, "pushInstallations", "security-test-installation"),
      {
        isActive: false,
      },
    ),
  );
});

test("NOTIF-T24: Direct push installation deletion denied", async () => {
  const db = env.authenticatedContext(caregiverUid).firestore();

  await assertFails(
    deleteDoc(
      doc(db, "pushInstallations", "security-test-installation"),
    ),
  );
});