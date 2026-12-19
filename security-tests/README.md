# MemorEye — Firestore Security Testing

## 1. Overview

This module provides automated security testing for MemorEye's Firestore Security Rules using an isolated Firebase Emulator environment.

The objective is to verify authorized access, permission enforcement, patient data isolation, and protection against unauthorized direct data modification.

## 2. Testing Environment

- Runtime: Node.js
- Test runner: Node.js built-in test runner
- Testing library: @firebase/rules-unit-testing
- Client SDK: Firebase JavaScript SDK
- Database: Cloud Firestore Emulator
- Project ID: demo-memoreye-security-tests
- Firestore host: 127.0.0.1
- Firestore port: 8081
- Rules source: ../firestore.rules

The security testing environment is isolated from the development emulator and production Firebase project. Only synthetic test data is used.

## 3. File Structure

```text
security-tests/
  .gitignore
  package.json
  package-lock.json
  README.md
  test-environment.cjs
  test-fixtures.cjs
  connection.test.cjs
  fixtures.test.cjs
  firestore.rules.test.cjs
```

The dedicated emulator configuration is located at the project root in firebase.test.json.

## 4. Running the Tests

Prerequisites: Node.js, npm, Java, and Firebase CLI.

From the project root, start the dedicated emulator:

```powershell
firebase emulators:start --only firestore --project demo-memoreye-security-tests --config firebase.test.json
```

Keep the emulator running. In a separate terminal, from the project root:

```powershell
cd security-tests
npm ci
npm test
```

Tests run sequentially to prevent conflicts involving shared test fixtures.

## 5. Security Test Cases

| ID | Scenario | Expected Result | Status |
|---|---|---|---|
| SEC-T01 | Authorized primary caregiver read | Allow | Passed |
| SEC-T02 | Authorized family member read | Allow | Passed |
| SEC-T03 | Unauthenticated read | Deny | Passed |
| SEC-T04 | Inactive patient access | Deny | Passed |
| SEC-T05 | Inactive family membership | Deny | Passed |
| SEC-T06 | Inactive user account | Deny | Passed |
| SEC-T07 | Missing viewPeople permission | Deny | Passed |
| SEC-T08 | Cross-patient access | Deny | Passed |
| SEC-T09 | Direct familiar person creation | Deny | Passed |
| SEC-T10 | Direct familiar person update | Deny | Passed |
| SEC-T11 | Direct familiar person deletion | Deny | Passed |
| SEC-T12 | Restricted patient field update | Deny | Passed |

## 6. Test Results

Verification date: December 19, 2026.

- Connection tests: 1/1 passed
- Fixture verification tests: 1/1 passed
- Automated security tests: 12/12 passed
- Total tests: 14
- Passed: 14
- Failed: 0
- Cancelled: 0
- Skipped: 0
- Success rate: 100%
- Recorded execution time: approximately 2.85 seconds

Nine synthetic Firestore documents were successfully verified during fixture validation.

## 7. Security Testing Methodology

- Mock authenticated and unauthenticated client contexts.
- Restore baseline fixtures before each security test.
- Use privileged contexts only for test data preparation and verification.
- Execute security assertions using ordinary Firebase client contexts.
- Use server reads to avoid relying on cached documents.
- Verify permitted and denied operations.
- Verify data integrity following unauthorized modification attempts.
- Include positive controls to distinguish authorized operations from restricted operations.

## 8. Known Observations and Limitations

- PERMISSION_DENIED messages are expected during negative security tests.
- SEC-T12 produced an evaluation error at firestore.rules line 171:18 during the denied update. The test and its positive control passed, but the evaluation message requires review before production deployment.
- These tests cover selected Firestore security scenarios, not every collection, query, role, or permission.
- Cloud Functions, Firebase Storage, and production integration security require separate verification.
- Passing these tests does not establish comprehensive application security.

## 9. Production Deployment Status

The local Firestore Security Rules have passed the defined emulator test suite. Production compatibility review, deployment, and post-deployment verification remain pending.

No production data was used or modified by this test suite.
