const path = require('path');
const fs = require('fs');
const { extractFamilyFromFileName, rangeKey, parseMeasurementLine } = require('../utils/measurementParser');

const REF_DIR = path.join(__dirname, '..', 'REF');

function ensureRefDir() {
  if (!fs.existsSync(REF_DIR)) fs.mkdirSync(REF_DIR, { recursive: true });
}

function buildReferenceByFamily() {
  const byFamily = {};
  if (!fs.existsSync(REF_DIR)) return byFamily;

  const refFiles = fs.readdirSync(REF_DIR, { withFileTypes: true })
    .filter((d) => d.isFile() && /\.(log|txt|csv)$/i.test(d.name))
    .map((d) => d.name);

  for (const fileName of refFiles) {
    const family = extractFamilyFromFileName(fileName);
    if (!byFamily[family]) byFamily[family] = {};

    const filePath = path.join(REF_DIR, fileName);
    const lines = fs.readFileSync(filePath, 'utf8').split(/\r?\n/);

    for (let lineIndex = 0; lineIndex < lines.length; lineIndex++) {
      const line = lines[lineIndex];
      const parsed = parseMeasurementLine(line);
      if (!parsed) continue;

      if (!byFamily[family][parsed.code]) {
        byFamily[family][parsed.code] = {
          rangeKeys: new Set(),
          rangesDisplay: new Set(),
          rangesByKey: {}
        };
      }

      const key = rangeKey(parsed.minBase, parsed.maxBase);
      byFamily[family][parsed.code].rangeKeys.add(key);
      byFamily[family][parsed.code].rangesDisplay.add(`(${parsed.minDisplay}, ${parsed.maxDisplay})`);

      if (!byFamily[family][parsed.code].rangesByKey[key]) {
        byFamily[family][parsed.code].rangesByKey[key] = {
          minDisplay: parsed.minDisplay,
          maxDisplay: parsed.maxDisplay,
          minBase: parsed.minBase,
          maxBase: parsed.maxBase,
          sources: []
        };
      }

      byFamily[family][parsed.code].rangesByKey[key].sources.push({
        fileName,
        lineNumber: lineIndex + 1
      });
    }
  }

  return byFamily;
}

module.exports = { REF_DIR, ensureRefDir, buildReferenceByFamily };
