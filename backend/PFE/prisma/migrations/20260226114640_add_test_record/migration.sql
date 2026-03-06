-- CreateTable
CREATE TABLE "importedFile" (
    "id" SERIAL NOT NULL,
    "original_filename" TEXT NOT NULL,
    "unique_code" TEXT NOT NULL,
    "file_path" TEXT NOT NULL,
    "file_size" INTEGER NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "importedFile_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "TestRecord" (
    "id" SERIAL NOT NULL,
    "tester" TEXT,
    "operator" INTEGER,
    "mode" TEXT,
    "programName" TEXT,
    "sn" TEXT NOT NULL,
    "testType" TEXT NOT NULL DEFAULT 'ICT',
    "fileName" TEXT NOT NULL,
    "family" TEXT NOT NULL,
    "status" TEXT,
    "rawContent" TEXT,
    "dateCreation" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "testSteps" JSONB NOT NULL,

    CONSTRAINT "TestRecord_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "TestRecord_sn_idx" ON "TestRecord"("sn");

-- CreateIndex
CREATE INDEX "TestRecord_family_idx" ON "TestRecord"("family");

-- CreateIndex
CREATE INDEX "TestRecord_fileName_idx" ON "TestRecord"("fileName");
