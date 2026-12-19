const fs = require("node:fs");
const path = require("node:path");

const {
  initializeTestEnvironment,
} = require("@firebase/rules-unit-testing");

const PROJECT_ID = "demo-memoreye-security-tests";
const FIRESTORE_HOST = "127.0.0.1";
const FIRESTORE_PORT = 8081;

async function createTestEnvironment() {
  const rulesPath = path.resolve(
    __dirname,
    "../firestore.rules"
  );

  const rules = fs.readFileSync(rulesPath, "utf8");

  return initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      host: FIRESTORE_HOST,
      port: FIRESTORE_PORT,
      rules: rules,
    },
  });
}

module.exports = {
  PROJECT_ID,
  createTestEnvironment,
};