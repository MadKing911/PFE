const multer = require('multer');
const path = require('path');
const fs = require('fs');
const { sanitizeFileName } = require('../utils/filesUtils');

const TMP_UPLOAD_DIR = path.join(__dirname, '..', '.tmp_uploads');
const MAX_FILE_SIZE_BYTES = Number(process.env.MAX_UPLOAD_FILE_SIZE_BYTES || 10 * 1024 * 1024);
const MAX_FILES_PER_REQUEST = Number(process.env.MAX_UPLOAD_FILES_PER_REQUEST || 500);
const MAX_PARTS_PER_REQUEST = Number(process.env.MAX_UPLOAD_PARTS_PER_REQUEST || MAX_FILES_PER_REQUEST + 50);

function ensureTmpUploadDir() {
  if (!fs.existsSync(TMP_UPLOAD_DIR)) fs.mkdirSync(TMP_UPLOAD_DIR, { recursive: true });
}
ensureTmpUploadDir();

const upload = multer({
  storage: multer.diskStorage({
    destination: (req, file, cb) => cb(null, TMP_UPLOAD_DIR),
    filename: (req, file, cb) => {
      const safeName = sanitizeFileName(file.originalname || 'file.log');
      cb(null, `${Date.now()}-${Math.random().toString(36).slice(2)}-${safeName}`);
    }
  }),
  limits: {
    fileSize: MAX_FILE_SIZE_BYTES,
    files: MAX_FILES_PER_REQUEST,
    parts: MAX_PARTS_PER_REQUEST
  }
});

module.exports = {
  upload,
  TMP_UPLOAD_DIR,
  MAX_FILE_SIZE_BYTES,
  MAX_FILES_PER_REQUEST,
  MAX_PARTS_PER_REQUEST
};


//MULTER IS THE EXTENSION THAT HANDLES FILE UPLOADS
//PATH IS THE MODULE TO SAFELY HANDLE FILE PATHS
//FS IS THE MODULE TO INTERACT WITH THE FILE SYSTEM
//SANITIZEFILENAME IS A FUNCTION TO CLEAN UP FILE NAMES TO AVOID SECURITY ISSUES
