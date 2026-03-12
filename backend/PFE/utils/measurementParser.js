const path = require('path');

const UNIT_MULTIPLIERS = {
  k: 1e3,
  meg: 1e6,
  g: 1e9,
  m: 1e-3,
  u: 1e-6,
  n: 1e-9,
  p: 1e-12
};

function extractFamilyFromFileName(fileName) {
  const baseName = path.basename(String(fileName || '').trim());
  const serialMatch = baseName.match(/(\d{5,})/);
  if (!serialMatch) return 'OTHER';

  const serial = serialMatch[1];

  // Special case:
  // If serial starts with 9 and is one digit longer than normal (15 digits),
  // the real index is the 5 digits after the first 9.
  // Example: 923199553173769 -> index 23199
  if (serial.length === 15 && serial.startsWith('9')) {
    return serial.slice(1, 6);
  }

  return serial.slice(0, 5);
}

function toBaseUnit(value, suffix) {
  const key = String(suffix || '').trim().toLowerCase();
  if (!key) return value;
  const multiplier = UNIT_MULTIPLIERS[key];
  return multiplier ? value * multiplier : value;
}

function rangeKey(minBase, maxBase) {
  return `${minBase.toExponential(12)}|${maxBase.toExponential(12)}`;
}

function normalizeSuffix(rawSuffix) {
  const suffix = String(rawSuffix || '')
    .trim()
    .replace(/[\u00B5\u03BC]/g, 'u')
    .toLowerCase();

  if (!suffix || suffix === '%') return '';
  if (suffix === 'meg') return 'meg';
  if (Object.prototype.hasOwnProperty.call(UNIT_MULTIPLIERS, suffix)) return suffix;
  return suffix;
}

function parseValueToken(token) {
  if (!token) return null;

  const cleaned = String(token).trim();
  const m = cleaned.match(/^([-+]?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?)([A-Za-z\u00B5\u03BC%]*)$/);
  if (!m) return null;

  const numericValue = Number(m[1]);
  if (!Number.isFinite(numericValue)) return null;

  const suffix = normalizeSuffix(m[2]);
  const base = toBaseUnit(numericValue, suffix);

  return { base, display: cleaned };
}

function parseMeasurementLine(line) {
  if (!line || typeof line !== 'string') return null;

  const text = String(line).trim();
  const match = text.match(
    /^([A-Za-z0-9][A-Za-z0-9_-]*)\s*=\s*(?:([^()]+?)\s*)?\(\s*([^,()]+)\s*,\s*([^()]+)\s*\)/
  );

  if (!match) return null;

  const code = match[1];
  const actual = parseValueToken(match[2]);
  const min = parseValueToken(match[3]);
  const max = parseValueToken(match[4]);
  if (!min || !max) return null;

  return {
    code,
    actualBase: actual ? actual.base : null,
    actualDisplay: actual ? actual.display : null,
    minBase: min.base,
    maxBase: max.base,
    minDisplay: min.display,
    maxDisplay: max.display
  };
}

module.exports = {
  extractFamilyFromFileName,
  toBaseUnit,
  rangeKey,
  parseMeasurementLine
};
