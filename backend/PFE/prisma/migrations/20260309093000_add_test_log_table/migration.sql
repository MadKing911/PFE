-- CreateTable
CREATE TABLE "TestLog" (
    "id" SERIAL NOT NULL,
    "tester" TEXT,
    "operator" INTEGER,
    "mode" TEXT,
    "programName" TEXT,
    "sn" TEXT,
    "testType" TEXT NOT NULL DEFAULT 'ICT',
    "fileName" TEXT NOT NULL,
    "logCode" TEXT NOT NULL,
    "family" TEXT,
    "testDate" DATE NOT NULL,
    "uniqueCode" TEXT NOT NULL,
    "status" TEXT,
    "rawContent" TEXT,
    "dateCreation" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "testSteps" JSONB NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "TestLog_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "TestLog_uniqueCode_key" ON "TestLog"("uniqueCode");

-- CreateIndex
CREATE UNIQUE INDEX "TestLog_logCode_testDate_key" ON "TestLog"("logCode", "testDate");

-- CreateIndex
CREATE INDEX "TestLog_sn_idx" ON "TestLog"("sn");

-- CreateIndex
CREATE INDEX "TestLog_logCode_idx" ON "TestLog"("logCode");

-- CreateIndex
CREATE INDEX "TestLog_family_idx" ON "TestLog"("family");

-- CreateIndex
CREATE INDEX "TestLog_testDate_idx" ON "TestLog"("testDate");

-- CreateIndex
CREATE INDEX "TestLog_fileName_idx" ON "TestLog"("fileName");
