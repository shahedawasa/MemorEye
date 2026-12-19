const { test } = require("node:test");
const assert = require("node:assert/strict");

const {
  PROJECT_ID,
  createTestEnvironment,
} = require("./test-environment.cjs");

test("Connect to isolated Firestore Emulator", async () => {
  const testEnv = await createTestEnvironment();

  try {
    assert.equal(
      testEnv.projectId,
      "demo-memoreye-security-tests"
    );

    assert.equal(testEnv.projectId, PROJECT_ID);

    console.log("Project ID:", testEnv.projectId);
    console.log("Firestore rules loaded successfully.");
    console.log("Test environment initialized.");
  } finally {
    await testEnv.cleanup();
  }
});