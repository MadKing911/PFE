const express = require('express');
const cors = require('cors');
const fs = require('fs');
const path = require('path');

const refRoutes = require('./routes/refRoutes');
const fileRoutes = require('./routes/fileRoutes.js');
const { REF_DIR, ensureRefDir } = require('./services/referenceService');
const { getReferenceImportStats, mapPrismaError } = require('./services/refDatabaseService');
const errorHandler = require('./middleware/errorHandler');

const app = express();

app.use(cors());
app.use(express.json());

app.get('/api/ref/stats', async (req, res) => {
  try {
    const { importedFiles } = await getReferenceImportStats();
    return res.status(200).json({
      source: 'database',
      importedFiles,
      fallbackToFilesystem: false
    });
  } catch (e) {
    const mapped = mapPrismaError(e);
    if (mapped) {
      try {
        ensureRefDir();
        const fallbackCount = fs.readdirSync(REF_DIR, { withFileTypes: true })
          .filter((entry) => entry.isFile() && /\.(log|txt|csv)$/i.test(entry.name))
          .length;
        return res.status(200).json({
          source: 'filesystem',
          importedFiles: fallbackCount,
          fallbackToFilesystem: true,
          databaseError: mapped
        });
      } catch (_) {
        return res.status(500).json({ error: `${mapped} Filesystem fallback also failed.` });
      }
    }
    return res.status(500).json({ error: 'Internal server error' });
  }
});

app.use('/api/ref', refRoutes);
app.use('/api/files', fileRoutes);
app.use(express.static(path.join(__dirname, 'public')));

app.get('/', (req, res) => {
  res.sendFile(path.join(__dirname, 'public', 'index.html'));
});

app.use(errorHandler);

module.exports = app;
