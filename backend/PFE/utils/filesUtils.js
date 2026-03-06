const path = require('path');
const fs = require('fs');

function sanitizeFileName(name) {
  const base = path.basename(String(name || ''));
  return base.replace(/[<>:"/\\|?*\x00-\x1F]/g, '_');
}

function readUploadedFileText(file) {
  if (file && file.buffer) return file.buffer.toString('utf8');
  return fs.readFileSync(file.path, 'utf8');
}

function cleanupUploadedFiles(files) {
  for (const file of files || []) {
    if (!file?.path) continue;
    try { fs.unlinkSync(file.path); } catch (_) {}
  }
}

module.exports = { sanitizeFileName, readUploadedFileText, cleanupUploadedFiles };