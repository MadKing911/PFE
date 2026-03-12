const rawBaseUrl = (import.meta.env.VITE_API_BASE_URL || "http://localhost:3000").trim();
const LOG_UPLOAD_BATCH_SIZE = 50;
const LOG_UPLOAD_TIMEOUT_MS = 10 * 60 * 1000;

export const API_BASE_URL = rawBaseUrl.replace(/\/+$/, "");

export function apiUrl(path: string) {
  const normalizedPath = path.startsWith("/") ? path : `/${path}`;
  return `${API_BASE_URL}${normalizedPath}`;
}

export type SavedLogRecord = {
  id: number;
  fileName: string;
  logCode: string;
  family: string | null;
  sn: string | null;
  testType: string;
  status: string | null;
  testDate: string;
  dateCreation: string;
  tester: string | null;
  operator: number | null;
  mode: string | null;
  programName: string | null;
  measurementCount: number;
};

export type SavedLogsResponse = {
  totalLogs: number;
  logs: SavedLogRecord[];
};

export type SavedLogDetail = SavedLogRecord & {
  rawContent: string | null;
  rawLines: string[];
  parsedMeasurements: Array<{
    code: string;
    actualBase: number | null;
    actualDisplay: string | null;
    minBase: number;
    maxBase: number;
    minDisplay: string;
    maxDisplay: string;
    lineNumber: number;
    lineText: string;
  }>;
};

type UploadLogsResponse = {
  message: string;
  insertedCount: number;
  insertedRecords: Array<{
    id: number;
    fileName: string;
    logCode: string;
    family: string | null;
    uniqueCode: string;
    testDate: string;
    sn: string | null;
  }>;
  skippedCount: number;
  skippedFiles: Array<{
    fileName: string;
    uniqueCode?: string;
    reason: string;
  }>;
};

function emptyUploadLogsResponse(): UploadLogsResponse {
  return {
    message: "Log files added to database successfully",
    insertedCount: 0,
    insertedRecords: [],
    skippedCount: 0,
    skippedFiles: []
  };
}

function chunkFiles(files: File[], chunkSize: number): File[][] {
  const chunks: File[][] = [];
  for (let index = 0; index < files.length; index += chunkSize) {
    chunks.push(files.slice(index, index + chunkSize));
  }
  return chunks;
}

function mergeUploadResponses(target: UploadLogsResponse, source: UploadLogsResponse) {
  target.insertedCount += Number(source.insertedCount || 0);
  target.skippedCount += Number(source.skippedCount || 0);
  target.insertedRecords.push(...(Array.isArray(source.insertedRecords) ? source.insertedRecords : []));
  target.skippedFiles.push(...(Array.isArray(source.skippedFiles) ? source.skippedFiles : []));
}

function shouldSplitUploadChunk(error: unknown) {
  const text = String(error || "").toLowerCase();
  return (
    text.includes("too many files") ||
    text.includes("limit_file_count") ||
    text.includes("payload too large") ||
    text.includes("request entity too large") ||
    text.includes("unexpected end of form") ||
    text.includes("timeout") ||
    text.includes("timed out")
  );
}

async function uploadLogsChunk(chunk: File[]): Promise<UploadLogsResponse> {
  const formData = new FormData();
  for (const file of chunk) {
    formData.append("files", file);
  }

  const abortController = new AbortController();
  const timeoutId = window.setTimeout(() => abortController.abort(), LOG_UPLOAD_TIMEOUT_MS);

  try {
    const response = await fetch(apiUrl("/api/files/add-to-db"), {
      method: "POST",
      body: formData,
      signal: abortController.signal
    });

    let payload: unknown = null;
    try {
      payload = await response.json();
    } catch (_) {
      payload = null;
    }

    if (!response.ok) {
      const errorMessage = typeof payload === "object" && payload && "error" in payload
        ? String((payload as { error?: string }).error || "")
        : "Unable to save logs to database";
      throw new Error(errorMessage || "Unable to save logs to database");
    }

    return payload as UploadLogsResponse;
  } catch (error) {
    if (error instanceof Error && error.name === "AbortError") {
      throw new Error("Request timeout while importing files.");
    }
    throw error;
  } finally {
    window.clearTimeout(timeoutId);
  }
}

async function uploadLogsChunkAdaptive(chunk: File[]): Promise<UploadLogsResponse> {
  try {
    return await uploadLogsChunk(chunk);
  } catch (error) {
    if (chunk.length > 1 && shouldSplitUploadChunk(error)) {
      const middleIndex = Math.floor(chunk.length / 2);
      const left = await uploadLogsChunkAdaptive(chunk.slice(0, middleIndex));
      const right = await uploadLogsChunkAdaptive(chunk.slice(middleIndex));
      const merged = emptyUploadLogsResponse();
      mergeUploadResponses(merged, left);
      mergeUploadResponses(merged, right);
      return merged;
    }
    throw error;
  }
}

export async function fetchSavedLogs(limit = 200, offset = 0): Promise<SavedLogsResponse> {
  const response = await fetch(apiUrl(`/api/files/logs?limit=${limit}&offset=${offset}`));
  const payload = await response.json();
  if (!response.ok) {
    throw new Error(payload?.error || "Unable to load saved logs");
  }

  return {
    totalLogs: Number(payload?.totalLogs || 0),
    logs: Array.isArray(payload?.logs) ? payload.logs : []
  };
}

export async function uploadLogsToDatabase(files: File[]): Promise<UploadLogsResponse> {
  if (!files.length) {
    return emptyUploadLogsResponse();
  }

  const mergedResult = emptyUploadLogsResponse();
  const chunks = chunkFiles(files, LOG_UPLOAD_BATCH_SIZE);

  for (const chunk of chunks) {
    const chunkResult = await uploadLogsChunkAdaptive(chunk);
    mergeUploadResponses(mergedResult, chunkResult);
  }

  return mergedResult;
}

export async function fetchSavedLogDetail(id: number): Promise<SavedLogDetail> {
  const response = await fetch(apiUrl(`/api/files/logs/${id}`));
  const payload = await response.json();
  if (!response.ok) {
    throw new Error(payload?.error || "Unable to load log detail");
  }

  return payload as SavedLogDetail;
}
