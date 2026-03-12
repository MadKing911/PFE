const app = require('./app');

const PORT = process.env.PORT || 3000;
const server = app.listen(PORT, () => console.log(`Server running on http://localhost:${PORT}`));

// Large imports can legitimately take several minutes; avoid cutting them off too early.
server.requestTimeout = Number(process.env.SERVER_REQUEST_TIMEOUT_MS || 60 * 60 * 1000);
server.headersTimeout = Number(process.env.SERVER_HEADERS_TIMEOUT_MS || 60 * 60 * 1000 + 5000);
server.keepAliveTimeout = Number(process.env.SERVER_KEEP_ALIVE_TIMEOUT_MS || 120 * 1000);
