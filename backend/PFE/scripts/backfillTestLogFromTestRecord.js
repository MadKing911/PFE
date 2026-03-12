const prisma = require('../services/prismaClient');
const {
  buildLogUniqueCode,
  buildTestStepsPayload,
  extractRecordMetadata,
  toDateOnly
} = require('../services/logRecordParser');

async function main() {
  const sourceRecords = await prisma.testRecord.findMany({
    orderBy: [{ id: 'asc' }],
    select: {
      id: true,
      tester: true,
      operator: true,
      mode: true,
      programName: true,
      sn: true,
      testType: true,
      fileName: true,
      family: true,
      status: true,
      rawContent: true,
      dateCreation: true,
      testSteps: true
    }
  });

  let inserted = 0;
  let updated = 0;
  let skipped = 0;

  for (const record of sourceRecords) {
    const rawContent = String(record.rawContent || '');
    if (!rawContent.trim()) {
      skipped++;
      continue;
    }

    const lines = rawContent.split(/\r?\n/);
    const metadata = extractRecordMetadata(record.fileName, rawContent, lines);
    const testDate = toDateOnly(record.dateCreation || metadata.dateCreation);
    if (!testDate) {
      skipped++;
      continue;
    }

    const logCode = String(metadata.logCode || record.sn || '').trim();
    if (!logCode) {
      skipped++;
      continue;
    }

    const testSteps = record.testSteps && typeof record.testSteps === 'object'
      ? record.testSteps
      : buildTestStepsPayload(lines);

    const parsedMeasurements = Array.isArray(testSteps?.parsedMeasurements)
      ? testSteps.parsedMeasurements
      : [];

    if (!parsedMeasurements.length) {
      skipped++;
      continue;
    }

    const uniqueCode = buildLogUniqueCode(logCode, testDate);
    if (!uniqueCode) {
      skipped++;
      continue;
    }

    const payload = {
      tester: record.tester ?? metadata.tester,
      operator: record.operator ?? metadata.operator,
      mode: record.mode ?? metadata.mode,
      programName: record.programName ?? metadata.programName,
      sn: record.sn ?? metadata.sn,
      testType: record.testType || 'ICT',
      fileName: record.fileName,
      logCode,
      family: record.family ?? metadata.family ?? null,
      testDate,
      uniqueCode,
      status: record.status ?? metadata.status,
      rawContent,
      dateCreation: record.dateCreation ?? metadata.dateCreation,
      testSteps
    };

    const existing = await prisma.testLog.findUnique({
      where: { uniqueCode },
      select: { id: true }
    });

    if (existing) {
      await prisma.testLog.update({
        where: { id: existing.id },
        data: payload
      });
      updated++;
    } else {
      await prisma.testLog.create({ data: payload });
      inserted++;
    }
  }

  console.log(JSON.stringify({
    sourceCount: sourceRecords.length,
    inserted,
    updated,
    skipped
  }, null, 2));
}

main()
  .catch((error) => {
    console.error(error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
