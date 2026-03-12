const MONTHS = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

const VALUE_REGEX = /[-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*/g;

function normalizeSpace(text) {
  return String(text || '')
    .replace(/[\u0000-\u001f]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function normalizeValueToken(text) {
  const cleaned = normalizeSpace(text).replace(/^[=:,\s]+/, '');
  if (!cleaned) return null;
  const token = cleaned.match(/[-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*/);
  return normalizeSpace(token ? token[0] : cleaned);
}

function extractValueTokens(text) {
  const values = [];
  const source = normalizeSpace(text);
  let match = VALUE_REGEX.exec(source);
  while (match) {
    const token = normalizeValueToken(match[0]);
    if (token) values.push(token);
    match = VALUE_REGEX.exec(source);
  }
  VALUE_REGEX.lastIndex = 0;
  return values;
}

function formatDateTimeForLabel(value) {
  const date = value instanceof Date ? value : new Date(value);
  if (Number.isNaN(date.getTime())) return null;

  const day = String(date.getDate()).padStart(2, '0');
  const month = MONTHS[date.getMonth()] || 'JAN';
  const year = String(date.getFullYear()).slice(-2);
  const hh = String(date.getHours()).padStart(2, '0');
  const mm = String(date.getMinutes()).padStart(2, '0');
  const ss = String(date.getSeconds()).padStart(2, '0');
  return `${day}-${month}-${year} ${hh}:${mm}:${ss}`;
}

function extractSerialNumber(content) {
  const match = String(content || '').match(/\bSN\s+([A-Za-z0-9_-]+)/i);
  return match ? match[1] : null;
}

function extractBoardName(content) {
  const text = String(content || '');
  const boardPathMatch = text.match(/[\\/]+boards[\\/]+([A-Za-z0-9_.-]+\.obc)\b/i);
  if (boardPathMatch) return boardPathMatch[1];

  const lineMatch = text.match(/^\s*([A-Za-z0-9:_\.-]{3,})\s*\[/m);
  if (lineMatch) return lineMatch[1];

  const programmeMatch = text.match(/\bProgramme\s+([A-Za-z0-9_-]{3,})/i);
  if (programmeMatch) return programmeMatch[1];

  const spuMatch = text.match(/\b(SPU[0-9A-Za-z_-]+)\b/i);
  if (spuMatch) return spuMatch[1];

  return null;
}

function isGenericBoardName(text) {
  const value = normalizeSpace(text).toLowerCase();
  if (!value) return true;
  return (
    value === 'indice' ||
    value === 'du' ||
    value === 'programme' ||
    value === 'programme indice' ||
    value === 'programme indice du' ||
    value === 'indice du'
  );
}

function getContextLine(blockLines) {
  const normalized = blockLines.map((line) => normalizeSpace(line));
  const clsIndex = normalized.findIndex((line) => /\bCls\s*\(/i.test(line));
  if (clsIndex < 0) return '';

  let combined = normalized[clsIndex].replace(/^=+/, '');
  for (let i = clsIndex + 1; i <= clsIndex + 2 && i < normalized.length; i++) {
    const next = normalized[i];
    if (!next || /^~/.test(next) || /=\s*[A-Za-z0-9_-]+\s*[<>]?[-+]?\d/.test(next)) break;
    combined = `${combined}${combined.endsWith(',') ? '' : ','} ${next.replace(/^=+/, '')}`;
    if (/[A-Za-z]{2,}\d{5,}/.test(combined)) break;
  }

  return normalizeSpace(combined);
}

function parseContextLine(line) {
  const rawText = normalizeSpace(line).replace(/^=+/, '');
  const text = rawText.replace(/\bCls\s*\(([^)]*)\)/i, (_, coords) => {
    return `Cls(${String(coords || '').replace(/,/g, ';')})`;
  });
  if (!text || !text.includes(',')) {
    return {
      boardPosition: null,
      referenceCode: null,
      expectedFromContext: null
    };
  }

  const tokens = text
    .split(',')
    .map((token) => normalizeSpace(token))
    .filter(Boolean);

  const boardPosition = tokens.length > 1 ? tokens[1] : null;

  const referenceCode =
    tokens
      .slice()
      .reverse()
      .find((token) => /[A-Za-z]{2,}[0-9]{4,}/.test(token) || /^[A-Za-z0-9_-]{6,}$/.test(token)) ||
    null;

  const expectedFromContext =
    tokens
      .map((source) => {
        if (!source) return null;
        if (/\b\d+\s*PC\b/i.test(source)) return null;
        if (/\bCls\s*\(/i.test(source)) return null;
        if (!/^[+-]?\d/.test(source)) return null;
        const sanitized = source.replace(/(\d+\.\d+)\.\d+/g, '$1');
        return normalizeValueToken(sanitized);
      })
      .find(Boolean) || null;

  return {
    boardPosition,
    referenceCode,
    expectedFromContext
  };
}

function parseNumericUnit(valueToken) {
  const match = normalizeSpace(valueToken).match(/^([-+]?\d+(?:\.\d+)?)(?:\s*([a-zA-Z%]+))?$/);
  if (!match) return null;
  return {
    value: Number.parseFloat(match[1]),
    unit: (match[2] || '').toUpperCase()
  };
}

function isWithinLimits(valueToken, minToken, maxToken) {
  const value = parseNumericUnit(valueToken);
  const min = parseNumericUnit(minToken);
  const max = parseNumericUnit(maxToken);
  if (!value || !min || !max) return null;

  if (
    (value.unit && min.unit && value.unit[0] !== min.unit[0]) ||
    (value.unit && max.unit && value.unit[0] !== max.unit[0])
  ) {
    return null;
  }

  return value.value >= min.value && value.value <= max.value;
}

function chooseExpectedValue(expectedFromTable, expectedFromContext, limitMin, limitMax) {
  if (!expectedFromTable) return expectedFromContext || null;
  if (!expectedFromContext) return expectedFromTable;
  if (!limitMin || !limitMax) return expectedFromTable;

  const tableInRange = isWithinLimits(expectedFromTable, limitMin, limitMax);
  if (tableInRange === true) return expectedFromTable;

  const contextInRange = isWithinLimits(expectedFromContext, limitMin, limitMax);
  if (contextInRange === true && tableInRange === false) return expectedFromContext;

  // Some logs print a corrupted/placeholder EXPECTED (ex: 0 OHMS)
  // while the Cls context has the real component nominal.
  // If table expected is clearly out-of-range and context exists, prefer context.
  if (tableInRange === false) return expectedFromContext;

  return expectedFromTable;
}

function shouldPreferNominalExpected(componentName, expectedFromTable, expectedFromContext) {
  if (!/^L\d+/i.test(String(componentName || ''))) return false;
  if (!expectedFromContext) return false;
  if (!expectedFromTable) return true;

  const parsed = parseNumericUnit(expectedFromTable);
  if (parsed && parsed.value === 0) return true;

  return false;
}

function parseLimitsFromText(text) {
  const normalized = normalizeSpace(text).replace(/\bCls\s*\([^)]*\)/gi, ' ');
  if (!normalized) return { min: null, max: null };

  const hiLo = normalized.match(
    /\bHI\s*=\s*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)\s*LO\s*=\s*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)/i
  );
  if (hiLo) {
    return {
      min: normalizeValueToken(hiLo[2]),
      max: normalizeValueToken(hiLo[1])
    };
  }

  const limits = normalized.match(
    /\bLIMITS?\b[^-+0-9]*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)\s*(?:AND|to|->|,|;|-|~)\s*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)/i
  );
  if (limits) {
    return {
      min: normalizeValueToken(limits[1]),
      max: normalizeValueToken(limits[2])
    };
  }

  const genericRange = normalized.match(
    /([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)\s*(?:to|->|,|;|-|~)\s*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)/i
  );
  if (genericRange) {
    return {
      min: normalizeValueToken(genericRange[1]),
      max: normalizeValueToken(genericRange[2])
    };
  }

  return { min: null, max: null };
}

function parseExpectedActual(blockLines, mergedText) {
  const normalizedLines = blockLines.map((line) => normalizeSpace(line));
  let expectedValue = null;
  let actualValue = null;

  for (let i = 0; i < normalizedLines.length; i++) {
    const line = normalizedLines[i];
    if (!/\bEXPECTED\b/i.test(line) || !/\bACTUAL\b/i.test(line)) continue;

    for (let j = i + 1; j <= i + 3 && j < normalizedLines.length; j++) {
      const values = extractValueTokens(normalizedLines[j]);
      if (values.length >= 2) {
        expectedValue = values[0];
        actualValue = values[1];
        break;
      }
    }
    if (expectedValue && actualValue) break;
  }

  if (!expectedValue || !actualValue) {
    const sameLine = normalizeSpace(mergedText).match(
      /\bEXPECTED\b[^-+0-9]*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)[^]*?\bACTUAL\b[^-+0-9]*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)/i
    );
    if (sameLine) {
      expectedValue = expectedValue || normalizeValueToken(sameLine[1]);
      actualValue = actualValue || normalizeValueToken(sameLine[2]);
    }
  }

  if (!expectedValue) {
    const expectedMatch = normalizeSpace(mergedText).match(
      /\bEXPECTED\b[^-+0-9]*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)/i
    );
    expectedValue = normalizeValueToken(expectedMatch ? expectedMatch[1] : null);
  }

  if (!actualValue) {
    const actualMatch = normalizeSpace(mergedText).match(
      /\bACTUAL\b[^-+0-9]*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)/i
    );
    actualValue = normalizeValueToken(actualMatch ? actualMatch[1] : null);
  }

  if (!actualValue) {
    const measuredMatch = normalizeSpace(mergedText).match(
      /\bMEASURED\b[^-+0-9]*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)/i
    );
    actualValue = normalizeValueToken(measuredMatch ? measuredMatch[1] : null);
  }

  return {
    expectedValue,
    actualValue
  };
}

function isIgnoredComponent(componentName, header) {
  const normalized = String(componentName || '').toUpperCase();
  if (!normalized) return true;
  if (normalized === 'DEVEL') return true;
  if (/^~\s*DEVEL\s*=/i.test(header)) return true;
  return false;
}

function parseFailureBlock(blockLines) {
  if (!Array.isArray(blockLines) || !blockLines.length) return null;

  const header = normalizeSpace(blockLines[0]);
  const componentMatch = header.match(/^~\s*([A-Za-z0-9_-]+)/);
  if (!componentMatch) return null;

  const componentName = componentMatch[1];
  if (isIgnoredComponent(componentName, header)) return null;

  const normalizedBlock = blockLines.map((line) => normalizeSpace(line)).filter(Boolean);
  const mergedText = normalizedBlock.join(' ');
  const contextLine = getContextLine(blockLines);
  const context = parseContextLine(contextLine);

  const { expectedValue: parsedExpected, actualValue: parsedActual } = parseExpectedActual(
    blockLines,
    mergedText
  );
  const limits = parseLimitsFromText(mergedText);

  const normalizedTableExpected = normalizeValueToken(parsedExpected);
  const normalizedContextExpected = normalizeValueToken(context.expectedFromContext);
  const selectedExpectedValue = chooseExpectedValue(
    normalizedTableExpected,
    normalizedContextExpected,
    limits.min,
    limits.max
  );
  const expectedValue = shouldPreferNominalExpected(
    componentName,
    normalizedTableExpected,
    normalizedContextExpected
  )
    ? normalizedContextExpected
    : selectedExpectedValue;
  const actualValue = parsedActual || null;

  const hasUsefulData = Boolean(
    expectedValue ||
      actualValue ||
      limits.min ||
      limits.max ||
      context.boardPosition ||
      context.referenceCode
  );
  if (!hasUsefulData) return null;

  return {
    componentName,
    expectedValue: normalizeValueToken(expectedValue),
    testExpectedValue: normalizedTableExpected,
    nominalValue: normalizedContextExpected,
    actualValue: normalizeValueToken(actualValue),
    limitMin: normalizeValueToken(limits.min),
    limitMax: normalizeValueToken(limits.max),
    boardPosition: context.boardPosition,
    referenceCode: context.referenceCode,
    rawBlock: normalizedBlock.join('\n')
  };
}

function parseFailedComponents(rawContent) {
  const text = String(rawContent || '');
  if (!text.trim()) return [];

  const lines = text.split(/\r?\n/);
  const failures = [];

  for (let i = 0; i < lines.length; i++) {
    const line = normalizeSpace(lines[i]);
    if (!/^~\s*[A-Za-z0-9]/.test(line)) continue;

    const block = [line];
    let j = i + 1;
    while (j < lines.length) {
      const next = normalizeSpace(lines[j]);
      if (/^~/.test(next)) break;
      block.push(next);
      j++;
    }

    const parsed = parseFailureBlock(block);
    if (parsed) failures.push(parsed);
    i = j - 1;
  }

  if (failures.length > 0) return failures;
  return parseInlineMeasurementFailures(lines);
}

function parseInlineMeasurementFailures(lines) {
  const failures = [];
  for (const line of lines || []) {
    const text = normalizeSpace(line);
    if (!text) continue;

    const match = text.match(
      /^([A-Za-z0-9_\/-]+)\s*[<>]\s*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)\s*\(\s*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)\s*,\s*([-+]?\d+(?:\.\d+)?\s*[a-zA-Z%]*)\s*\)/i
    );
    if (!match) continue;

    failures.push({
      componentName: normalizeSpace(match[1]),
      expectedValue: null,
      testExpectedValue: null,
      nominalValue: null,
      actualValue: normalizeValueToken(match[2]),
      limitMin: normalizeValueToken(match[3]),
      limitMax: normalizeValueToken(match[4]),
      boardPosition: null,
      referenceCode: null,
      rawBlock: text
    });
  }
  return failures;
}

function buildFailureView(log) {
  const rawContent = String(log?.rawContent || '');
  const serialFromLog = log?.sn ? String(log.sn) : null;
  const extractedBoardName = extractBoardName(rawContent);
  const normalizedProgramName = normalizeSpace(log?.programName || '');
  const safeProgramName =
    normalizedProgramName && !isGenericBoardName(normalizedProgramName)
      ? normalizedProgramName
      : null;

  return {
    metadata: {
      id: log?.id ?? null,
      logCode: log?.logCode ?? null,
      fileName: log?.fileName ?? null,
      testDateTime: log?.createdAt ?? null,
      testDateTimeLabel: formatDateTimeForLabel(log?.createdAt),
      serialNumber: serialFromLog || extractSerialNumber(rawContent),
      boardName: safeProgramName || extractedBoardName || log?.family || null
    },
    failedComponents: parseFailedComponents(rawContent)
  };
}

module.exports = {
  buildFailureView,
  formatDateTimeForLabel
};
