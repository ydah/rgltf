"use strict";

const fs = require("fs");
const path = require("path");
const validator = require(path.join(__dirname, "../validator/node_modules/gltf-validator"));

const inputs = process.argv.slice(2);
if (inputs.length === 0) {
  throw new Error("usage: node validate_gltf.js <asset.gltf|asset.glb> [...]");
}

const validate = async (input) => {
  const fullPath = path.resolve(input);
  const bytes = new Uint8Array(fs.readFileSync(fullPath));
  const report = await validator.validateBytes(bytes, {
    uri: path.basename(fullPath),
    writeTimestamp: false,
    externalResourceFunction: async (uri) => {
      const resource = path.resolve(path.dirname(fullPath), decodeURIComponent(uri));
      return new Uint8Array(await fs.promises.readFile(resource));
    }
  });
  process.stdout.write(`${input}: ${report.issues.numErrors} errors\n`);
  if (report.issues.numErrors !== 0) {
    process.stderr.write(`${JSON.stringify(report, null, 2)}\n`);
    process.exitCode = 1;
  }
};

Promise.all(inputs.map(validate)).catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
