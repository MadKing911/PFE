const assert = require('assert');

const {
  extractFamilyFromFileName,
  parseMeasurementLine
} = require('../utils/measurementParser');
const { analyzeUploadedFile } = require('../services/analysisService');

function runExtractionTests() {
  const cases = [
    {
      name: 'normal 14-digit serial keeps first 5 digits',
      fileName: '23199553173769_23-FEB-29_092604_PASS.log',
      expected: '23199'
    },
    {
      name: '15-digit serial starting with 9 uses digits after leading 9',
      fileName: '923199553173769_23-FEB-29_092604_PASS.log',
      expected: '23199'
    },
    {
      name: '15-digit serial not starting with 9 keeps first 5 digits',
      fileName: '823199553173769_23-FEB-29_092604_PASS.log',
      expected: '82319'
    },
    {
      name: '5-digit serial works',
      fileName: '25784_PASS.log',
      expected: '25784'
    },
    {
      name: 'no serial returns OTHER',
      fileName: 'NO_SERIAL_PASS.log',
      expected: 'OTHER'
    },
    {
      name: 'prefixed text still extracts first serial block',
      fileName: 'abc_92556012345678_result.log',
      expected: '92556'
    }
  ];

  for (const c of cases) {
    const actual = extractFamilyFromFileName(c.fileName);
    assert.strictEqual(
      actual,
      c.expected,
      `[extractFamilyFromFileName] ${c.name}: expected ${c.expected}, got ${actual}`
    );
  }
}

function runAnalysisIntegrationSmokeTest() {
  const line = 'R10023=(182.699997,223.300003)';
  const fileBuffer = Buffer.from([line].join('\n'), 'utf8');

  const resultNormal = analyzeUploadedFile(
    {
      originalname: '23199553173769_23-FEB-29_092604_PASS.log',
      buffer: fileBuffer
    },
    { '23199': {} }
  );

  const resultLeadingNine = analyzeUploadedFile(
    {
      originalname: '923199553173769_23-FEB-29_092604_PASS.log',
      buffer: fileBuffer
    },
    { '23199': {} }
  );

  assert.strictEqual(
    resultNormal.family,
    '23199',
    'Normal serial should map to family 23199'
  );
  assert.strictEqual(
    resultLeadingNine.family,
    '23199',
    'Leading-9 15-digit serial should map to family 23199'
  );
}

function runMeasurementParsingTests() {
  const withValue = parseMeasurementLine('Q5000_PMOS=2.441204(1.5,2.5)V');
  assert.ok(withValue, 'Line with actual value should parse');
  assert.strictEqual(withValue.code, 'Q5000_PMOS');
  assert.strictEqual(withValue.actualDisplay, '2.441204');
  assert.strictEqual(withValue.actualBase, 2.441204);
  assert.strictEqual(withValue.minDisplay, '1.5');
  assert.strictEqual(withValue.maxDisplay, '2.5');

  const withoutValue = parseMeasurementLine('R10023=(182.699997,223.300003)');
  assert.ok(withoutValue, 'Line without actual value should parse');
  assert.strictEqual(withoutValue.code, 'R10023');
  assert.strictEqual(withoutValue.actualDisplay, null);
  assert.strictEqual(withoutValue.actualBase, null);
  assert.strictEqual(withoutValue.minDisplay, '182.699997');
  assert.strictEqual(withoutValue.maxDisplay, '223.300003');
}

function main() {
  runExtractionTests();
  runAnalysisIntegrationSmokeTest();
  runMeasurementParsingTests();
  console.log('measurementParser tests passed');
}

main();
